import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../colortemp.dart';
import '../exposure.dart';
import '../native.dart';
import '../rolls.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'rolls.dart';

const _modeNames = ['Điểm', 'Vùng giữa', 'Trung bình'];

class MeterScreen extends StatefulWidget {
  /// Đang hiện trên màn hình: chỉ bật camera khi true.
  final bool active;
  const MeterScreen({super.key, this.active = true});
  @override
  State<MeterScreen> createState() => _MeterScreenState();
}

class _MeterScreenState extends State<MeterScreen> with WidgetsBindingObserver {
  StreamSubscription<Reading>? _sub;
  Reading? _live;
  int _texture = -1;
  bool _handles = false;
  int _orientation = 90;
  int? _snapIdx; // nấc đang hiện, giữ lại khi số đo chỉ dao động quanh ranh giới
  String? _error;
  bool _held = false;
  double? _ema; // EV làm mượt
  final List<double> _recent = [];
  double? _shown; // EV đang hiện (chỉ đổi khi lệch đủ lớn, để số không nhảy)
  final _evCtl = TextEditingController();
  final _luxCtl = TextEditingController();
  double _cct = 0; // nhiệt độ màu đang hiện (K)
  String _lastAp = ''; // khẩu và tốc độ đang hiện, để ghi vào sổ
  String _lastSs = '';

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
  void didUpdateWidget(MeterScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      if (widget.active) {
        _restart();
      } else {
        _sub?.cancel();
        _sub = null;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _sub?.cancel();
      _sub = null;
    } else if (s == AppLifecycleState.resumed && _sub == null && widget.active) {
      _restart();
    }
  }

  void _restart() {
    _sub?.cancel();
    _sub = null;
    _live = null;
    _texture = -1;
    _snapIdx = null;
    _error = null;
    _held = false;
    _ema = null;
    _recent.clear();
    _shown = null;
    _snapIdx = null;
    if (app.source == Source.manual || !widget.active) {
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
    var changed = _error != null || r.texture != _texture || r.handlesRotation != _handles || r.orientation != _orientation;
    if ((_live?.note ?? '') != r.note || (_live?.reliable ?? true) != r.reliable) changed = true;
    _live = r;
    _error = null;
    _texture = r.texture;
    _handles = r.handlesRotation;
    _orientation = r.orientation;
    // Khi camera còn đang tự chỉnh sáng thì chưa lấy số (trừ lần đầu).
    if (r.reliable || _ema == null || r.note.isNotEmpty) {
      // Trung vị 3 khung gần nhất để lọc nhiễu, rồi:
      // ánh sáng đổi rõ (≥ 2/3 stop) → nhảy thẳng tới số mới, không đi qua các nấc ở giữa;
      // dao động nhỏ → làm mượt nhẹ để số không rung.
      _recent.add(r.ev100);
      if (_recent.length > 3) _recent.removeAt(0);
      final sorted = [..._recent]..sort();
      final med = sorted[sorted.length ~/ 2];
      final e = _ema;
      final next = e == null || (med - e).abs() >= 0.66 ? med : e + 0.5 * (med - e);
      _ema = next;
      final s = _shown;
      if (s == null || (next - s).abs() >= 0.12) {
        _shown = next;
        changed = true;
      }
    }
    if (r.cct > 0 && (r.cct - _cct).abs() >= 100) {
      _cct = r.cct;
      changed = true;
    }
    if (changed) setState(() {});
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

  void _hold() {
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

  void _cycleMode() {
    final m = (app.meterMode + 1) % 3;
    app.update((s) => s.meterMode = m);
    setRegion(app.regionX, app.regionY, app.regionSize);
    _ema = null;
    _recent.clear();
    _shown = null;
    _snapIdx = null;
    HapticFeedback.selectionClick();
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
    _recent.clear();
    _shown = null;
    _snapIdx = null;
  }

  Future<void> _pickSource() async {
    final i = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('Đo bằng gì?', style: arch(22, weight: 700, width: 75))),
          _sourceRow(c, 0, 'Camera sau', 'Đo ánh sáng hắt ra từ chủ thể. Đứng ở chỗ máy ảnh, nhìn khung ngắm và chạm vào chỗ cần đo. '
              'Chủ thể quá trắng hoặc quá đen sẽ làm lệch số đo.'),
          _sourceRow(c, 1, 'Cảm biến trước', 'Đo ánh sáng chiếu vào chủ thể bằng cảm biến nhỏ ở mặt trước, cạnh camera selfie. '
              'Đứng ở chỗ chủ thể, quay mặt trước về phía máy ảnh. Mặt sau điện thoại không có cảm biến này.'),
          _sourceRow(c, 2, 'Nhập tay', 'Gõ EV hoặc lux từ một máy đo khác.'),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (i == null || i == app.source.index) return;
    app.update((s) => s.source = Source.values[i]);
    _restart();
  }

  Widget _sourceRow(BuildContext c, int i, String title, String body) {
    final on = app.source.index == i;
    return InkWell(
      onTap: () => Navigator.pop(c, i),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: arch(18, weight: on ? 700 : 500)),
              const SizedBox(height: 4),
              Text(body, style: arch(14, color: kMuted, height: 1.45)),
            ]),
          ),
          if (on)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 8),
              child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
            ),
        ]),
      ),
    );
  }

  Future<void> _pickIso() async {
    final i = await pickFromList(context, title: 'ISO của phim', items: [for (final v in isoScale) '$v'], selected: app.isoIndex);
    if (i != null) app.update((s) => s.isoIndex = i);
  }

  Future<void> _pickLocked() async {
    final apPri = app.priority == Priority.aperture;
    final scale = apPri ? apertureScale(app.step) : shutterScale(app.step);
    final cur = snapTo(scale, apPri ? app.aperture : app.shutter).index;
    final i = await pickFromList(
      context,
      title: apPri ? 'Khoá khẩu' : 'Khoá tốc độ',
      items: [for (final v in scale) apPri ? 'f/${_comma(v.label)}' : v.label],
      selected: cur,
      footer: TextButton(
        onPressed: () {
          Navigator.pop(context);
          app.update((s) => s.priority = apPri ? Priority.shutter : Priority.aperture);
        },
        style: TextButton.styleFrom(foregroundColor: kText, padding: EdgeInsets.zero),
        child: Text(apPri ? 'Khoá tốc độ thay vì khẩu' : 'Khoá khẩu thay vì tốc độ', style: arch(15, weight: 600).copyWith(decoration: TextDecoration.underline)),
      ),
    );
    if (i == null) return;
    app.update((s) => apPri ? s.aperture = scale[i].exact : s.shutter = scale[i].exact);
  }

  Future<void> _pickComp() async {
    final stop = app.step.stop;
    final vals = <double>[for (var v = -3.0; v <= 3.0001; v += stop) (v * 6).round() / 6];
    var cur = 0;
    for (var i = 0; i < vals.length; i++) {
      if ((vals[i] - app.comp).abs() < (vals[cur] - app.comp).abs()) cur = i;
    }
    final i = await pickFromList(context, title: 'Bù sáng (stop)', items: [for (final v in vals) _comma(formatStops(v))], selected: cur);
    if (i != null) app.update((s) => s.comp = vals[i]);
  }

  /// Vuốt dọc trên một cột để tăng / giảm từng nấc.
  void _nudge(String which, int dir) {
    HapticFeedback.selectionClick();
    final stop = app.step.stop;
    switch (which) {
      case 'iso':
        app.update((s) => s.isoIndex = (s.isoIndex + dir).clamp(0, isoScale.length - 1));
      case 'lock':
        final apPri = app.priority == Priority.aperture;
        final scale = apPri ? apertureScale(app.step) : shutterScale(app.step);
        final i = (snapTo(scale, apPri ? app.aperture : app.shutter).index + dir).clamp(0, scale.length - 1);
        app.update((s) => apPri ? s.aperture = scale[i].exact : s.shutter = scale[i].exact);
      case 'comp':
        app.update((s) => s.comp = (((s.comp + dir * stop) * 6).round() / 6).clamp(-5.0, 5.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, rollStore]),
      builder: (context, _) {
        final ev = _ev;
        final h = MediaQuery.of(context).size.height;
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            SizedBox(height: (h * 0.45).clamp(300.0, 440.0), child: _top()),
            _readout(ev),
            if (app.source == Source.camera) _colorRow(),
            _values(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text('Chạm vào số để chọn, hoặc vuốt lên xuống để đổi từng nấc.', style: arch(13, color: kMuted, height: 1.45)),
            ),
            _rollBar(ev),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: FilledButton(
                      onPressed: (ev == null && !_held) ? null : _hold,
                      style: FilledButton.styleFrom(backgroundColor: kText, foregroundColor: kBg, shape: const StadiumBorder()),
                      child: Text(_held ? 'Bỏ giữ, đo tiếp' : 'Giữ số đo', style: arch(16, weight: 600, color: kBg)),
                    ),
                  ),
                ),
                if (app.source == Source.camera) ...[
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: OutlinedButton(
                      onPressed: _cycleMode,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                        side: const BorderSide(color: kText, width: 1.5),
                        foregroundColor: kText,
                      ),
                      child: _ModeIcon(app.meterMode),
                    ),
                  ),
                ],
              ]),
            ),
          ],
        );
      },
    );
  }

  Widget _top() {
    final pillRow = Row(children: [
        _Pill(text: _sourceName(), bold: true, onTap: _pickSource),
        const Spacer(),
        if (_held) const _Pill(text: 'Đang giữ', dot: true),
        if (_held) const SizedBox(width: 6),
        if (app.source == Source.camera) _Pill(text: _modeNames[app.meterMode], onTap: _cycleMode),
      ]);
    final top = MediaQuery.of(context).padding.top;
    final pills = Positioned(top: top + 12, left: 16, right: 16, child: pillRow);
    if (app.source == Source.camera) {
      return Stack(fit: StackFit.expand, children: [
        Viewfinder(
          texture: _texture,
          handlesRotation: _handles,
          orientation: _orientation,
          mode: app.meterMode,
          spotX: app.spotX,
          spotY: app.spotY,
          held: _held,
          onTap: _tapSpot,
        ),
        pills,
      ]);
    }
    if (app.source == Source.sensor) {
      final lux = _live?.lux;
      return Container(
        color: kCard,
        padding: EdgeInsets.fromLTRB(16, top + 12, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            pillRow,
            const SizedBox(height: 16),
            Label(_held ? 'Ánh sáng tới (đã giữ)' : 'Ánh sáng tới'),
            Text(lux == null ? '—' : '${lux >= 100 ? lux.round() : lux.toStringAsFixed(1)} lux', style: arch(56, weight: 700, width: 62)),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const _PhoneFront(),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Cảm biến nằm ở mặt trước, cạnh camera selfie. Đứng ở chỗ chủ thể và quay mặt trước điện thoại về phía máy ảnh.',
                  style: arch(14, height: 1.45),
                ),
              ),
            ]),
          ]),
      );
    }
    return Container(
      color: kCard,
      padding: EdgeInsets.fromLTRB(16, top + 12, 20, 0),
      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          pillRow,
          const SizedBox(height: 16),
          const Label('Gõ số đo từ máy đo khác'),
          const SizedBox(height: 8),
          TextField(
            controller: _evCtl,
            style: arch(44, weight: 700, width: 75),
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
          const SizedBox(height: 8),
          TextField(
            controller: _luxCtl,
            style: arch(24, weight: 500, width: 75),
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
          const SizedBox(height: 16),
        ])),
    );
  }

  String _sourceName() => app.source == Source.camera ? 'Camera sau' : (app.source == Source.sensor ? 'Cảm biến trước' : 'Nhập tay');

  Widget _readout(double? ev) {
    String big = '—';
    String? sub;
    String? warn;
    final apPri = app.priority == Priority.aperture;
    if (ev != null) {
      final evs = Exposure.evSettings(ev, app.iso.toDouble(), comp: app.comp, nd: app.nd + app.filterStops);
      if (apPri) {
        final t = Exposure.shutterFor(evs, app.aperture);
        if (t > 32) {
          big = formatLong(t);
          sub = 'Phơi Bulb';
        } else {
          final scale = shutterScale(app.step);
          final sn = _stable(scale, t);
          big = scale[sn.index].label;
          if (sn.below) warn = 'Dư sáng: không có tốc độ đủ nhanh. Khép khẩu hoặc dùng kính ND.';
        }
        _lastSs = big;
        _lastAp = 'f/${snapTo(apertureScale(app.step), app.aperture).value.label}';
        if (t > 1) sub = 'Bù tương hỗ: phơi ${formatLong(Exposure.reciprocity(t, app.reciprocityP))}';
      } else {
        final scale = apertureScale(app.step);
        final sn = _stable(scale, Exposure.apertureFor(evs, app.shutter));
        big = 'f/${_comma(scale[sn.index].label)}';
        _lastAp = 'f/${scale[sn.index].label}';
        _lastSs = snapTo(shutterScale(app.step), app.shutter).value.label;
        if (sn.below) warn = 'Thiếu sáng: cần khẩu lớn hơn f/1. Giảm tốc độ.';
        if (sn.above) warn = 'Dư sáng: cần khép hơn f/32. Tăng tốc độ hoặc dùng kính ND.';
      }
    }
    final live = _live;
    final note = _error ?? ((live != null && !_held && app.source != Source.manual) ? live.note : '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Label(apPri ? 'Tốc độ' : 'Khẩu'),
              SizedBox(
                height: 104,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 90),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0, 0.05), end: Offset.zero).animate(a), child: child),
                  ),
                  child: FittedBox(
                    key: ValueKey(big),
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(big, style: arch(112, weight: 700, width: 62, height: 0.9).copyWith(letterSpacing: -2)),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Label('EV'),
              ev == null
                  ? Text('—', style: arch(30, weight: 600, width: 75))
                  : TweenAnimationBuilder<double>(
                      tween: Tween(end: ev),
                      duration: const Duration(milliseconds: 100),
                      curve: Curves.easeOutCubic,
                      builder: (c, v, _) => Text(_comma(v.toStringAsFixed(1)), style: arch(30, weight: 600, width: 75)),
                    ),
            ]),
          ),
        ]),
        // Dòng trạng thái luôn giữ chỗ cố định: chữ hiện / ẩn không làm các hàng bên dưới nhảy.
        SizedBox(
          height: 40,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, if (cur != null) cur]),
            child: Padding(
              key: ValueKey('${warn ?? ''}|${note}|${sub ?? ''}'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                warn ?? (note.isNotEmpty ? note : (sub ?? '')),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: arch(14, weight: warn == null && note.isEmpty ? 600 : 400, color: warn != null || _error != null ? kWarn : (note.isNotEmpty ? kMuted : kText)),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  /// Làm tròn về nấc, nhưng giữ nấc cũ nếu số đo mới vẫn còn gần nó (tránh nhảy qua lại 1/13 ↔ 1/15).
  Snap _stable(List<ScaleValue> scale, double v) {
    final sn = snapTo(scale, v);
    final prev = _snapIdx;
    if (prev != null && prev < scale.length && (log2(v / scale[prev].exact)).abs() < app.step.stop / 2 + 0.05) {
      _snapIdx = prev;
      return Snap(scale[prev], prev, sn.below, sn.above);
    }
    _snapIdx = sn.index;
    return sn;
  }

  // ---------- Màu ánh sáng ----------
  Widget _colorRow() {
    final k = _cct;
    final adv = k > 0 ? adviseFilter(k, app.film) : null;
    final f = filterByName(app.colorFilter);
    String tail;
    if (adv == null) {
      tail = 'Đang đo màu ánh sáng…';
    } else if (f != null) {
      tail = 'Đang gắn kính ${f.name}';
    } else if (adv.filter == null) {
      tail = 'Hợp phim ${app.film.short}';
    } else {
      tail = 'Phim ${app.film.short}: nên gắn ${adv.filter!.name}';
    }
    final warn = adv != null && f == null && adv.filter != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
      child: Material(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _openColor,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
            child: Row(children: [
              Container(width: 14, height: 14, decoration: BoxDecoration(color: _kelvinColor(k), shape: BoxShape.circle, border: Border.all(color: kLine))),
              const SizedBox(width: 10),
              Text(kelvinLabel(k), style: arch(15, weight: 700)),
              const SizedBox(width: 8),
              Expanded(child: Text(tail, maxLines: 1, overflow: TextOverflow.ellipsis, style: arch(14, weight: warn ? 600 : 400, color: warn ? kRed : kMuted))),
              const Icon(Icons.chevron_right, size: 20, color: kMuted),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _openColor() async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => ColorSheet(kelvinOf: () => _cct),
    );
  }

  // ---------- Sổ ghi khung hình ----------
  Widget _rollBar(double? ev) {
    final r = rollStore.active;
    if (r == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Row(children: [
          Expanded(child: Text('Chưa mở cuộn phim nào để ghi khung.', style: arch(14, color: kMuted))),
          TextButton(
            onPressed: () => showNewRollSheet(context),
            style: TextButton.styleFrom(foregroundColor: kText),
            child: Text('Mở cuộn mới', style: arch(15, weight: 700).copyWith(decoration: TextDecoration.underline)),
          ),
        ]),
      );
    }
    final full = r.left == 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(border: Border.all(color: kLine), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: arch(15, weight: 700)),
              const SizedBox(height: 2),
              Text(full ? 'ISO ${r.iso} · đã hết ${r.exposures} kiểu' : 'ISO ${r.iso} · kiểu ${r.nextNo}/${r.exposures} · còn ${r.left}',
                  style: arch(13, color: full || r.left <= 3 ? kRed : kMuted, weight: full || r.left <= 3 ? 600 : 400)),
            ]),
          ),
          SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: ev == null ? null : () => _logFrame(r, ev),
              style: FilledButton.styleFrom(backgroundColor: kRed, foregroundColor: Colors.white, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18)),
              child: Text('Ghi khung', style: arch(15, weight: 700, color: Colors.white)),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _logFrame(Roll r, double ev) async {
    HapticFeedback.mediumImpact();
    final f = Frame(
      no: r.nextNo,
      aperture: _lastAp,
      shutter: _lastSs,
      ev: ev,
      comp: app.comp,
      nd: app.nd,
      filter: app.colorFilter,
      kelvin: app.source == Source.camera && _cct > 0 ? ((_cct / 100).round() * 100) : 0,
      source: app.source.name,
      at: DateTime.now().millisecondsSinceEpoch,
    );
    rollStore.addFrame(r, f);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text('Đã ghi kiểu ${f.no}: ${_comma(f.aperture)} · ${f.shutter}${r.left == 0 ? ' · hết cuộn' : ''}'),
      duration: const Duration(seconds: 3),
      action: SnackBarAction(label: 'Hoàn tác', onPressed: () => rollStore.deleteFrame(r, f)),
    ));
    if (rollStore.saveLocation) {
      final loc = await currentLocation();
      if (loc != null && r.frames.contains(f)) {
        f.lat = loc.lat;
        f.lng = loc.lng;
        rollStore.changed();
      }
    }
  }

  Widget _values() {
    final apPri = app.priority == Priority.aperture;
    final lockLabel = apPri ? 'f/${_comma(snapTo(apertureScale(app.step), app.aperture).value.label)}' : snapTo(shutterScale(app.step), app.shutter).value.label;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Row(children: [
        Expanded(child: _ValueColumn(label: 'ISO', value: '${app.iso}', onTap: _pickIso, onStep: (d) => _nudge('iso', d))),
        Expanded(child: _ValueColumn(label: apPri ? 'Khẩu (khoá)' : 'Tốc độ (khoá)', value: lockLabel, onTap: _pickLocked, onStep: (d) => _nudge('lock', d))),
        Expanded(child: _ValueColumn(label: 'Bù sáng', value: _comma(formatStops(app.comp)), onTap: _pickComp, onStep: (d) => _nudge('comp', d))),
      ]),
    );
  }
}

String _comma(String s) => s.replaceAll('.', ',');

class _ValueColumn extends StatefulWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  final void Function(int dir) onStep;
  const _ValueColumn({required this.label, required this.value, required this.onTap, required this.onStep});
  @override
  State<_ValueColumn> createState() => _ValueColumnState();
}

class _ValueColumnState extends State<_ValueColumn> {
  double _acc = 0;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.label} ${widget.value}. Chạm để chọn.',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onVerticalDragStart: (_) => _acc = 0,
        onVerticalDragUpdate: (d) {
          _acc += d.delta.dy;
          while (_acc <= -22) {
            _acc += 22;
            widget.onStep(1);
          }
          while (_acc >= 22) {
            _acc -= 22;
            widget.onStep(-1);
          }
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Label(widget.label),
            const SizedBox(height: 2),
            Text(widget.value, style: arch(30, weight: 600, width: 75)),
          ]),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final bool bold;
  final bool dot;
  final VoidCallback? onTap;
  const _Pill({required this.text, this.bold = false, this.dot = false, this.onTap});
  @override
  Widget build(BuildContext context) {
    final body = Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(20), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 1)]),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 6), decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
        Text(text, style: arch(14, weight: bold ? 600 : 400)),
        if (onTap != null && bold) const Padding(padding: EdgeInsets.only(left: 2), child: Icon(Icons.expand_more, size: 18, color: kText)),
      ]),
    );
    if (onTap == null) return body;
    return GestureDetector(onTap: onTap, child: body);
  }
}

class _ModeIcon extends StatelessWidget {
  final int mode;
  const _ModeIcon(this.mode);
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đổi kiểu đo, đang là ${_modeNames[mode]}',
      child: SizedBox(width: 22, height: 22, child: CustomPaint(painter: _ModeIconPainter(mode))),
    );
  }
}

class _ModeIconPainter extends CustomPainter {
  final int mode;
  _ModeIconPainter(this.mode);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = kText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final c = Offset(s.width / 2, s.height / 2);
    if (mode == 2) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(1, 3, s.width - 2, s.height - 6), const Radius.circular(3)), p);
    } else if (mode == 1) {
      canvas.drawRect(Rect.fromCenter(center: c, width: 12, height: 12), p);
      canvas.drawCircle(c, 10, p..strokeWidth = 1.2);
    } else {
      canvas.drawCircle(c, 9, p);
      canvas.drawCircle(c, 2.5, Paint()..color = kRed);
    }
  }

  @override
  bool shouldRepaint(_ModeIconPainter o) => o.mode != mode;
}

class _PhoneFront extends StatelessWidget {
  const _PhoneFront();
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 78,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: kText, width: 2)),
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 6, height: 6, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
            const SizedBox(width: 4),
            Container(width: 12, height: 3, decoration: BoxDecoration(color: kText, borderRadius: BorderRadius.circular(2))),
          ]),
        ),
      ),
    );
  }
}

/// Khung ngắm tràn mép (cắt cho đầy khung). Chạm để chọn điểm đo.
class Viewfinder extends StatelessWidget {
  final int texture;
  final bool handlesRotation;
  final int orientation; // độ cần xoay ảnh theo chiều kim đồng hồ
  final int mode;
  final double spotX;
  final double spotY;
  final bool held;
  final void Function(double sx, double sy) onTap;
  const Viewfinder({
    super.key,
    required this.texture,
    required this.handlesRotation,
    required this.orientation,
    required this.mode,
    required this.spotX,
    required this.spotY,
    required this.held,
    required this.onTap,
  });

  int get _q => ((orientation ~/ 90) % 4 + 4) % 4;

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
    final aspect = _q.isOdd ? 3 / 4 : 4 / 3; // rộng / cao của ảnh sau khi xoay
    return ClipRect(
      child: LayoutBuilder(builder: (c, b) {
        final w = b.maxWidth;
        final h = b.maxHeight;
        // Ảnh phủ kín khung (cắt phần thừa), giữ đúng tỉ lệ.
        final dw = w / h > aspect ? w : h * aspect;
        final dh = w / h > aspect ? w / aspect : h;
        final ox = (w - dw) / 2;
        final oy = (h - dh) / 2;
        final size = mode == 0 ? 0.1 : (mode == 1 ? 0.3 : 1.0);
        final (cu, cv) = mode == 0 ? _toScreen(spotX, spotY) : (0.5, 0.5);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final u = ((d.localPosition.dx - ox) / dw).clamp(0.0, 1.0).toDouble();
            final v = ((d.localPosition.dy - oy) / dh).clamp(0.0, 1.0).toDouble();
            final (sx, sy) = _toSensor(u, v);
            onTap(sx, sy);
          },
          child: Stack(children: [
            Positioned.fill(child: Container(color: const Color(0xFF1A1A1A))),
            if (texture < 0) Center(child: Text('Đang mở camera sau…', style: arch(14, color: const Color(0xFFBBBBBB)))),
            if (texture >= 0)
              Positioned(
                left: ox,
                top: oy,
                width: dw,
                height: dh,
                child: RotatedBox(
                  quarterTurns: handlesRotation ? 0 : _q,
                  child: Texture(textureId: texture, filterQuality: FilterQuality.low),
                ),
              ),
            Positioned.fill(
              child: TweenAnimationBuilder<Offset>(
                tween: Tween(end: Offset(ox + cu * dw, oy + cv * dh)),
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                builder: (c, p, _) => CustomPaint(painter: _FinderPainter(p.dx, p.dy, size * dw, size * dh, mode, held)),
              ),
            ),
          ]),
        );
      }),
    );
  }
}

class _FinderPainter extends CustomPainter {
  final double cx;
  final double cy;
  final double rw;
  final double rh;
  final int mode;
  final bool held;
  _FinderPainter(this.cx, this.cy, this.rw, this.rh, this.mode, this.held);

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == 2) return;
    final shadow = Paint()
      ..color = const Color(0x40000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    final ring = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final c = Offset(cx, cy);
    if (mode == 0) {
      final r = (rw < rh ? rw : rh) * 0.9;
      canvas.drawCircle(c, r, shadow);
      canvas.drawCircle(c, r, ring);
      canvas.drawCircle(c, 3.5, Paint()..color = kRed);
    } else {
      final rect = Rect.fromCenter(center: c, width: rw, height: rh);
      canvas.drawRect(rect, shadow);
      canvas.drawRect(rect, ring);
    }
    if (held) canvas.drawCircle(c, 3.5, Paint()..color = kRed);
  }

  @override
  bool shouldRepaint(_FinderPainter o) => o.cx != cx || o.cy != cy || o.rw != rw || o.rh != rh || o.mode != mode || o.held != held;
}

/// Màu chấm tròn gần đúng với nhiệt độ màu (để nhìn nhanh vàng hay trắng).
Color _kelvinColor(double k) {
  if (k <= 0) return kCard;
  if (k < 2600) return const Color(0xFFFF9A3C);
  if (k < 3600) return const Color(0xFFFFB866);
  if (k < 4500) return const Color(0xFFFFD9A8);
  if (k < 6200) return const Color(0xFFFFF6EA);
  if (k < 7500) return const Color(0xFFDDE8FF);
  return const Color(0xFFBFD3FF);
}

/// Bảng "Màu ánh sáng": nhiệt độ màu, chọn loại phim, gợi ý và chọn kính lọc màu.
class ColorSheet extends StatefulWidget {
  final double Function() kelvinOf;
  const ColorSheet({super.key, required this.kelvinOf});
  @override
  State<ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<ColorSheet> {
  Timer? _t;
  double _k = 0;

  @override
  void initState() {
    super.initState();
    _k = widget.kelvinOf();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final k = widget.kelvinOf();
      if ((k - _k).abs() >= 100 && mounted) setState(() => _k = k);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final adv = _k > 0 ? adviseFilter(_k, app.film) : null;
        final cur = filterByName(app.colorFilter);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Label('Màu ánh sáng'),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Container(width: 26, height: 26, decoration: BoxDecoration(color: _kelvinColor(_k), shape: BoxShape.circle, border: Border.all(color: kLine))),
                const SizedBox(width: 12),
                Text(kelvinLabel(_k), style: arch(44, weight: 700, width: 70)),
              ]),
              const SizedBox(height: 4),
              Text(_k > 0 ? lightName(_k) : 'Chĩa camera vào cảnh để đo.', style: arch(16, weight: 600)),
              const SizedBox(height: 18),
              const Label('Phim đang lắp'),
              const SizedBox(height: 8),
              ChoiceRow<FilmBalance>(
                values: FilmBalance.values,
                selected: app.film,
                label: (f) => f == FilmBalance.tungsten ? 'Cân bằng đèn (T)' : 'Ánh sáng ngày (D)',
                onChanged: (f) => app.update((s) => s.film = f),
              ),
              const SizedBox(height: 16),
              if (adv != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(14)),
                  child: Text(adv.text, style: arch(15, height: 1.45, weight: 500)),
                ),
              const SizedBox(height: 18),
              const Label('Kính lọc màu đang gắn'),
              const SizedBox(height: 4),
              Text('Chọn kính bạn đã gắn, app sẽ tự mở thêm sáng cho kính đó.', style: arch(13, color: kMuted, height: 1.4)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _chip('Không gắn', app.colorFilter.isEmpty, () => app.update((s) => s.colorFilter = '')),
                for (final f in kColorFilters)
                  _chip('${f.name}${adv?.filter?.name == f.name ? ' · gợi ý' : ''}', app.colorFilter == f.name, () => app.update((s) => s.colorFilter = f.name)),
              ]),
              if (cur != null) ...[
                const SizedBox(height: 12),
                Text('Đã cộng thêm ${_stopTxt(cur.stops)} stop cho kính ${cur.name} vào kết quả đo.', style: arch(13, color: kMuted)),
              ],
              const SizedBox(height: 16),
              Text('Điện thoại chỉ ước lượng màu ánh sáng, có thể lệch vài trăm K. Đủ để biết ánh sáng vàng hay trắng và chọn kính, không thay được máy đo màu chuyên dụng.',
                  style: arch(12.5, color: kMuted, height: 1.45)),
            ]),
          ),
        );
      },
    );
  }

  Widget _chip(String text, bool on, VoidCallback tap) => InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          HapticFeedback.selectionClick();
          tap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: on ? kText : kBg, borderRadius: BorderRadius.circular(999), border: Border.all(color: on ? kText : kLine)),
          child: Text(text, style: arch(14, weight: 600, color: on ? kBg : kText)),
        ),
      );
}

String _stopTxt(double s) {
  final n = (s * 3).round();
  if (n % 3 == 0) return '${n ~/ 3}';
  return n < 3 ? '$n/3' : '${n ~/ 3} ${n % 3}/3';
}
