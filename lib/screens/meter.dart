import 'dart:async';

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
  final List<double> _recent = [];
  String? _error;
  bool _held = false;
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
    _recent.clear();
    _live = null;
    _error = null;
    _held = false;
    if (app.source == Source.manual) {
      setState(() {});
      return;
    }
    _sub = readings(camera: app.source == Source.camera, center: app.centerWeighted).listen((r) {
      if (!mounted || _held) return;
      setState(() {
        _live = r;
        _recent.add(r.ev100);
        if (_recent.length > 9) _recent.removeAt(0);
      });
    }, onError: (Object e) {
      if (!mounted) return;
      setState(() => _error = e is PlatformException ? (e.message ?? e.code) : '$e');
    });
    setState(() {});
  }

  /// EV thô hiện tại: trung vị vài số đo gần nhất cho ổn định.
  double? get _rawEv {
    if (app.source == Source.manual) return app.manualEv;
    if (_held) return app.heldRaw;
    if (_recent.isEmpty) return null;
    final s = [..._recent]..sort();
    return s[s.length ~/ 2];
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final ev = _ev;
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _header(),
              const Sprockets(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(_held ? 'ĐÃ GIỮ SỐ ĐO' : (app.source == Source.manual ? 'NHẬP TAY' : 'ĐO TRỰC TIẾP'),
                      style: kMono.copyWith(color: _held ? kAmber : kMuted)),
                  Text(ev == null ? 'EV —' : 'EV100 ${ev.toStringAsFixed(1)} · ${_lux(ev)} lux', style: kMono.copyWith(color: kAmber)),
                ]),
              ),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Gauge(ev: ev)),
              _result(ev),
              const SizedBox(height: 14),
              _controls(),
              const SizedBox(height: 14),
              _sourcePicker(),
              if (app.source == Source.manual) _manualInputs(),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  height: 58,
                  child: FilledButton.icon(
                    onPressed: (ev == null && !_held) ? null : _measure,
                    icon: Icon(_held ? Icons.refresh : Icons.wb_sunny_outlined),
                    label: Text(_held ? 'ĐO LẠI' : 'ĐO & GIỮ', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1)),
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

  String _lux(double ev) {
    final l = Exposure.luxFromEv100(ev);
    return l >= 100 ? l.round().toString() : l.toStringAsFixed(1);
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Label('Film Meter'),
              Text('ĐO SÁNG', style: kBig.copyWith(fontSize: 28, letterSpacing: 1)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(99), border: Border.all(color: kLineStrong)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: const BoxDecoration(color: kAmber, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text('ISO ${app.iso}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      );

  Widget _result(double? ev) {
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
          if (sn.below) warn = 'Dư sáng: không có tốc độ đủ nhanh, khép khẩu hoặc thêm ND';
        }
        if (t > 1) {
          final tc = Exposure.reciprocity(t, app.reciprocityP);
          sub = 'Bù tương hỗ (p ${app.reciprocityP.toStringAsFixed(2)}): ${formatLong(tc)}';
          subColor = kWarn;
        }
      } else {
        final n = Exposure.apertureFor(evs, app.shutter);
        final sn = snapTo(apertureScale(app.step), n);
        big = 'f/${sn.value.label}';
        if (sn.below) warn = 'Thiếu sáng: cần khẩu lớn hơn f/1, hãy giảm tốc độ';
        if (sn.above) warn = 'Dư sáng: cần khép hơn f/32, hãy tăng tốc độ hoặc thêm ND';
      }
    }
    final note = _error ?? ((_live != null && !_held && app.source != Source.manual) ? _live!.note : '');
    final unreliable = _error != null || (_live != null && !_live!.reliable && !_held && app.source != Source.manual);
    return Column(children: [
      Label(app.priority == Priority.aperture ? 'Tốc độ màn trập' : 'Khẩu độ'),
      Text(big, style: kBig.copyWith(fontSize: 68)),
      if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: TextStyle(color: subColor, fontSize: 13, fontWeight: FontWeight.w600))),
      if (warn != null) Padding(padding: const EdgeInsets.fromLTRB(20, 6, 20, 0), child: Text(warn, textAlign: TextAlign.center, style: const TextStyle(color: kWarn, fontSize: 13))),
      if (note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Text(note, textAlign: TextAlign.center, style: TextStyle(color: unreliable ? kWarn : kMuted, fontSize: 13)),
        ),
    ]);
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

  Widget _sourcePicker() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(children: [
        ChoiceRow<Source>(
          values: Source.values,
          selected: app.source,
          label: (s) => s == Source.camera ? 'Camera' : (s == Source.sensor ? 'Cảm biến' : 'Nhập tay'),
          onChanged: (s) {
            app.update((st) => st.source = s);
            _restart();
          },
        ),
        if (app.source == Source.camera) ...[
          const SizedBox(height: 8),
          ChoiceRow<bool>(
            values: const [true, false],
            selected: app.centerWeighted,
            label: (b) => b ? 'Đo vùng giữa' : 'Đo trung bình cả khung',
            onChanged: (b) {
              app.update((st) => st.centerWeighted = b);
              _restart();
            },
          ),
          const SizedBox(height: 8),
          const Text('Hướng camera sau vào chủ thể. Vùng giữa ≈ 30% khung hình.', style: TextStyle(color: kMuted, fontSize: 12)),
        ],
        if (app.source == Source.sensor) ...[
          const SizedBox(height: 8),
          const Text('Đo ánh sáng tới: đứng ở chỗ chủ thể, quay MẶT TRƯỚC điện thoại (cạnh loa thoại) về phía máy ảnh.',
              style: TextStyle(color: kMuted, fontSize: 12)),
        ],
      ]),
    );
  }

  Widget _manualInputs() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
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
