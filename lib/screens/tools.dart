import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../exposure.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, String sub, Widget page) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: kCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: kLine)),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Icon(icon, color: kAmber, size: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(sub, style: const TextStyle(color: kMuted, fontSize: 13)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: kMuted),
                ]),
              ),
            ),
          ),
        );
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(20), children: [
        const Label('Film Meter'),
        Text('CÔNG CỤ', style: kBig.copyWith(fontSize: 28)),
        const SizedBox(height: 16),
        tile(Icons.videocam_outlined, 'Máy quay phim', 'Khung hình/giây + góc màn trập → T-stop', const CineScreen()),
        tile(Icons.timer_outlined, 'Phơi lâu', 'Kính ND, bù tương hỗ, đồng hồ đếm ngược', const LongExposureScreen()),
        tile(Icons.wb_sunny_outlined, 'Sunny 16', 'Ước lượng nhanh theo thời tiết, không cần đo', const Sunny16Screen()),
        const SizedBox(height: 8),
        const Text('Sắp có ở bản sau: đo điểm có khung ngắm, nhật ký cuộn phim, phơi chồng, đo đèn flash, giờ vàng.',
            style: TextStyle(color: kMuted, fontSize: 13)),
      ]),
    );
  }
}

String _evNote() {
  final e = app.heldEv;
  return e == null ? 'Chưa có số đo đang giữ — dùng EV bên dưới' : 'Dùng số đo đang giữ: EV100 ${e.toStringAsFixed(1)}';
}

// ───────────────────────── Máy quay phim ─────────────────────────

class CineScreen extends StatefulWidget {
  const CineScreen({super.key});
  @override
  State<CineScreen> createState() => _CineScreenState();
}

class _CineScreenState extends State<CineScreen> {
  double fps = 24;
  double angle = 180;
  int ei = 200;
  late double ev = app.heldEv ?? 10;

  @override
  Widget build(BuildContext context) {
    final t = Exposure.cineShutter(fps, angle);
    final n = Exposure.apertureFor(Exposure.evSettings(ev, ei.toDouble()), t);
    final sn = snapTo(apertureScale(StepSize.third), n);
    final diff = log2(t / Exposure.cineShutter(24, 180));
    String hint = 'Phơi sáng chuẩn';
    Color hc = kOk;
    if (sn.below) {
      hint = 'Thiếu sáng: giảm fps, mở góc màn trập hoặc dùng phim nhạy hơn';
      hc = kWarn;
    } else if (sn.above) {
      hint = 'Dư sáng: thêm kính ND';
      hc = kWarn;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('MÁY QUAY PHIM')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Box(
          child: Column(children: [
            const Label('Đặt ống kính'),
            Text('T${sn.value.label}', style: kBig.copyWith(fontSize: 72, color: hc == kOk ? kText : kWarn)),
            Text(hint, textAlign: TextAlign.center, style: TextStyle(color: hc, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('Phơi mỗi khung: 1/${(1 / t).round()}s · so với 24 khung 180°: ${formatStops(diff)} stop', style: kMono),
          ]),
        ),
        const SizedBox(height: 18),
        const Label('Tốc độ quay (khung/giây)'),
        const SizedBox(height: 8),
        ChoiceRow<double>(values: const [16, 18, 24, 25, 48], selected: fps, label: (v) => v.toStringAsFixed(0), onChanged: (v) => setState(() => fps = v)),
        const SizedBox(height: 16),
        const Label('Góc màn trập'),
        const SizedBox(height: 8),
        ChoiceRow<double>(
            values: const [90, 144, 172.8, 180, 270],
            selected: angle,
            label: (v) => '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)}°',
            onChanged: (v) => setState(() => angle = v)),
        const SizedBox(height: 16),
        const Label('EI / ISO của phim'),
        const SizedBox(height: 8),
        ChoiceRow<int>(values: const [50, 100, 200, 250, 500], selected: ei, label: (v) => '$v', onChanged: (v) => setState(() => ei = v)),
        const SizedBox(height: 16),
        _EvSlider(ev: ev, onChanged: (v) => setState(() => ev = v)),
        const SizedBox(height: 12),
        const Text('T-stop tính cho ống kính khắc vạch T. Ống kính chụp ảnh khắc vạch f thường tối hơn khoảng 1/3 stop: hãy mở thêm 1/3.',
            style: TextStyle(color: kMuted, fontSize: 12)),
      ]),
    );
  }
}

class _EvSlider extends StatelessWidget {
  final double ev;
  final ValueChanged<double> onChanged;
  const _EvSlider({required this.ev, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(child: Text(_evNote(), style: const TextStyle(color: kMuted, fontSize: 12))),
        Text('EV100 ${ev.toStringAsFixed(1)}', style: kMono.copyWith(color: kAmber)),
      ]),
      Slider(value: ev.clamp(-2, 20).toDouble(), min: -2, max: 20, divisions: 66, activeColor: kAmber, onChanged: onChanged),
    ]);
  }
}

// ───────────────────────── Phơi lâu ─────────────────────────

class LongExposureScreen extends StatefulWidget {
  const LongExposureScreen({super.key});
  @override
  State<LongExposureScreen> createState() => _LongExposureScreenState();
}

class _LongExposureScreenState extends State<LongExposureScreen> {
  double base = 0.5;
  double nd = 6;
  Timer? _timer;
  int? _left;
  int _total = 1;

  @override
  void initState() {
    super.initState();
    final e = app.heldEv;
    if (e != null) {
      final t = Exposure.shutterFor(Exposure.evSettings(e, app.iso.toDouble(), comp: app.comp), app.aperture);
      if (t > 0 && t < 3600) base = t;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle(double seconds) {
    _timer?.cancel();
    if (_left != null) {
      setState(() => _left = null);
      return;
    }
    _total = seconds.ceil().clamp(1, 360000);
    setState(() => _left = _total);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final l = (_left ?? 1) - 1;
      if (l <= 5 && l > 0) HapticFeedback.selectionClick();
      if (l <= 0) {
        t.cancel();
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
        setState(() => _left = null);
      } else {
        setState(() => _left = l);
      }
    });
  }

  String _clock(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ndT = base * (1 << nd.round());
    final fin = Exposure.reciprocity(ndT, app.reciprocityP);
    final running = _left != null;
    final shown = running ? _left! : fin.ceil();
    final progress = running ? 1 - _left! / _total : 0.0;
    return Scaffold(
      appBar: AppBar(title: const Text('PHƠI LÂU · BULB')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Center(
          child: SizedBox(
            width: 240,
            height: 240,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(child: CircularProgressIndicator(value: running ? progress : 0.0, strokeWidth: 10, color: kAmber, backgroundColor: kLine)),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Label(running ? 'Còn lại' : 'Sẽ phơi'),
                Text(_clock(shown), style: kBig.copyWith(fontSize: 60)),
                const Text('rung báo 5 giây cuối', style: TextStyle(color: kMuted, fontSize: 12)),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 18),
        Box(
          child: Row(children: [
            _stat('Đo được', formatLong(base), kText),
            _stat('Sau kính ND', formatLong(ndT), kText),
            _stat('Đã bù tương hỗ', formatLong(fin), kAmber),
          ]),
        ),
        const SizedBox(height: 18),
        const Label('Thời gian đo được'),
        const SizedBox(height: 8),
        ChoiceRow<double>(
          values: {1 / 8, 0.5, 1.0, 2.0, 4.0, base}.toList()..sort(),
          selected: base,
          label: (v) => formatLong(v),
          wrap: true,
          onChanged: (v) => setState(() => base = v),
        ),
        const SizedBox(height: 16),
        const Label('Kính ND'),
        const SizedBox(height: 8),
        ChoiceRow<double>(
          values: const [0, 3, 6, 10],
          selected: nd,
          label: (v) => v == 0 ? 'Không' : (v == 3 ? 'ND8' : (v == 6 ? 'ND64' : 'ND1000')),
          onChanged: (v) => setState(() => nd = v),
        ),
        const SizedBox(height: 16),
        Row(children: [
          const Expanded(child: Text('Hệ số tương hỗ p (đổi ở tab Hiệu chỉnh)', style: TextStyle(fontSize: 13))),
          Text(app.reciprocityP.toStringAsFixed(2), style: kMono.copyWith(color: kAmber, fontSize: 14)),
        ]),
        const SizedBox(height: 20),
        SizedBox(
          height: 58,
          child: FilledButton(
            onPressed: () => _toggle(fin),
            style: FilledButton.styleFrom(backgroundColor: running ? kWarn : kAmber, foregroundColor: kBg, shape: const StadiumBorder()),
            child: Text(running ? 'DỪNG' : 'BẮT ĐẦU PHƠI', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1)),
          ),
        ),
        const SizedBox(height: 10),
        const Text('Bù tương hỗ dùng công thức t^p — là ước lượng. Mỗi loại phim có hệ số riêng; xem bảng của hãng phim nếu có.',
            style: TextStyle(color: kMuted, fontSize: 12)),
      ]),
    );
  }

  Widget _stat(String l, String v, Color c) => Expanded(
        child: Column(children: [
          Text(l, style: const TextStyle(color: kMuted, fontSize: 11), textAlign: TextAlign.center),
          const SizedBox(height: 2),
          Text(v, style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600, color: c, fontSize: 15)),
        ]),
      );
}

// ───────────────────────── Sunny 16 ─────────────────────────

class Sunny16Screen extends StatefulWidget {
  const Sunny16Screen({super.key});
  @override
  State<Sunny16Screen> createState() => _Sunny16ScreenState();
}

class _Sunny16ScreenState extends State<Sunny16Screen> {
  int w = 0;
  static const weathers = [
    ('Nắng gắt, bóng đổ rõ', 15.0),
    ('Nắng mờ, bóng nhạt', 14.0),
    ('Âm u, không bóng', 13.0),
    ('Mây dày', 12.0),
    ('Bóng râm', 12.0),
    ('Ngay sau hoàng hôn', 9.0),
  ];

  @override
  Widget build(BuildContext context) {
    final ev = weathers[w].$2;
    final evs = Exposure.evSettings(ev, app.iso.toDouble());
    final rows = [16.0, 11.0, 8.0, 5.6, 4.0, 2.8, 2.0];
    return Scaffold(
      appBar: AppBar(title: const Text('SUNNY 16')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Quy tắc kinh nghiệm: trời nắng, khẩu f/16, tốc độ ≈ 1/ISO. Dùng khi không có máy đo; sai số có thể ±1 stop.',
            style: TextStyle(color: kMuted, fontSize: 13)),
        const SizedBox(height: 16),
        const Label('Trời hôm nay'),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < weathers.length; i++)
            ChoiceChip(
              label: Text(weathers[i].$1),
              selected: i == w,
              onSelected: (_) => setState(() => w = i),
              selectedColor: kText,
              labelStyle: TextStyle(color: i == w ? kBg : kText, fontWeight: FontWeight.w600),
              backgroundColor: kCard,
              side: const BorderSide(color: kLineStrong),
              showCheckmark: false,
            ),
        ]),
        const SizedBox(height: 16),
        Box(
          padding: EdgeInsets.zero,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('ISO ${app.iso} · EV100 ước lượng ${ev.toStringAsFixed(0)}', style: const TextStyle(color: kMuted, fontSize: 13)),
              ]),
            ),
            for (final n in rows)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('f/${snapTo(apertureScale(StepSize.third), n).value.label}', style: kBig.copyWith(fontSize: 22)),
                  Text(_shutter(Exposure.shutterFor(evs, n)), style: kBig.copyWith(fontSize: 22, color: kAmber)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        const Text('ISO lấy theo ISO đang chọn ở tab Đo sáng.', style: TextStyle(color: kMuted, fontSize: 12)),
      ]),
    );
  }

  String _shutter(double t) {
    if (t > 32) return formatLong(t);
    final s = snapTo(shutterScale(app.step), t);
    return s.above ? '< 1/8000' : s.value.label;
  }
}
