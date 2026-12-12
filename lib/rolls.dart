import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Một khung hình đã ghi trong sổ.
class Frame {
  int no; // số kiểu trên cuộn (1, 2, 3…)
  String aperture; // "f/8"
  String shutter; // "1/125"
  double ev; // EV100 lúc đo
  double comp; // bù sáng (stop)
  double nd; // kính ND (stop)
  String filter; // kính màu, ví dụ "85"; rỗng nếu không gắn
  int kelvin; // nhiệt độ màu đo được, 0 nếu không có
  String source; // camera | sensor | manual
  int at; // thời điểm, millis
  double? lat;
  double? lng;
  String note;
  int rating; // 0 chưa chấm, 1 thiếu sáng, 2 đẹp, 3 dư sáng

  Frame({
    required this.no,
    required this.aperture,
    required this.shutter,
    required this.ev,
    this.comp = 0,
    this.nd = 0,
    this.filter = '',
    this.kelvin = 0,
    this.source = 'camera',
    required this.at,
    this.lat,
    this.lng,
    this.note = '',
    this.rating = 0,
  });

  Map<String, dynamic> toJson() => {
        'no': no, 'a': aperture, 's': shutter, 'ev': ev, 'c': comp, 'nd': nd, 'f': filter, 'k': kelvin,
        'src': source, 't': at, if (lat != null) 'lat': lat, if (lng != null) 'lng': lng, 'n': note, 'r': rating,
      };

  static Frame fromJson(Map<String, dynamic> j) => Frame(
        no: (j['no'] as num).toInt(),
        aperture: '${j['a'] ?? ''}',
        shutter: '${j['s'] ?? ''}',
        ev: (j['ev'] as num?)?.toDouble() ?? 0,
        comp: (j['c'] as num?)?.toDouble() ?? 0,
        nd: (j['nd'] as num?)?.toDouble() ?? 0,
        filter: '${j['f'] ?? ''}',
        kelvin: (j['k'] as num?)?.toInt() ?? 0,
        source: '${j['src'] ?? 'camera'}',
        at: (j['t'] as num?)?.toInt() ?? 0,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        note: '${j['n'] ?? ''}',
        rating: (j['r'] as num?)?.toInt() ?? 0,
      );
}

/// Một cuộn phim trong sổ.
class Roll {
  final String id;
  String name; // tên tự gõ
  int iso;
  int exposures; // 27 hoặc 36 (hoặc số khác)
  String camera; // máy ảnh, không bắt buộc
  int createdAt;
  bool finished;
  List<Frame> frames;

  Roll({required this.id, required this.name, required this.iso, required this.exposures, this.camera = '', required this.createdAt, this.finished = false, List<Frame>? frames})
      : frames = frames ?? [];

  int get used => frames.length;
  int get left => (exposures - frames.length).clamp(0, 999);
  int get nextNo => frames.isEmpty ? 1 : frames.map((f) => f.no).reduce((a, b) => a > b ? a : b) + 1;

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'iso': iso, 'x': exposures, 'cam': camera, 't': createdAt, 'done': finished,
        'f': frames.map((e) => e.toJson()).toList(),
      };

  static Roll fromJson(Map<String, dynamic> j) => Roll(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        iso: (j['iso'] as num?)?.toInt() ?? 400,
        exposures: (j['x'] as num?)?.toInt() ?? 36,
        camera: '${j['cam'] ?? ''}',
        createdAt: (j['t'] as num?)?.toInt() ?? 0,
        finished: j['done'] == true,
        frames: [for (final f in (j['f'] as List? ?? [])) Frame.fromJson(Map<String, dynamic>.from(f as Map))],
      );
}

/// Sổ ghi khung hình. Chỉ lưu trên máy người dùng, không gửi đi đâu.
class RollStore extends ChangeNotifier {
  SharedPreferences? _p;
  List<Roll> rolls = [];
  String? activeId;
  bool saveLocation = false;

  Roll? get active {
    for (final r in rolls) {
      if (r.id == activeId && !r.finished) return r;
    }
    return null;
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _p = p;
    activeId = p.getString('rollActive');
    saveLocation = p.getBool('rollLoc') ?? false;
    final raw = p.getString('rolls');
    if (raw != null) {
      try {
        rolls = [for (final e in jsonDecode(raw) as List) Roll.fromJson(Map<String, dynamic>.from(e as Map))];
      } catch (_) {
        rolls = [];
      }
    }
    notifyListeners();
  }

  void _save() {
    final p = _p;
    if (p == null) return;
    p.setString('rolls', jsonEncode(rolls.map((e) => e.toJson()).toList()));
    if (activeId == null) {
      p.remove('rollActive');
    } else {
      p.setString('rollActive', activeId!);
    }
    p.setBool('rollLoc', saveLocation);
  }

  void changed() {
    _save();
    notifyListeners();
  }

  Roll create({required String name, required int iso, required int exposures, String camera = ''}) {
    final r = Roll(id: DateTime.now().microsecondsSinceEpoch.toRadixString(36), name: name, iso: iso, exposures: exposures, camera: camera, createdAt: DateTime.now().millisecondsSinceEpoch);
    rolls.insert(0, r);
    activeId = r.id;
    changed();
    return r;
  }

  void setActive(Roll? r) {
    activeId = r?.id;
    changed();
  }

  void finish(Roll r, bool done) {
    r.finished = done;
    if (done && activeId == r.id) activeId = null;
    if (!done) activeId = r.id;
    changed();
  }

  void delete(Roll r) {
    rolls.removeWhere((x) => x.id == r.id);
    if (activeId == r.id) activeId = null;
    changed();
  }

  void addFrame(Roll r, Frame f) {
    r.frames.add(f);
    changed();
  }

  void deleteFrame(Roll r, Frame f) {
    r.frames.remove(f);
    changed();
  }

  /// Bảng của cả cuộn, dạng CSV, để gửi đi hoặc lưu.
  String csv(Roll r) {
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    final b = StringBuffer('Kieu,Khau,Toc do,EV100,Bu sang,ND,Kinh mau,Nhiet do mau,Gio,Vi do,Kinh do,Danh gia,Ghi chu\n');
    for (final f in r.frames) {
      final t = DateTime.fromMillisecondsSinceEpoch(f.at);
      b.writeln([
        f.no, q(f.aperture), q(f.shutter), f.ev.toStringAsFixed(1), f.comp.toStringAsFixed(2), f.nd.toStringAsFixed(1), q(f.filter),
        f.kelvin > 0 ? f.kelvin : '', q('${_p2(t.hour)}:${_p2(t.minute)} ${_p2(t.day)}/${_p2(t.month)}/${t.year}'),
        f.lat?.toStringAsFixed(5) ?? '', f.lng?.toStringAsFixed(5) ?? '', q(ratingName(f.rating)), q(f.note),
      ].join(','));
    }
    return b.toString();
  }

  /// Bản tóm tắt dạng chữ, dễ đọc khi gửi qua tin nhắn.
  String summary(Roll r) {
    final b = StringBuffer('${r.name} · ISO ${r.iso} · ${r.used}/${r.exposures} kiểu${r.camera.isEmpty ? '' : ' · ${r.camera}'}\n');
    for (final f in r.frames) {
      final t = DateTime.fromMillisecondsSinceEpoch(f.at);
      final extra = [
        if (f.comp != 0) 'bù ${f.comp > 0 ? '+' : ''}${f.comp.toStringAsFixed(1)}',
        if (f.nd != 0) 'ND ${f.nd.toStringAsFixed(0)} stop',
        if (f.filter.isNotEmpty) 'kính ${f.filter}',
        if (f.rating > 0) ratingName(f.rating),
        if (f.note.isNotEmpty) f.note,
      ];
      b.writeln('#${f.no}  ${f.aperture}  ${f.shutter}  ${_p2(t.hour)}:${_p2(t.minute)} ${_p2(t.day)}/${_p2(t.month)}${extra.isEmpty ? '' : '  · ${extra.join(' · ')}'}');
    }
    b.writeln('\nGhi bằng Film Meter của Film Garden');
    return b.toString();
  }
}

String _p2(int n) => n.toString().padLeft(2, '0');

String ratingName(int r) => switch (r) { 1 => 'Thiếu sáng', 2 => 'Đẹp', 3 => 'Dư sáng', _ => '' };

final rollStore = RollStore();
