import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'exposure.dart';

enum Source { camera, sensor, manual }

enum Priority { aperture, shutter }

/// Một lần thử độ chính xác: số đo thô của app và số đo chuẩn (EV100).
class TestPoint {
  final String source; // camera | sensor
  final double raw;
  final double reference;
  final int at;
  const TestPoint(this.source, this.raw, this.reference, this.at);

  Map<String, dynamic> toJson() => {'s': source, 'r': raw, 'f': reference, 't': at};
  static TestPoint fromJson(Map<String, dynamic> j) =>
      TestPoint(j['s'] as String, (j['r'] as num).toDouble(), (j['f'] as num).toDouble(), (j['t'] as num).toInt());
}

/// Trạng thái chung của app, lưu lại trong máy.
class AppState extends ChangeNotifier {
  SharedPreferences? _p;

  Source source = Source.camera;
  bool centerWeighted = true;
  Priority priority = Priority.aperture;
  StepSize step = StepSize.third;
  int isoIndex = 12; // 400
  double aperture = 5.6;
  double shutter = 1 / 125;
  double comp = 0;
  double nd = 0;
  double reciprocityP = 1.31;
  double offsetCamera = 0;
  double offsetSensor = 0;
  double manualEv = 12;
  List<TestPoint> tests = [];

  /// Số đo đang giữ (EV100 đã cộng độ lệch hiệu chỉnh) và số thô của nó.
  double? heldEv;
  double? heldRaw;
  Source? heldSource;

  int get iso => isoScale[isoIndex];

  double offsetFor(Source s) => s == Source.camera ? offsetCamera : (s == Source.sensor ? offsetSensor : 0);

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _p = p;
    source = Source.values[(p.getInt('source') ?? 0).clamp(0, 2)];
    centerWeighted = p.getBool('center') ?? true;
    priority = Priority.values[(p.getInt('priority') ?? 0).clamp(0, 1)];
    step = StepSize.values[(p.getInt('step') ?? 2).clamp(0, 2)];
    isoIndex = (p.getInt('iso') ?? 12).clamp(0, isoScale.length - 1);
    aperture = p.getDouble('ap') ?? 5.6;
    shutter = p.getDouble('ss') ?? 1 / 125;
    comp = p.getDouble('comp') ?? 0;
    nd = p.getDouble('nd') ?? 0;
    reciprocityP = p.getDouble('recip') ?? 1.31;
    offsetCamera = p.getDouble('offCam') ?? 0;
    offsetSensor = p.getDouble('offSen') ?? 0;
    manualEv = p.getDouble('manualEv') ?? 12;
    final raw = p.getString('tests');
    if (raw != null) {
      try {
        tests = (jsonDecode(raw) as List).map((e) => TestPoint.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      } catch (_) {
        tests = [];
      }
    }
    notifyListeners();
  }

  void save() {
    final p = _p;
    if (p == null) return;
    p.setInt('source', source.index);
    p.setBool('center', centerWeighted);
    p.setInt('priority', priority.index);
    p.setInt('step', step.index);
    p.setInt('iso', isoIndex);
    p.setDouble('ap', aperture);
    p.setDouble('ss', shutter);
    p.setDouble('comp', comp);
    p.setDouble('nd', nd);
    p.setDouble('recip', reciprocityP);
    p.setDouble('offCam', offsetCamera);
    p.setDouble('offSen', offsetSensor);
    p.setDouble('manualEv', manualEv);
    p.setString('tests', jsonEncode(tests.map((e) => e.toJson()).toList()));
  }

  void update(void Function(AppState s) f) {
    f(this);
    save();
    notifyListeners();
  }

  List<TestPoint> testsFor(String src) => tests.where((t) => t.source == src).toList();

  AccuracyStats statsFor(String src) {
    final list = testsFor(src);
    final off = src == 'camera' ? offsetCamera : offsetSensor;
    return AccuracyStats.from(
      [for (final t in list) t.raw + off - t.reference],
      [for (final t in list) t.raw - t.reference],
    );
  }
}

final app = AppState();
