import 'dart:async';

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
  const Reading(this.ev100, this.reliable, this.note, {this.lux});
}

Stream<Reading> readings({required bool camera, required bool center}) {
  return _events
      .receiveBroadcastStream({'source': camera ? 'camera' : 'sensor', 'mode': center ? 'center' : 'average'})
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
      note = corr < 0 ? 'Quá tối cho camera' : 'Quá sáng cho camera';
    }
  } else if (luma >= 0 && luma <= 0.0005) {
    reliable = false;
    note = 'Quá tối cho camera';
  }
  if (ae == 1) note = note.isEmpty ? 'Camera đang chỉnh sáng…' : note; // SEARCHING
  return Reading(ev, reliable && ae != 1, note);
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
