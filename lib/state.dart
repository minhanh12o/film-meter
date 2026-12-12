import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'colortemp.dart';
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
  int meterMode = 0; // 0 điểm, 1 vùng giữa, 2 trung bình
  double spotX = 0.5; // tâm vùng đo theo ảnh cảm biến (0–1)
  double spotY = 0.5;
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
  FilmBalance film = FilmBalance.tungsten; // phim cân bằng đèn (T) hay ánh sáng ngày (D)
  String colorFilter = ''; // kính lọc màu đang gắn, rỗng nếu không

  /// Số đo đang giữ (EV100 đã cộng độ lệch hiệu chỉnh) và số thô của nó.
  double? heldEv;
  double? heldRaw;
  Source? heldSource;

  int get iso => isoScale[isoIndex];

  /// Số stop kính lọc màu đang gắn chặn bớt (app tự cộng vào kết quả đo).
  double get filterStops => filterByName(colorFilter)?.stops ?? 0;

  /// Đặt ISO gần nhất với số cho trước (dùng khi chọn cuộn phim).
  void setIsoNearest(int v) {
    var best = 0;
    for (var i = 0; i < isoScale.length; i++) {
      if ((isoScale[i] - v).abs() < (isoScale[best] - v).abs()) best = i;
    }
    isoIndex = best;
  }

  /// Cạnh vùng đo (tỉ lệ khung): điểm ≈ 10%, vùng giữa 30%, trung bình = cả khung.
  double get regionSize => meterMode == 0 ? 0.1 : (meterMode == 1 ? 0.3 : 1.0);
  double get regionX => meterMode == 0 ? spotX : 0.5;
  double get regionY => meterMode == 0 ? spotY : 0.5;

  double offsetFor(Source s) => s == Source.camera ? offsetCamera : (s == Source.sensor ? offsetSensor : 0);

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _p = p;
    source = Source.values[(p.getInt('source') ?? 0).clamp(0, 2)];
    meterMode = (p.getInt('meterMode') ?? 0).clamp(0, 2);
    spotX = p.getDouble('spotX') ?? 0.5;
    spotY = p.getDouble('spotY') ?? 0.5;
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
    film = (p.getString('film') ?? 'T') == 'D' ? FilmBalance.daylight : FilmBalance.tungsten;
    colorFilter = p.getString('cfilt') ?? '';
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
    p.setInt('meterMode', meterMode);
    p.setDouble('spotX', spotX);
    p.setDouble('spotY', spotY);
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
    p.setString('film', film.short);
    p.setString('cfilt', colorFilter);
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
