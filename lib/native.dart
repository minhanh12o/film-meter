import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'exposure.dart';

const _method = MethodChannel('filmmeter/native');
const _events = EventChannel('filmmeter/readings');

/// Một số đo trực tiếp từ camera hoặc cảm biến.
class Reading {
  final double ev100; // chưa cộng độ lệch hiệu chỉnh
  final bool reliable;
  final String note;
  final double? lux;
  final int texture; // id khung ngắm (Texture) của camera, -1 nếu chưa có
  final bool handlesRotation; // Flutter đã tự xoay khung ngắm cho đứng thẳng
  final int orientation; // góc cần xoay ảnh khung ngắm theo chiều kim đồng hồ để đứng thẳng
  final double cct; // nhiệt độ màu ước lượng (K) của ánh sáng, 0 nếu chưa có
  const Reading(this.ev100, this.reliable, this.note, {this.lux, this.texture = -1, this.handlesRotation = false, this.orientation = 90, this.cct = 0});
}

/// [x], [y]: tâm vùng đo theo ảnh cảm biến (0–1); [size]: cạnh vùng đo (≥ 1 = cả khung).
Stream<Reading> readings({required bool camera, double x = 0.5, double y = 0.5, double size = 0.3}) {
  return _events
      .receiveBroadcastStream({'source': camera ? 'camera' : 'sensor', 'x': x, 'y': y, 'size': size})
      .map((e) => _parse(Map<String, dynamic>.from(e as Map)))
      .where((r) => r != null)
      .map((r) => r!);
}

Reading? _parse(Map<String, dynamic> m) {
  if (m['source'] == 'sensor') {
    final lux = (m['lux'] as num).toDouble();
    if (lux <= 0) return const Reading(-3, false, 'Quá tối cho cảm biến', lux: 0);
    return Reading(Exposure.ev100FromLux(lux), lux >= 1, lux < 1 ? 'Quá tối cho cảm biến' : '', lux: lux);
  }
  final t = (m['t'] as num?)?.toDouble();
  final iso = (m['iso'] as num?)?.toDouble();
  final n = (m['n'] as num?)?.toDouble();
  if (t == null || iso == null || n == null || t <= 0 || iso <= 0 || n <= 0) return null;
  var ev = Exposure.ev100FromCamera(n, t, iso);
  final luma = (m['luma'] as num?)?.toDouble() ?? -1;
  final target = (m['target'] as num?)?.toDouble() ?? 0.18;
  final ae = (m['ae'] as num?)?.toInt() ?? -1;
  var reliable = true;
  var note = '';
  // Khi camera đã chạm giới hạn (quá tối / quá sáng), ảnh không còn ở mức xám chuẩn:
  // bù phần chênh dựa trên độ sáng thực của khung hình.
  if (luma > 0.0005 && target > 0) {
    final corr = log2(luma / target);
    if (corr.abs() > 0.15) {
      ev += corr.clamp(-3.0, 3.0);
    }
    if (corr.abs() > 1.5) {
      reliable = false;
      // Camera đang tự chỉnh (ae == 1): khung này bị cháy / tối tạm thời, bỏ qua lặng lẽ.
      if (ae != 1) note = corr < 0 ? 'Quá tối cho camera' : 'Quá sáng cho camera';
    }
  } else if (luma >= 0 && luma <= 0.0005) {
    reliable = false;
    note = 'Quá tối cho camera';
  }
  return Reading(ev, reliable, note,
      texture: (m['texture'] as num?)?.toInt() ?? -1,
      handlesRotation: m['handles'] == true,
      cct: (m['cct'] as num?)?.toDouble() ?? 0,
      orientation: (((m['orientation'] as num?)?.toInt() ?? 90) - ((m['display'] as num?)?.toInt() ?? 0) + 360) % 360);
}

Future<bool> openUrl(String url) async {
  try {
    return (await _method.invokeMethod<bool>('openUrl', {'url': url})) ?? false;
  } catch (_) {
    return false;
  }
}

Future<bool> hasLightSensor() async {
  try {
    return (await _method.invokeMethod<bool>('hasLightSensor')) ?? false;
  } catch (_) {
    return false;
  }
}

Future<String> deviceName() async {
  try {
    return (await _method.invokeMethod<String>('deviceName')) ?? '';
  } catch (_) {
    return '';
  }
}

Future<void> setRegion(double x, double y, double size) async {
  try {
    await _method.invokeMethod('setRegion', {'x': x, 'y': y, 'size': size});
  } catch (_) {}
}

/// Tải APK bản mới và mở trình cài. Trả 'ok' nếu đã mở trình cài.
Future<String> installApk(String url, String name) async {
  try {
    return (await _method.invokeMethod<String>('installApk', {'url': url, 'name': name})) ?? 'lỗi';
  } catch (e) {
    return '$e';
  }
}

/// Mở bảng chia sẻ của Android với một đoạn chữ.
Future<bool> shareText(String title, String text) async {
  try {
    return (await _method.invokeMethod<bool>('shareText', {'title': title, 'text': text})) ?? false;
  } catch (_) {
    return false;
  }
}

/// Vị trí hiện tại (chỉ khi người dùng bật lưu vị trí). Trả null nếu không lấy được.
Future<({double lat, double lng})?> currentLocation() async {
  try {
    final m = await _method.invokeMethod<Map>('location');
    if (m == null) return null;
    return (lat: (m['lat'] as num).toDouble(), lng: (m['lng'] as num).toDouble());
  } catch (_) {
    return null;
  }
}
