package com.minhanh.film_meter

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.ImageFormat
import android.graphics.Rect
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.MeteringRectangle
import android.media.ImageReader
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.pow

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var source = "camera"
    private var meterMode = "center"
    private var camera: CameraMeter? = null
    private var sensorListener: SensorEventListener? = null
    private var pendingStart = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "filmmeter/native").setMethodCallHandler { call, result ->
            when (call.method) {
                "openUrl" -> {
                    try {
                        val url = call.argument<String>("url") ?: ""
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "hasLightSensor" -> result.success(sensorManager().getDefaultSensor(Sensor.TYPE_LIGHT) != null)
                "deviceName" -> result.success(Build.MANUFACTURER + " " + Build.MODEL)
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "filmmeter/readings").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sink = events
                val args = arguments as? Map<*, *>
                source = (args?.get("source") as? String) ?: "camera"
                meterMode = (args?.get("mode") as? String) ?: "center"
                startSource()
            }

            override fun onCancel(arguments: Any?) {
                stopAll()
                sink = null
            }
        })
    }

    private fun sensorManager(): SensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager

    private fun emit(map: Map<String, Any?>) {
        mainHandler.post { sink?.success(map) }
    }

    private fun emitError(code: String, msg: String) {
        mainHandler.post { sink?.error(code, msg, null) }
    }

    private fun startSource() {
        stopAll()
        if (source == "sensor") {
            startSensor()
            return
        }
        if (Build.VERSION.SDK_INT >= 23 && checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            pendingStart = true
            requestPermissions(arrayOf(Manifest.permission.CAMERA), REQ_CAMERA)
        } else {
            startCamera()
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_CAMERA && pendingStart) {
            pendingStart = false
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                if (sink != null) startCamera()
            } else {
                emitError("no_permission", "Chưa cho phép dùng camera. Vào Cài đặt điện thoại › Ứng dụng › Film Meter › Quyền để bật.")
            }
        }
    }

    private fun startSensor() {
        val sm = sensorManager()
        val s = sm.getDefaultSensor(Sensor.TYPE_LIGHT)
        if (s == null) {
            emitError("no_sensor", "Máy này không có cảm biến ánh sáng. Hãy dùng chế độ Camera.")
            return
        }
        val listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                emit(mapOf("source" to "sensor", "lux" to e.values[0].toDouble()))
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        sensorListener = listener
        sm.registerListener(listener, s, SensorManager.SENSOR_DELAY_UI)
    }

    private fun startCamera() {
        val c = CameraMeter(this, meterMode, { emit(it) }, { code, msg -> emitError(code, msg) })
        camera = c
        c.open()
    }

    private fun stopAll() {
        sensorListener?.let { sensorManager().unregisterListener(it) }
        sensorListener = null
        camera?.close()
        camera = null
    }

    override fun onPause() {
        super.onPause()
        stopAll()
    }

    override fun onResume() {
        super.onResume()
        if (sink != null && camera == null && sensorListener == null && !pendingStart) startSource()
    }

    companion object {
        private const val REQ_CAMERA = 41
    }
}

/**
 * Đo sáng bằng camera sau qua Camera2.
 * Để camera tự chỉnh sáng (AE) về mức xám chuẩn, rồi đọc thời gian phơi, ISO và khẩu nó đang dùng.
 * Đồng thời đo độ sáng thật của khung hình (đổi về tuyến tính) để bù khi AE chạm giới hạn.
 */
class CameraMeter(
    private val ctx: Context,
    private val mode: String,
    private val onReading: (Map<String, Any?>) -> Unit,
    private val onError: (String, String) -> Unit,
) {
    private val thread = HandlerThread("film-meter").apply { start() }
    private val handler = Handler(thread.looper)
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var reader: ImageReader? = null
    @Volatile private var lumaLinear = -1.0
    @Volatile private var closed = false
    private var yTarget = 0.18
    private var lastEmit = 0L
    private var defaultAperture = 1.8f

    @SuppressLint("MissingPermission")
    fun open() {
        val cm = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        try {
            val id = cm.cameraIdList.firstOrNull {
                cm.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
            } ?: cm.cameraIdList.firstOrNull()
            if (id == null) {
                onError("no_camera", "Không tìm thấy camera")
                return
            }
            val ch = cm.getCameraCharacteristics(id)
            ch.get(CameraCharacteristics.LENS_INFO_AVAILABLE_APERTURES)?.firstOrNull()?.let { defaultAperture = it }
            val active = ch.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE)
            val maxAe = ch.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AE) ?: 0
            val r = ImageReader.newInstance(320, 240, ImageFormat.YUV_420_888, 2)
            reader = r
            r.setOnImageAvailableListener({ rd ->
                val img = try { rd.acquireLatestImage() } catch (e: Exception) { null }
                if (img != null) {
                    try {
                        val plane = img.planes[0]
                        val buf = plane.buffer
                        val rowStride = plane.rowStride
                        val pxStride = plane.pixelStride
                        val w = img.width
                        val h = img.height
                        val center = mode == "center"
                        val x0 = if (center) w * 35 / 100 else 0
                        val x1 = if (center) w * 65 / 100 else w
                        val y0 = if (center) h * 35 / 100 else 0
                        val y1 = if (center) h * 65 / 100 else h
                        var sum = 0.0
                        var n = 0
                        var y = y0
                        while (y < y1) {
                            var x = x0
                            while (x < x1) {
                                val idx = y * rowStride + x * pxStride
                                if (idx < buf.limit()) {
                                    val v = (buf.get(idx).toInt() and 0xFF) / 255.0
                                    sum += srgbToLinear(v)
                                    n++
                                }
                                x += 4
                            }
                            y += 4
                        }
                        if (n > 0) lumaLinear = sum / n
                    } catch (e: Exception) {
                        // bỏ qua khung lỗi
                    } finally {
                        img.close()
                    }
                }
            }, handler)
            cm.openCamera(id, object : CameraDevice.StateCallback() {
                override fun onOpened(d: CameraDevice) {
                    if (closed) {
                        d.close()
                        return
                    }
                    device = d
                    startSession(d, r, active, maxAe)
                }

                override fun onDisconnected(d: CameraDevice) {
                    d.close()
                }

                override fun onError(d: CameraDevice, error: Int) {
                    d.close()
                    onError("camera_error", "Camera đang bận hoặc lỗi (mã $error). Đóng app khác đang dùng camera rồi thử lại.")
                }
            }, handler)
        } catch (e: Exception) {
            onError("camera_error", e.message ?: "Lỗi camera")
        }
    }

    @Suppress("DEPRECATION")
    private fun startSession(d: CameraDevice, r: ImageReader, active: Rect?, maxAe: Int) {
        try {
            d.createCaptureSession(listOf(r.surface), object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(s: CameraCaptureSession) {
                    if (closed) return
                    session = s
                    try {
                        val b = d.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
                        b.addTarget(r.surface)
                        b.set(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
                        b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
                        b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, 0)
                        b.set(CaptureRequest.CONTROL_AE_LOCK, false)
                        b.set(CaptureRequest.CONTROL_AE_ANTIBANDING_MODE, CaptureRequest.CONTROL_AE_ANTIBANDING_MODE_AUTO)
                        if (mode == "center" && active != null && maxAe > 0) {
                            val w = active.width()
                            val h = active.height()
                            val rect = MeteringRectangle(
                                active.left + w * 35 / 100, active.top + h * 35 / 100,
                                w * 30 / 100, h * 30 / 100, MeteringRectangle.METERING_WEIGHT_MAX,
                            )
                            b.set(CaptureRequest.CONTROL_AE_REGIONS, arrayOf(rect))
                        }
                        s.setRepeatingRequest(b.build(), object : CameraCaptureSession.CaptureCallback() {
                            override fun onCaptureCompleted(ss: CameraCaptureSession, req: CaptureRequest, res: TotalCaptureResult) {
                                onResult(res)
                            }
                        }, handler)
                    } catch (e: Exception) {
                        onError("camera_error", e.message ?: "Lỗi camera")
                    }
                }

                override fun onConfigureFailed(s: CameraCaptureSession) {
                    onError("camera_error", "Không mở được phiên đo của camera")
                }
            }, handler)
        } catch (e: Exception) {
            onError("camera_error", e.message ?: "Lỗi camera")
        }
    }

    private fun onResult(res: TotalCaptureResult) {
        if (closed) return
        val tNs = res.get(CaptureResult.SENSOR_EXPOSURE_TIME) ?: return
        val iso = res.get(CaptureResult.SENSOR_SENSITIVITY) ?: return
        var boost = 100
        if (Build.VERSION.SDK_INT >= 24) boost = res.get(CaptureResult.CONTROL_POST_RAW_SENSITIVITY_BOOST) ?: 100
        val aperture = res.get(CaptureResult.LENS_APERTURE) ?: defaultAperture
        val ae = res.get(CaptureResult.CONTROL_AE_STATE) ?: -1
        val l = lumaLinear
        // Học mức "xám chuẩn" mà AE của máy này nhắm tới, chỉ khi AE đã ổn định.
        if (ae == CaptureResult.CONTROL_AE_STATE_CONVERGED && l > 0.01 && l < 0.6) {
            yTarget = yTarget * 0.9 + l * 0.1
        }
        val now = System.currentTimeMillis()
        if (now - lastEmit < 150) return
        lastEmit = now
        onReading(
            mapOf(
                "source" to "camera",
                "t" to tNs / 1e9,
                "iso" to iso * boost / 100.0,
                "n" to aperture.toDouble(),
                "ae" to ae,
                "luma" to l,
                "target" to yTarget,
            )
        )
    }

    fun close() {
        closed = true
        try { session?.close() } catch (e: Exception) {}
        try { device?.close() } catch (e: Exception) {}
        try { reader?.close() } catch (e: Exception) {}
        thread.quitSafely()
    }

    companion object {
        fun srgbToLinear(v: Double): Double = if (v <= 0.04045) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4)
    }
}
