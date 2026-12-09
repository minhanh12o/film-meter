package com.minhanh.film_meter

import android.Manifest
import android.annotation.SuppressLint
import android.app.DownloadManager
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
import android.media.Image
import android.media.ImageReader
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import android.util.Size
import android.view.Surface
import kotlin.math.pow

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var source = "camera"
    private var region = doubleArrayOf(0.5, 0.5, 0.3)
    private var camera: CameraMeter? = null
    private var sensorListener: SensorEventListener? = null
    private var pendingStart = false
    private var engine: FlutterEngine? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = flutterEngine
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
                "setRegion" -> {
                    val x = call.argument<Double>("x") ?: 0.5
                    val y = call.argument<Double>("y") ?: 0.5
                    val size = call.argument<Double>("size") ?: 0.3
                    region = doubleArrayOf(x, y, size)
                    camera?.setRegion(x, y, size)
                    result.success(true)
                }
                "installApk" -> {
                    val url = call.argument<String>("url") ?: ""
                    val name = call.argument<String>("name") ?: "FilmMeter.apk"
                    installApk(url, name, result)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "filmmeter/readings").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sink = events
                val args = arguments as? Map<*, *>
                source = (args?.get("source") as? String) ?: "camera"
                val x = (args?.get("x") as? Number)?.toDouble() ?: 0.5
                val y = (args?.get("y") as? Number)?.toDouble() ?: 0.5
                val size = (args?.get("size") as? Number)?.toDouble() ?: 0.3
                region = doubleArrayOf(x, y, size)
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
            emitError("no_sensor", "Máy này không có cảm biến ánh sáng. Hãy dùng Camera sau.")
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
        @Suppress("DEPRECATION")
        val rot = if (Build.VERSION.SDK_INT >= 30) (display?.rotation ?: 0) else windowManager.defaultDisplay.rotation
        val producer = engine?.renderer?.createSurfaceProducer()
        val c = CameraMeter(this, region[0], region[1], region[2], rot * 90, producer, { emit(it) }, { code, msg -> emitError(code, msg) })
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

    /** Tải bản mới bằng DownloadManager rồi mở trình cài của Android. */
    private fun installApk(url: String, name: String, result: MethodChannel.Result) {
        try {
            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val req = DownloadManager.Request(Uri.parse(url))
            req.setTitle("Film Meter – bản mới")
            req.setMimeType("application/vnd.android.package-archive")
            req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
            req.setDestinationInExternalFilesDir(this, Environment.DIRECTORY_DOWNLOADS, name)
            val id = dm.enqueue(req)
            Thread {
                var status = -1
                var waited = 0
                while (waited < 900) {
                    Thread.sleep(1000)
                    waited++
                    dm.query(DownloadManager.Query().setFilterById(id))?.use { c ->
                        if (c.moveToFirst()) status = c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                    }
                    if (status == DownloadManager.STATUS_SUCCESSFUL || status == DownloadManager.STATUS_FAILED) break
                }
                runOnUiThread {
                    if (status != DownloadManager.STATUS_SUCCESSFUL) {
                        result.success("tải không thành công")
                    } else {
                        try {
                            val uri = dm.getUriForDownloadedFile(id)
                            val i = Intent(Intent.ACTION_VIEW)
                            i.setDataAndType(uri, "application/vnd.android.package-archive")
                            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            result.success("ok")
                        } catch (e: Exception) {
                            result.success(e.message ?: "không mở được trình cài")
                        }
                    }
                }
            }.start()
        } catch (e: Exception) {
            result.success(e.message ?: "lỗi tải")
        }
    }

    companion object {
        private const val REQ_CAMERA = 41
    }
}

/**
 * Đo sáng bằng CAMERA SAU qua Camera2 (đo phản xạ).
 * Camera tự chỉnh sáng (AE) theo vùng đo đang chọn; app đọc thời gian phơi, ISO, khẩu nó dùng.
 * Đồng thời đo độ sáng thật của vùng đó (đổi về tuyến tính) để bù khi AE chạm giới hạn,
 * và gửi ảnh khung ngắm (JPEG nhỏ) để người dùng thấy mình đang đo chỗ nào.
 */
class CameraMeter(
    private val ctx: Context,
    cx: Double,
    cy: Double,
    size: Double,
    private val displayRotation: Int,
    private val producer: TextureRegistry.SurfaceProducer?,
    private val onReading: (Map<String, Any?>) -> Unit,
    private val onError: (String, String) -> Unit,
) {
    private val thread = HandlerThread("film-meter").apply { start() }
    private val handler = Handler(thread.looper)
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var reader: ImageReader? = null
    private var active: Rect? = null
    private var maxAe = 0
    private var sensorOrientation = 90
    @Volatile private var lumaLinear = -1.0
    // Ghép đúng khung: độ sáng ảnh và thông số phơi sáng của CÙNG một khung (theo dấu thời gian cảm biến).
    private val lumaByTs = java.util.LinkedHashMap<Long, Double>()
    private val resByTs = java.util.LinkedHashMap<Long, TotalCaptureResult>()
    @Volatile private var closed = false
    @Volatile private var rx = cx
    @Volatile private var ry = cy
    @Volatile private var rs = size
    private var yTarget = 0.18
    private var lastEmit = 0L
    private var defaultAperture = 1.8f
    private var previewSize = Size(1280, 960)
    private var previewSurface: Surface? = null

    /** Cỡ 4:3 gần [want] nhất (không vượt [max] chiều rộng), để xem trước mượt mà không nặng máy. */
    private fun pick(sizes: Array<Size>?, want: Int, max: Int): Size {
        val all = sizes?.toList() ?: return Size(640, 480)
        val four3 = all.filter { kotlin.math.abs(it.width * 3 - it.height * 4) <= it.width / 50 && it.width <= max }
        val pool = if (four3.isNotEmpty()) four3 else all
        return pool.minByOrNull { kotlin.math.abs(it.width - want) } ?: Size(640, 480)
    }

    fun setRegion(x: Double, y: Double, size: Double) {
        handler.post {
            rx = x.coerceIn(0.0, 1.0)
            ry = y.coerceIn(0.0, 1.0)
            rs = size
            val s = session
            val d = device
            val r = reader
            if (s != null && d != null && r != null && !closed) startRepeating(d, s, r)
        }
    }

    @SuppressLint("MissingPermission")
    fun open() {
        val cm = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        try {
            val id = cm.cameraIdList.firstOrNull {
                cm.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
            } ?: cm.cameraIdList.firstOrNull()
            if (id == null) {
                onError("no_camera", "Không tìm thấy camera sau")
                return
            }
            val ch = cm.getCameraCharacteristics(id)
            ch.get(CameraCharacteristics.LENS_INFO_AVAILABLE_APERTURES)?.firstOrNull()?.let { defaultAperture = it }
            sensorOrientation = ch.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
            active = ch.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE)
            maxAe = ch.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AE) ?: 0
            val map = ch.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
            val yuv = pick(map?.getOutputSizes(ImageFormat.YUV_420_888), 320, 320)
            val r = ImageReader.newInstance(yuv.width, yuv.height, ImageFormat.YUV_420_888, 3)
            previewSize = pick(map?.getOutputSizes(android.graphics.SurfaceTexture::class.java), 1280, 1440)
            producer?.setSize(previewSize.width, previewSize.height)
            reader = r
            r.setOnImageAvailableListener({ rd ->
                val img = try { rd.acquireLatestImage() } catch (e: Exception) { null }
                if (img != null) {
                    try {
                        measureLuma(img)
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
                    startSession(d, r)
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

    /** Độ sáng trung bình (tuyến tính) trong vùng đo, toạ độ chuẩn hoá theo ảnh cảm biến. */
    private fun measureLuma(img: Image) {
        val plane = img.planes[0]
        val buf = plane.buffer
        val rowStride = plane.rowStride
        val pxStride = plane.pixelStride
        val w = img.width
        val h = img.height
        val half = if (rs <= 0 || rs >= 1) 0.5 else rs / 2
        val cx = if (rs <= 0 || rs >= 1) 0.5 else rx
        val cy = if (rs <= 0 || rs >= 1) 0.5 else ry
        val x0 = ((cx - half) * w).toInt().coerceIn(0, w - 1)
        val x1 = ((cx + half) * w).toInt().coerceIn(x0 + 1, w)
        val y0 = ((cy - half) * h).toInt().coerceIn(0, h - 1)
        val y1 = ((cy + half) * h).toInt().coerceIn(y0 + 1, h)
        val step = if (x1 - x0 > 120) 4 else 2
        var sum = 0.0
        var n = 0
        var y = y0
        while (y < y1) {
            var x = x0
            while (x < x1) {
                val idx = y * rowStride + x * pxStride
                if (idx < buf.limit()) {
                    sum += srgbToLinear((buf.get(idx).toInt() and 0xFF) / 255.0)
                    n++
                }
                x += step
            }
            y += step
        }
        if (n > 0) {
            lumaLinear = sum / n
            val ts = img.timestamp
            val res = resByTs.remove(ts)
            if (res != null) emit(res, lumaLinear) else {
                lumaByTs[ts] = lumaLinear
                while (lumaByTs.size > 8) lumaByTs.remove(lumaByTs.keys.first())
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun startSession(d: CameraDevice, r: ImageReader) {
        try {
            val ps = try { producer?.surface } catch (e: Exception) { null }
            previewSurface = ps
            val outs = if (ps != null) listOf(ps, r.surface) else listOf(r.surface)
            d.createCaptureSession(outs, object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(s: CameraCaptureSession) {
                    if (closed) return
                    session = s
                    startRepeating(d, s, r)
                }

                override fun onConfigureFailed(s: CameraCaptureSession) {
                    onError("camera_error", "Không mở được phiên đo của camera")
                }
            }, handler)
        } catch (e: Exception) {
            onError("camera_error", e.message ?: "Lỗi camera")
        }
    }

    private fun startRepeating(d: CameraDevice, s: CameraCaptureSession, r: ImageReader) {
        try {
            val b = d.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
            b.addTarget(r.surface)
            previewSurface?.let { b.addTarget(it) }
            b.set(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
            b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
            b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, 0)
            b.set(CaptureRequest.CONTROL_AE_LOCK, false)
            b.set(CaptureRequest.CONTROL_AE_ANTIBANDING_MODE, CaptureRequest.CONTROL_AE_ANTIBANDING_MODE_AUTO)
            val a = active
            if (rs > 0 && rs < 1 && a != null && maxAe > 0) {
                val w = a.width()
                val h = a.height()
                val half = rs / 2
                val left = (a.left + (rx - half).coerceIn(0.0, 1.0) * w).toInt()
                val top = (a.top + (ry - half).coerceIn(0.0, 1.0) * h).toInt()
                val rw = (rs * w).toInt().coerceAtLeast(16).coerceAtMost(a.right - left)
                val rh = (rs * h).toInt().coerceAtLeast(16).coerceAtMost(a.bottom - top)
                b.set(CaptureRequest.CONTROL_AE_REGIONS, arrayOf(MeteringRectangle(left, top, rw, rh, MeteringRectangle.METERING_WEIGHT_MAX)))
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

    private fun onResult(res: TotalCaptureResult) {
        if (closed) return
        val ts = res.get(CaptureResult.SENSOR_TIMESTAMP) ?: return
        val l = lumaByTs.remove(ts)
        if (l != null) emit(res, l) else {
            resByTs[ts] = res
            while (resByTs.size > 8) resByTs.remove(resByTs.keys.first())
        }
    }

    private fun emit(res: TotalCaptureResult, l: Double) {
        if (closed) return
        val tNs = res.get(CaptureResult.SENSOR_EXPOSURE_TIME) ?: return
        val iso = res.get(CaptureResult.SENSOR_SENSITIVITY) ?: return
        var boost = 100
        if (Build.VERSION.SDK_INT >= 24) boost = res.get(CaptureResult.CONTROL_POST_RAW_SENSITIVITY_BOOST) ?: 100
        val aperture = res.get(CaptureResult.LENS_APERTURE) ?: defaultAperture
        val ae = res.get(CaptureResult.CONTROL_AE_STATE) ?: -1
        if (ae == CaptureResult.CONTROL_AE_STATE_CONVERGED && l > 0.01 && l < 0.6) {
            yTarget = yTarget * 0.9 + l * 0.1
        }
        val now = System.currentTimeMillis()
        if (now - lastEmit < 50) return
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
                "orientation" to sensorOrientation,
                "display" to displayRotation,
                "texture" to (producer?.id() ?: -1L),
                "handles" to (producer?.handlesCropAndRotation() ?: false),
                "pw" to previewSize.width,
                "ph" to previewSize.height,
            )
        )
    }

    fun close() {
        closed = true
        try { session?.close() } catch (e: Exception) {}
        try { device?.close() } catch (e: Exception) {}
        try { reader?.close() } catch (e: Exception) {}
        try { producer?.release() } catch (e: Exception) {}
        thread.quitSafely()
    }

    companion object {
        fun srgbToLinear(v: Double): Double = if (v <= 0.04045) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4)
    }
}
