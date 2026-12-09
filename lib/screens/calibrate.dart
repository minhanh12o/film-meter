import 'package:flutter/material.dart';

import '../exposure.dart';
import '../state.dart';
import '../theme.dart';
import '../update.dart';
import '../widgets.dart';

class CalibrateScreen extends StatefulWidget {
  const CalibrateScreen({super.key});
  @override
  State<CalibrateScreen> createState() => _CalibrateScreenState();
}

class _CalibrateScreenState extends State<CalibrateScreen> {
  final _f = TextEditingController(text: '8');
  final _t = TextEditingController(text: '1/125');
  final _iso = TextEditingController(text: '100');
  final _ev = TextEditingController();
  String _src = 'camera';

  @override
  void dispose() {
    _f.dispose();
    _t.dispose();
    _iso.dispose();
    _ev.dispose();
    super.dispose();
  }

  double? _reference() {
    final direct = double.tryParse(_ev.text.replaceAll(',', '.'));
    if (_ev.text.trim().isNotEmpty) return direct;
    final n = double.tryParse(_f.text.replaceAll(',', '.').replaceAll('f/', ''));
    final t = parseShutter(_t.text);
    final iso = double.tryParse(_iso.text);
    if (n == null || t == null || iso == null || n <= 0 || iso <= 0) return null;
    return Exposure.ev100FromSettings(n, t, iso);
  }

  void _add() {
    final ref = _reference();
    final raw = app.heldRaw;
    final src = app.heldSource;
    if (ref == null) {
      _snack('Số của máy đo chuẩn chưa hợp lệ');
      return;
    }
    if (raw == null || src == null || src == Source.manual) {
      _snack('Hãy đo & giữ bằng Camera hoặc Cảm biến ở tab Đo sáng trước');
      return;
    }
    final s = src == Source.camera ? 'camera' : 'sensor';
    app.update((st) => st.tests.add(TestPoint(s, raw, ref, DateTime.now().millisecondsSinceEpoch)));
    setState(() => _src = s);
    final err = raw + app.offsetFor(src) - ref;
    _snack('Đã thêm: lệch ${formatStops(err)} stop');
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final st = app.statsFor(_src);
        final pass = st.n >= 10 && st.within3 >= 0.9;
        final off = _src == 'camera' ? app.offsetCamera : app.offsetSensor;
        return SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text('Hiệu chỉnh', style: arch(34, weight: 700, width: 75)),
            const SizedBox(height: 6),
            const Text(
                'Mỗi điện thoại lệch một chút. Đo cùng một cảnh bằng app và bằng máy đo chuẩn (máy đo sáng rời, hoặc máy ảnh có đo sáng tốt), '
                'nhập số của máy chuẩn vào đây. App tính độ lệch và tỉ lệ đạt.',
                style: TextStyle(color: kMuted, fontSize: 13)),
            const SizedBox(height: 16),
            ChoiceRow<String>(
              values: const ['camera', 'sensor'],
              selected: _src,
              label: (s) => s == 'camera' ? 'Camera' : 'Cảm biến',
              onChanged: (s) => setState(() => _src = s),
            ),
            const SizedBox(height: 12),
            Box(
              highlight: pass,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Label('Độ chính xác (mục tiêu ≥ 90% trong ±1/3 stop)')),
                  Text('${st.n} lần thử', style: kMono),
                ]),
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(st.n == 0 ? '—' : '${(st.within3 * 100).round()}%', style: kBig.copyWith(fontSize: 52, color: pass ? kOk : kText)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        st.n == 0
                            ? 'Chưa có lần thử nào'
                            : 'trong ±1/3 stop · ${(st.within2 * 100).round()}% trong ±1/2 stop\nlệch trung bình ${formatStops(st.meanErr)} stop',
                        style: const TextStyle(color: kMuted, fontSize: 12),
                      ),
                    ),
                  ),
                ]),
                if (st.n > 0 && st.n < 10)
                  const Text('Cần ít nhất 10 lần thử ở nhiều mức sáng khác nhau để kết luận.', style: TextStyle(color: kMuted, fontSize: 12)),
                if (pass) const Text('Đạt mục tiêu', style: TextStyle(color: kOk, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(height: 12),
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('Độ lệch đang dùng', style: TextStyle(fontWeight: FontWeight.w600))),
                  IconButton(
                    onPressed: () => app.update((s) => _src == 'camera' ? s.offsetCamera -= 0.1 : s.offsetSensor -= 0.1),
                    icon: const Icon(Icons.remove, semanticLabel: 'Giảm độ lệch'),
                  ),
                  Text('${formatStops(off)} stop', style: kMono.copyWith(color: kAmber, fontSize: 14)),
                  IconButton(
                    onPressed: () => app.update((s) => _src == 'camera' ? s.offsetCamera += 0.1 : s.offsetSensor += 0.1),
                    icon: const Icon(Icons.add, semanticLabel: 'Tăng độ lệch'),
                  ),
                ]),
                if (st.n >= 3)
                  TextButton(
                    onPressed: () => app.update((s) {
                      final v = (st.suggestedOffset * 10).round() / 10;
                      if (_src == 'camera') {
                        s.offsetCamera = v;
                      } else {
                        s.offsetSensor = v;
                      }
                    }),
                    child: Text('Dùng độ lệch gợi ý: ${formatStops(st.suggestedOffset)} stop'),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
            const Label('Thêm một lần thử'),
            const SizedBox(height: 6),
            Text(
              app.heldRaw == null || app.heldSource == Source.manual
                  ? 'Bước 1: ở tab Đo sáng, chọn Camera hoặc Cảm biến rồi bấm ĐO & GIỮ.'
                  : 'Bước 1 xong: đang giữ EV100 ${(app.heldEv ?? 0).toStringAsFixed(1)} (${app.heldSource == Source.camera ? 'camera' : 'cảm biến'}).',
              style: const TextStyle(color: kMuted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            const Text('Bước 2: nhập số máy đo chuẩn cho cùng cảnh đó.', style: TextStyle(color: kMuted, fontSize: 13)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _f, decoration: const InputDecoration(labelText: 'Khẩu f/'), keyboardType: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _t, decoration: const InputDecoration(labelText: 'Tốc độ'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _iso, decoration: const InputDecoration(labelText: 'ISO'), keyboardType: TextInputType.number)),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: _ev,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'hoặc nhập thẳng EV100 (bỏ trống nếu dùng 3 ô trên)'),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _add,
                style: FilledButton.styleFrom(backgroundColor: kAmber, foregroundColor: kBg, shape: const StadiumBorder()),
                child: const Text('Thêm lần thử', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              ),
            ),
            if (app.testsFor(_src).isNotEmpty) ...[
              const SizedBox(height: 16),
              const Label('Các lần thử'),
              const SizedBox(height: 6),
              for (final t in app.testsFor(_src).reversed.take(20))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text('App ${(t.raw + off).toStringAsFixed(1)} · chuẩn ${t.reference.toStringAsFixed(1)}', style: const TextStyle(fontSize: 13))),
                    Text('${formatStops(t.raw + off - t.reference)} stop',
                        style: kMono.copyWith(color: (t.raw + off - t.reference).abs() <= 1 / 3 ? kOk : kWarn, fontSize: 13)),
                  ]),
                ),
              TextButton(
                onPressed: () => app.update((s) => s.tests.removeWhere((x) => x.source == _src)),
                child: const Text('Xoá các lần thử này', style: TextStyle(color: kWarn)),
              ),
            ],
            const SizedBox(height: 20),
            const Label('Cài đặt'),
            const SizedBox(height: 8),
            const Text('Bước chỉnh', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 6),
            ChoiceRow<StepSize>(values: StepSize.values, selected: app.step, label: (s) => s.label, onChanged: (s) => app.update((st) => st.step = s)),
            const SizedBox(height: 12),
            Row(children: [
              const Expanded(child: Text('Hệ số tương hỗ p của phim', style: TextStyle(fontSize: 13))),
              IconButton(onPressed: () => app.update((s) => s.reciprocityP = ((s.reciprocityP - 0.01) * 100).round().clamp(100, 160) / 100), icon: const Icon(Icons.remove)),
              Text(app.reciprocityP.toStringAsFixed(2), style: kMono.copyWith(color: kAmber, fontSize: 14)),
              IconButton(onPressed: () => app.update((s) => s.reciprocityP = ((s.reciprocityP + 0.01) * 100).round().clamp(100, 160) / 100), icon: const Icon(Icons.add)),
            ]),
            const SizedBox(height: 20),
            const UpdateTile(),
            const SizedBox(height: 12),
            const AboutTile(),
            const SizedBox(height: 24),
          ]),
        );
      },
    );
  }
}
