import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../exposure.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

class MeterScreen extends StatefulWidget {
  const MeterScreen({super.key});
  @override
  State<MeterScreen> createState() => _MeterScreenState();
}

class _MeterScreenState extends State<MeterScreen> with WidgetsBindingObserver {
  StreamSubscription<Reading>? _sub;
  Reading? _live;
  Uint8List? _frame;
  int _orientation = 90;
  String? _error;
  bool _held = false;
  double? _ema; // EV làm mượt
  double? _shown; // EV đang hiện (chỉ đổi khi lệch đủ lớn, để số không nhảy)
  final _evCtl = TextEditingController();
  final _luxCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _evCtl.text = app.manualEv.toStringAsFixed(1);
    _restart();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _evCtl.dispose();
    _luxCtl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _sub?.cancel();
      _sub = null;
    } else if (s == AppLifecycleState.resumed && _sub == null) {
      _restart();
    }
  }

  void _restart() {
    _sub?.cancel();
    _sub = null;
    _live = null;
    _frame = null;
    _error = null;
    _held = false;
    _ema = null;
    _shown = null;
    if (app.source == Source.manual) {
      setState(() {});
      return;
    }
    _sub = readings(
      camera: app.source == Source.camera,
      x: app.regionX,
      y: app.regionY,
      size: app.regionSize,
    ).listen(_onReading, onError: (Object e) {
      if (!mounted) return;
      setState(() => _error = e is PlatformException ? (e.message ?? e.code) : '$e');
    });
    setState(() {});
  }

  void _onReading(Reading r) {
    if (!mounted || _held) return;
    setState(() {
      _live = r;
      _error = null;
      if (r.jpeg != null) {
        _frame = r.jpeg;
        _orientation = r.orientation;
      }
      // Bỏ qua khung khi camera còn đang tự chỉnh sáng (trừ lần đầu).
      if (!r.reliable && _ema != null && r.note.contains('đang chỉnh')) return;
      final e = _ema;
      final next = e == null || (r.ev100 - e).abs() > 2 ? r.ev100 : e + 0.3 * (r.ev100 - e);
      _ema = next;
      final s = _shown;
      if (s == null || (next - s).abs() >= 0.12) _shown = next;
    });
  }

  double? get _rawEv {
    if (app.source == Source.manual) return app.manualEv;
    if (_held) return app.heldRaw;
    return _shown;
  }

  double? get _ev {
    final r = _rawEv;
    if (r == null) return null;
    return r + app.offsetFor(app.source);
  }

  void _measure() {
    HapticFeedback.mediumImpact();
    if (_held) {
      setState(() => _held = false);
      return;
    }
    final raw = _rawEv;
    if (raw == null) return;
    app.update((s) {
      s.heldRaw = raw;
      s.heldEv = raw + s.offsetFor(s.source);
      s.heldSource = s.source;
    });
    if (app.source != Source.manual) setState(() => _held = true);
  }

  void _setMode(int m) {
    app.update((s) => s.meterMode = m);
    setRegion(app.regionX, app.regionY, app.regionSize);
    _ema = null;
    _shown = null;
  }

  void _tapSpot(double sx, double sy) {
    if (_held) return;
    app.update((s) {
      s.meterMode = 0;
      s.spotX = sx;
      s.spotY = sy;
    });
    HapticFeedback.selectionClick();
    setRegion(sx, sy, app.regionSize);
    _ema = null;
    _shown = null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final ev = _ev;
        final cam = app.source == Source.camera;
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _header(),
              _sourceTabs(),
              const SizedBox(height: 10),
              if (cam) _cameraBlock(ev) else _gaugeBlock(ev),
              const SizedBox(height: 14),
              _controls(),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  height: 58,
                  child: FilledButton.icon(
                    onPressed: (ev == null && !_held) ? null : _measure,
                    icon: Icon(_held ? Icons.lock_open : Icons.lock_outline),
                    label: Text(_held ? 'BỎ GIỮ · ĐO LẠI' : 'GIỮ SỐ ĐO NÀY',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1)),
                    style: FilledButton.styleFrom(backgroundColor: kAmber, foregroundColor: kBg, shape: const StadiumBorder()),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Label('Film Meter'),
              Text('ĐO SÁNG', style: kBig.copyWith(fontSize: 28, letterSpacing: 1)),
            ]),
          ),
          IconButton(
            onPressed: () => _explain(context),
            icon: const Icon(Icons.help_outline, color: kMuted, semanticLabel: 'Giải thích các cách đo'),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(99), border: Border.all(color: kLineStrong)),
            child: Text('ISO ${app.iso}', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Widget _sourceTabs() {
    Widget tab(Source s, IconData icon, String title, String sub) {
      final on = app.source == s;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: on ? kRaised : kCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: on ? kAmber : kLine)),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                if (on) return;
                app.update((st) => st.source = s);
                _restart();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                child: Column(children: [
                  Icon(icon, color: on ? kAmber : kMuted, size: 22),
                  const SizedBox(height: 4),
                  Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: on ? kText : kMuted)),
                  Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, color: kMuted)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 17),
      child: Row(children: [
        tab(Source.camera, Icons.photo_camera_back_outlined, 'Camera sau', 'đo phản xạ · có khung ngắm'),
        tab(Source.sensor, Icons.light_mode_outlined, 'Cảm biến trước', 'đo ánh sáng tới'),
        tab(Source.manual, Icons.edit_outlined, 'Nhập tay', 'EV hoặc lux'),
      ]),
    );
  }

  /// Camera: khung ngắm bên trái, kết quả bên phải.
  Widget _cameraBlock(double? ev) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 11,
            child: Viewfinder(
              jpeg: _frame,
              orientation: _orientation,
              mode: app.meterMode,
              spotX: app.spotX,
              spotY: app.spotY,
              held: _held,
              onTap: _tapSpot,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(flex: 8, child: _readout(ev, compact: true)),
        ]),
        const SizedBox(height: 10),
        ChoiceRow<int>(
          values: const [0, 1, 2],
          selected: app.meterMode,
          label: (m) => m == 0 ? 'Điểm' : (m == 1 ? 'Vùng giữa' : 'Trung bình'),
          onChanged: _setMode,
        ),
        const SizedBox(height: 6),
        Text(
          app.meterMode == 0
              ? 'Chạm vào khung ngắm để chọn điểm cần đo (vòng tròn cam). Nên đặt vào vùng xám trung tính: da mặt, cỏ, đường nhựa.'
              : (app.meterMode == 1 ? 'Đo khung vuông cam ở giữa (≈ 30% khung hình).' : 'Đo trung bình cả khung hình.'),
          style: const TextStyle(color: kMuted, fontSize: 12),
        ),
      ]),
    );
  }

  Widget _gaugeBlock(double? ev) {
    final sensor = app.source == Source.sensor;
    return Column(children: [
      if (sensor)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Box(
            child: Row(children: [
              Icon(Icons.smartphone, color: kAmber, size: 34),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Cảm biến ánh sáng nằm ở MẶT TRƯỚC (cạnh camera selfie / loa thoại). '
                  'Đứng ở chỗ chủ thể, quay mặt trước điện thoại về phía máy ảnh. Không cần nhìn màn hình khi đo.',
                  style: TextStyle(fontSize: 12.5, height: 1.4),
                ),
              ),
            ]),
          ),
        ),
      if (!sensor) _manualInputs(),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(_held ? 'ĐÃ GIỮ SỐ ĐO' : (sensor ? 'ĐO TRỰC TIẾP' : 'NHẬP TAY'), style: kMono.copyWith(color: _held ? kAmber : kMuted)),
          Text(ev == null ? 'EV —' : 'EV100 ${ev.toStringAsFixed(1)} · ${_lux(ev)} lux', style: kMono.copyWith(color: kAmber)),
        ]),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Gauge(ev: ev)),
      _readout(ev),
    ]);
  }

  String _lux(double ev) {
    final l = Exposure.luxFromEv100(ev);
    return l >= 100 ? l.round().toString() : l.toStringAsFixed(1);
  }

  Widget _readout(double? ev, {bool compact = false}) {
    String big = '—';
    String sub = '';
    Color subColor = kMuted;
    String? warn;
    if (ev != null) {
      final evs = Exposure.evSettings(ev, app.iso.toDouble(), comp: app.comp, nd: app.nd);
      if (app.priority == Priority.aperture) {
        final t = Exposure.shutterFor(evs, app.aperture);
        if (t > 32) {
          big = formatLong(t);
          sub = 'Phơi Bulb';
        } else {
          final sn = snapTo(shutterScale(app.step), t);
          big = sn.value.label;
          if (sn.below) warn = 'Dư sáng: khép khẩu hoặc thêm ND';
        }
        if (t > 1) {
          sub = 'Bù tương hỗ: ${formatLong(Exposure.reciprocity(t, app.reciprocityP))}';
          subColor = kWarn;
        }
      } else {
        final sn = snapTo(apertureScale(app.step), Exposure.apertureFor(evs, app.shutter));
        big = 'f/${sn.value.label}';
        if (sn.below) warn = 'Thiếu sáng: giảm tốc độ';
        if (sn.above) warn = 'Dư sáng: tăng tốc độ hoặc thêm ND';
      }
    }
    final cam = app.source == Source.camera;
    final note = _error ?? ((_live != null && !_held && app.source != Source.manual) ? _live!.note : '');
    final bad = _error != null || (_live != null && !_live!.reliable && !_held && app.source != Source.manual);
    final fixed = app.priority == Priority.aperture
        ? 'ở f/${snapTo(apertureScale(app.step), app.aperture).value.label}'
        : 'ở ${snapTo(shutterScale(app.step), app.shutter).value.label}';
    return Column(
      crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        if (compact) Text(_held ? 'ĐÃ GIỮ' : 'TRỰC TIẾP', style: kMono.copyWith(color: _held ? kAmber : kMuted)),
        Label(app.priority == Priority.aperture ? 'Tốc độ' : 'Khẩu độ'),
        FittedBox(fit: BoxFit.scaleDown, child: Text(big, style: kBig.copyWith(fontSize: compact ? 54 : 68))),
        Text(fixed, style: const TextStyle(color: kMuted, fontSize: 12)),
        if (cam && ev != null) ...[
          const SizedBox(height: 6),
          Text('EV100 ${ev.toStringAsFixed(1)}', style: kMono.copyWith(color: kAmber)),
        ],
        if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: TextStyle(color: subColor, fontSize: 12, fontWeight: FontWeight.w600))),
        if (warn != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(warn, style: const TextStyle(color: kWarn, fontSize: 12))),
        if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: TextStyle(color: bad ? kWarn : kMuted, fontSize: 12))),
      ],
    );
  }

  Widget _controls() {
    final apScale = apertureScale(app.step);
    final ssScale = shutterScale(app.step);
    final apIdx = snapTo(apScale, app.aperture).index;
    final ssIdx = snapTo(ssScale, app.shutter).index;
    final apPri = app.priority == Priority.aperture;
    final stop = app.step.stop;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        Expanded(
          child: StepperBox(
            label: 'ISO',
            value: '${app.iso}',
            onMinus: app.isoIndex > 0 ? () => app.update((s) => s.isoIndex--) : null,
            onPlus: app.isoIndex < isoScale.length - 1 ? () => app.update((s) => s.isoIndex++) : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StepperBox(
            label: apPri ? 'Khẩu · khoá' : 'Tốc độ · khoá',
            highlight: true,
            value: apPri ? 'f/${apScale[apIdx].label}' : ssScale[ssIdx].label,
            onTap: () => app.update((s) => s.priority = apPri ? Priority.shutter : Priority.aperture),
            onMinus: apPri
                ? (apIdx > 0 ? () => app.update((s) => s.aperture = apScale[apIdx - 1].exact) : null)
                : (ssIdx > 0 ? () => app.update((s) => s.shutter = ssScale[ssIdx - 1].exact) : null),
            onPlus: apPri
                ? (apIdx < apScale.length - 1 ? () => app.update((s) => s.aperture = apScale[apIdx + 1].exact) : null)
                : (ssIdx < ssScale.length - 1 ? () => app.update((s) => s.shutter = ssScale[ssIdx + 1].exact) : null),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StepperBox(
            label: 'Bù sáng',
            value: formatStops(app.comp),
            onMinus: app.comp > -5 ? () => app.update((s) => s.comp = ((s.comp - stop) * 6).round() / 6) : null,
            onPlus: app.comp < 5 ? () => app.update((s) => s.comp = ((s.comp + stop) * 6).round() / 6) : null,
          ),
        ),
      ]),
    );
  }

  Widget _manualInputs() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _evCtl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: const InputDecoration(labelText: 'EV100'),
            onChanged: (v) {
              final x = double.tryParse(v.replaceAll(',', '.'));
              if (x != null) {
                _luxCtl.text = '';
                app.update((s) => s.manualEv = x);
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _luxCtl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'hoặc lux'),
            onChanged: (v) {
              final x = double.tryParse(v.replaceAll(',', '.'));
              if (x != null && x > 0) {
                final e = Exposure.ev100FromLux(x);
                _evCtl.text = e.toStringAsFixed(1);
                app.update((s) => s.manualEv = e);
              }
            },
          ),
        ),
      ]),
    );
  }
}

void _explain(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: kCard,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('3 CÁCH ĐO KHÁC NHAU THẾ NÀO?', style: kBig.copyWith(fontSize: 22)),
          const SizedBox(height: 14),
          const _Explain(
            icon: Icons.photo_camera_back_outlined,
            title: 'Camera sau — đo phản xạ',
            body: 'Đo ánh sáng HẮT RA từ chủ thể, giống máy đo trong thân máy ảnh. Bạn đứng ở chỗ máy ảnh, '
                'hướng camera sau vào cảnh và nhìn khung ngắm để chọn đúng chỗ cần đo. Nhanh, tiện, đo điểm được từ xa. '
                'Lưu ý: chủ thể quá trắng (áo trắng, tường trắng) hoặc quá đen sẽ làm số đo lệch — hãy đo vào vùng xám trung tính.',
          ),
          const _Explain(
            icon: Icons.light_mode_outlined,
            title: 'Cảm biến trước — đo ánh sáng tới',
            body: 'Đo ánh sáng CHIẾU VÀO chủ thể bằng cảm biến nhỏ ở mặt trước (thứ giúp điện thoại tự chỉnh độ sáng màn hình). '
                'Bạn đứng ở chỗ chủ thể, quay mặt trước về phía máy ảnh. Không bị đánh lừa bởi màu áo hay nền, '
                'nhưng không có khung ngắm và phải đi tới chỗ chủ thể. Mặt sau điện thoại không có cảm biến này — '
                'muốn đo từ phía sau thì dùng Camera sau.',
          ),
          const _Explain(
            icon: Icons.edit_outlined,
            title: 'Nhập tay',
            body: 'Gõ EV hoặc lux từ một máy đo khác, app tính khẩu và tốc độ cho ISO của bạn.',
          ),
          const SizedBox(height: 6),
          const Text('Mỗi điện thoại lệch một chút: làm vài lần thử ở tab Hiệu chỉnh để app tự bù.',
              style: TextStyle(color: kMuted, fontSize: 12)),
        ]),
      ),
    ),
  );
}

class _Explain extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _Explain({required this.icon, required this.title, required this.body});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: kAmber),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 4),
              Text(body, style: const TextStyle(color: kMuted, fontSize: 13, height: 1.45)),
            ]),
          ),
        ]),
      );
}

/// Khung ngắm từ camera sau, có vùng đo vẽ chồng lên. Chạm để chọn điểm đo.
class Viewfinder extends StatelessWidget {
  final Uint8List? jpeg;
  final int orientation; // độ cần xoay ảnh theo chiều kim đồng hồ
  final int mode;
  final double spotX;
  final double spotY;
  final bool held;
  final void Function(double sx, double sy) onTap;
  const Viewfinder({
    super.key,
    required this.jpeg,
    required this.orientation,
    required this.mode,
    required this.spotX,
    required this.spotY,
    required this.held,
    required this.onTap,
  });

  int get _q => ((orientation ~/ 90) % 4 + 4) % 4;

  /// Từ toạ độ trên màn hình (u, v) sang toạ độ ảnh cảm biến.
  (double, double) _toSensor(double u, double v) {
    switch (_q) {
      case 1:
        return (v, 1 - u);
      case 2:
        return (1 - u, 1 - v);
      case 3:
        return (1 - v, u);
      default:
        return (u, v);
    }
  }

  (double, double) _toScreen(double x, double y) {
    switch (_q) {
      case 1:
        return (1 - y, x);
      case 2:
        return (1 - x, 1 - y);
      case 3:
        return (y, 1 - x);
      default:
        return (x, y);
    }
  }

  @override
  Widget build(BuildContext context) {
    final portrait = _q.isOdd;
    return AspectRatio(
      aspectRatio: portrait ? 3 / 4 : 4 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(builder: (c, b) {
          final w = b.maxWidth;
          final h = b.maxHeight;
          final size = mode == 0 ? 0.1 : (mode == 1 ? 0.3 : 1.0);
          final (cu, cv) = mode == 0 ? _toScreen(spotX, spotY) : (0.5, 0.5);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              final (sx, sy) = _toSensor(
                (d.localPosition.dx / w).clamp(0.0, 1.0).toDouble(),
                (d.localPosition.dy / h).clamp(0.0, 1.0).toDouble(),
              );
              onTap(sx, sy);
            },
            child: Stack(fit: StackFit.expand, children: [
              Container(color: const Color(0xFF2A241D)),
              if (jpeg != null)
                RotatedBox(quarterTurns: _q, child: Image.memory(jpeg!, gaplessPlayback: true, fit: BoxFit.fill))
              else
                const Center(child: Text('Đang mở camera sau…', style: TextStyle(color: kMuted, fontSize: 12))),
              CustomPaint(painter: _FinderPainter(cu * w, cv * h, size, mode, held)),
              if (held)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(6)),
                    child: Text('AE-L', style: kMono.copyWith(color: kAmber)),
                  ),
                ),
            ]),
          );
        }),
      ),
    );
  }
}

class _FinderPainter extends CustomPainter {
  final double cx;
  final double cy;
  final double frac;
  final int mode;
  final bool held;
  _FinderPainter(this.cx, this.cy, this.frac, this.mode, this.held);

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Paint()
      ..color = kText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const l = 16.0;
    const m = 8.0;
    final w = size.width;
    final h = size.height;
    canvas.drawPath(Path()..moveTo(m, m + l)..lineTo(m, m)..lineTo(m + l, m), corner);
    canvas.drawPath(Path()..moveTo(w - m - l, m)..lineTo(w - m, m)..lineTo(w - m, m + l), corner);
    canvas.drawPath(Path()..moveTo(m, h - m - l)..lineTo(m, h - m)..lineTo(m + l, h - m), corner);
    canvas.drawPath(Path()..moveTo(w - m - l, h - m)..lineTo(w - m, h - m)..lineTo(w - m, h - m - l), corner);
    if (mode == 2) return;
    final p = Paint()
      ..color = held ? kRed : kAmber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    if (mode == 0) {
      final r = (w < h ? w : h) * 0.1;
      canvas.drawCircle(Offset(cx, cy), r, p);
      canvas.drawCircle(Offset(cx, cy), 3, Paint()..color = held ? kRed : kAmber);
    } else {
      canvas.drawRect(Rect.fromCenter(center: Offset(cx, cy), width: w * frac, height: h * frac), p);
    }
  }

  @override
  bool shouldRepaint(_FinderPainter o) => o.cx != cx || o.cy != cy || o.frac != frac || o.mode != mode || o.held != held;
}
