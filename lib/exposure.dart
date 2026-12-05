import 'dart:math' as math;

/// Công thức phơi sáng theo hệ APEX / ISO 2720.
///
/// Quy ước: EV100 là độ sáng của cảnh quy về ISO 100.
/// "Bù" dương = muốn ảnh sáng hơn. ND = số stop mà kính lọc chặn bớt.

double log2(double x) => math.log(x) / math.ln2;

enum StepSize { full, half, third }

extension StepSizeX on StepSize {
  int get div => this == StepSize.full ? 1 : (this == StepSize.half ? 2 : 3);
  String get label => this == StepSize.full ? '1 stop' : (this == StepSize.half ? '1/2 stop' : '1/3 stop');
  double get stop => 1 / div;
}

class Exposure {
  /// Từ thông số mà camera điện thoại đang dùng (khẩu N, thời gian t giây, ISO).
  static double ev100FromCamera(double n, double t, double iso) => log2(n * n / t) - log2(iso / 100);

  /// Đo ánh sáng tới bằng lux, hằng số hiệu chuẩn C = 250 (ISO 2720): EV100 = log2(lux / 2.5).
  static double ev100FromLux(double lux) => log2(lux / 2.5);
  static double luxFromEv100(double ev) => 2.5 * math.pow(2, ev).toDouble();

  /// EV cần đặt trên máy ảnh với ISO phim, bù và kính ND.
  static double evSettings(double ev100, double iso, {double comp = 0, double nd = 0}) =>
      ev100 + log2(iso / 100) - comp - nd;

  /// EV100 từ một cặp khẩu/tốc độ ở ISO bất kỳ (dùng khi nhập số của máy đo chuẩn).
  static double ev100FromSettings(double n, double t, double iso) => ev100FromCamera(n, t, iso);

  static double shutterFor(double evs, double n) => n * n / math.pow(2, evs);
  static double apertureFor(double evs, double t) => math.sqrt(t * math.pow(2, evs));

  /// Bù tương hỗ theo mô hình Schwarzschild: t' = t^p khi t > 1 giây. Là ước lượng.
  static double reciprocity(double t, double p) => t > 1 ? math.pow(t, p).toDouble() : t;

  /// Thời gian phơi mỗi khung của máy quay: góc màn trập / 360 / fps.
  static double cineShutter(double fps, double angle) => angle / 360.0 / fps;
}

class ScaleValue {
  final double exact;
  final String label;
  const ScaleValue(this.exact, this.label);
}

class Snap {
  final ScaleValue value;
  final int index;
  final bool below; // nhỏ hơn mức thấp nhất của thang
  final bool above; // lớn hơn mức cao nhất của thang
  const Snap(this.value, this.index, this.below, this.above);
}

const _apThird = ['1', '1.1', '1.2', '1.4', '1.6', '1.8', '2', '2.2', '2.5', '2.8', '3.2', '3.5', '4', '4.5', '5', '5.6', '6.3', '7.1', '8', '9', '10', '11', '13', '14', '16', '18', '20', '22', '25', '29', '32'];
const _apHalf = ['1', '1.2', '1.4', '1.7', '2', '2.4', '2.8', '3.3', '4', '4.8', '5.6', '6.7', '8', '9.5', '11', '13', '16', '19', '22', '27', '32'];
const _apFull = ['1', '1.4', '2', '2.8', '4', '5.6', '8', '11', '16', '22', '32'];

// Tốc độ từ 30" (2^5) đến 1/8000 (2^-13).
const _ssThird = ['30"', '25"', '20"', '15"', '13"', '10"', '8"', '6"', '5"', '4"', '3.2"', '2.5"', '2"', '1.6"', '1.3"', '1"',
  '0.8"', '0.6"', '0.5"', '0.4"', '0.3"', '1/4', '1/5', '1/6', '1/8', '1/10', '1/13', '1/15', '1/20', '1/25', '1/30',
  '1/40', '1/50', '1/60', '1/80', '1/100', '1/125', '1/160', '1/200', '1/250', '1/320', '1/400', '1/500', '1/640', '1/800',
  '1/1000', '1/1250', '1/1600', '1/2000', '1/2500', '1/3200', '1/4000', '1/5000', '1/6400', '1/8000'];
const _ssHalf = ['30"', '20"', '15"', '10"', '8"', '6"', '4"', '3"', '2"', '1.5"', '1"', '0.7"', '1/2', '1/3', '1/4', '1/6', '1/8',
  '1/10', '1/15', '1/20', '1/30', '1/45', '1/60', '1/90', '1/125', '1/180', '1/250', '1/350', '1/500', '1/750', '1/1000',
  '1/1500', '1/2000', '1/3000', '1/4000', '1/6000', '1/8000'];
const _ssFull = ['30"', '15"', '8"', '4"', '2"', '1"', '1/2', '1/4', '1/8', '1/15', '1/30', '1/60', '1/125', '1/250', '1/500',
  '1/1000', '1/2000', '1/4000', '1/8000'];

const isoScale = [25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 6400];

/// Thang khẩu: giá trị đúng là (√2)^(k / bước), nhãn là số khắc trên ống kính.
List<ScaleValue> apertureScale(StepSize s) {
  final labels = s == StepSize.third ? _apThird : (s == StepSize.half ? _apHalf : _apFull);
  return [for (var k = 0; k < labels.length; k++) ScaleValue(math.pow(math.sqrt2, k / s.div).toDouble(), labels[k])];
}

/// Thang tốc độ: giá trị đúng là 2^(5 - k / bước) giây.
List<ScaleValue> shutterScale(StepSize s) {
  final labels = s == StepSize.third ? _ssThird : (s == StepSize.half ? _ssHalf : _ssFull);
  return [for (var k = 0; k < labels.length; k++) ScaleValue(math.pow(2, 5 - k / s.div).toDouble(), labels[k])];
}

/// Chọn nấc gần nhất (so trong thang log, tức là theo stop).
Snap snapTo(List<ScaleValue> scale, double v) {
  var best = 0;
  var bestD = double.infinity;
  for (var i = 0; i < scale.length; i++) {
    final d = (log2(scale[i].exact) - log2(v)).abs();
    if (d < bestD) {
      bestD = d;
      best = i;
    }
  }
  final lo = scale.map((e) => e.exact).reduce(math.min);
  final hi = scale.map((e) => e.exact).reduce(math.max);
  final tol = 1 / 6;
  return Snap(scale[best], best, log2(v) < log2(lo) - tol, log2(v) > log2(hi) + tol);
}

/// Hiện thời gian dài dễ đọc: 45s, 1m 30s, 12m 05s.
String formatLong(double sec) {
  if (sec < 1) return '1/${(1 / sec).round()}';
  if (sec < 60) return sec < 10 ? '${sec.toStringAsFixed(1)}s' : '${sec.round()}s';
  final m = sec ~/ 60;
  final s = (sec - m * 60).round();
  if (m >= 60) return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
  return '${m}m ${s.toString().padLeft(2, '0')}s';
}

String formatStops(double s) {
  final r = (s * 10).round() / 10;
  if (r == 0) return '0';
  return '${r > 0 ? '+' : ''}${r.toStringAsFixed(1)}';
}

/// Đọc chuỗi tốc độ người dùng nhập: "1/125", "125" (hiểu là 1/125), "2s", "2\"", "0.5".
double? parseShutter(String input) {
  final s = input.trim().replaceAll('"', '').replaceAll('s', '').replaceAll(',', '.');
  if (s.isEmpty) return null;
  if (s.contains('/')) {
    final p = s.split('/');
    if (p.length != 2) return null;
    final a = double.tryParse(p[0]);
    final b = double.tryParse(p[1]);
    if (a == null || b == null || b == 0) return null;
    return a / b;
  }
  final v = double.tryParse(s);
  if (v == null || v <= 0) return null;
  if (input.contains('"') || input.contains('s')) return v;
  return v >= 2 && v == v.roundToDouble() && !input.contains('.') ? 1 / v : v;
}

/// Kết quả thống kê phép thử độ chính xác.
class AccuracyStats {
  final int n;
  final double within3; // tỉ lệ trong ±1/3 stop
  final double within2; // tỉ lệ trong ±1/2 stop
  final double meanErr;
  final double suggestedOffset;
  const AccuracyStats(this.n, this.within3, this.within2, this.meanErr, this.suggestedOffset);

  /// errors = (số đo của app đã cộng độ lệch) − (số đo chuẩn), đơn vị stop.
  /// rawDiffs = (số đo thô) − (số đo chuẩn), để gợi ý độ lệch.
  static AccuracyStats from(List<double> errors, List<double> rawDiffs) {
    if (errors.isEmpty) return const AccuracyStats(0, 0, 0, 0, 0);
    final n = errors.length;
    final w3 = errors.where((e) => e.abs() <= 1 / 3 + 1e-9).length / n;
    final w2 = errors.where((e) => e.abs() <= 0.5 + 1e-9).length / n;
    final mean = errors.reduce((a, b) => a + b) / n;
    final sorted = [...rawDiffs]..sort();
    final med = sorted.length.isOdd
        ? sorted[sorted.length ~/ 2]
        : (sorted[sorted.length ~/ 2 - 1] + sorted[sorted.length ~/ 2]) / 2;
    return AccuracyStats(n, w3, w2, mean, -med);
  }
}
