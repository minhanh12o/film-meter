import 'package:film_meter/exposure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('EV100 theo APEX: f/16, 1/125, ISO 100 ≈ EV 15 (Sunny 16)', () {
    expect(Exposure.ev100FromCamera(16, 1 / 125, 100), closeTo(14.97, 0.01));
    expect(Exposure.ev100FromCamera(1, 1, 100), closeTo(0, 1e-9));
    expect(Exposure.ev100FromCamera(2.8, 1 / 60, 400), closeTo(6.88, 0.01));
  });

  test('Lux theo ISO 2720 (C = 250)', () {
    expect(Exposure.ev100FromLux(2.5), closeTo(0, 1e-9));
    expect(Exposure.ev100FromLux(2560), closeTo(10, 1e-9));
    expect(Exposure.luxFromEv100(15), closeTo(81920, 1e-6));
  });

  test('Tính tốc độ và khẩu rồi làm tròn theo nấc', () {
    final evs = Exposure.evSettings(15, 400);
    expect(evs, closeTo(17, 1e-9));
    final t = Exposure.shutterFor(evs, 8);
    expect(snapTo(shutterScale(StepSize.third), t).value.label, '1/2000');
    final n = Exposure.apertureFor(Exposure.evSettings(12, 100), 1 / 125);
    expect(snapTo(apertureScale(StepSize.third), n).value.label, '5.6');
    // Bù +1 stop: tốc độ chậm đi gấp đôi.
    final t2 = Exposure.shutterFor(Exposure.evSettings(15, 400, comp: 1), 8);
    expect(t2 / t, closeTo(2, 1e-9));
    // ND64 = 6 stop.
    final t3 = Exposure.shutterFor(Exposure.evSettings(15, 400, nd: 6), 8);
    expect(t3 / t, closeTo(64, 1e-9));
  });

  test('Thang nấc khớp với giá trị lý thuyết (sai < 0.2 stop)', () {
    for (final s in StepSize.values) {
      for (final v in apertureScale(s)) {
        final label = double.parse(v.label);
        expect((log2(label / v.exact)).abs(), lessThan(0.2), reason: 'f/${v.label}');
      }
      for (final v in shutterScale(s)) {
        final l = v.label.replaceAll('"', '');
        final sec = l.startsWith('1/') ? 1 / double.parse(l.substring(2)) : double.parse(l);
        expect((log2(sec / v.exact)).abs(), lessThan(0.2), reason: v.label);
      }
    }
  });

  test('Báo dư / thiếu sáng ngoài thang', () {
    // Tốc độ cần nhanh hơn 1/8000 → nhỏ hơn mức thấp nhất của thang.
    expect(snapTo(shutterScale(StepSize.third), 1 / 20000).below, isTrue);
    expect(snapTo(shutterScale(StepSize.third), 1 / 125).below, isFalse);
    expect(snapTo(apertureScale(StepSize.third), 0.5).below, isTrue);
  });

  test('Tương hỗ, máy quay, đọc tốc độ', () {
    expect(Exposure.reciprocity(0.5, 1.31), 0.5);
    expect(Exposure.reciprocity(32, 1.31), closeTo(93.7, 0.1));
    expect(Exposure.cineShutter(24, 180), closeTo(1 / 48, 1e-12));
    expect(parseShutter('1/125'), closeTo(1 / 125, 1e-12));
    expect(parseShutter('125'), closeTo(1 / 125, 1e-12));
    expect(parseShutter('2"'), 2);
    expect(parseShutter('0.5'), 0.5);
  });

  test('Thống kê độ chính xác', () {
    final s = AccuracyStats.from([0.1, -0.2, 0.3, 0.6], [0.4, 0.1, 0.6, 0.9]);
    expect(s.n, 4);
    expect(s.within3, closeTo(0.75, 1e-9));
    expect(s.within2, closeTo(0.75, 1e-9));
    expect(s.suggestedOffset, closeTo(-0.5, 1e-9));
  });
}
