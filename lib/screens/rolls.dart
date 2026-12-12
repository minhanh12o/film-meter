import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../exposure.dart';
import '../native.dart';
import '../rolls.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

String _p2(int n) => n.toString().padLeft(2, '0');
String _when(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_p2(t.hour)}:${_p2(t.minute)} ${_p2(t.day)}/${_p2(t.month)}/${t.year}';
}

String _day(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_p2(t.day)}/${_p2(t.month)}/${t.year}';
}

String _c(String s) => s.replaceAll('.', ',');

/// Tab "Cuộn phim": sổ ghi khung hình, lưu trên máy.
class RollsScreen extends StatelessWidget {
  const RollsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: rollStore,
      builder: (context, _) {
        final act = rollStore.active;
        final dang = rollStore.rolls.where((r) => !r.finished && r.id != act?.id).toList();
        final xong = rollStore.rolls.where((r) => r.finished).toList();
        return ListView(
          padding: EdgeInsets.fromLTRB(20, top + 20, 20, 24),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text('Cuộn phim', style: arch(34, weight: 800, width: 75))),
              FilledButton(
                onPressed: () => showNewRollSheet(context),
                style: FilledButton.styleFrom(backgroundColor: kText, foregroundColor: kBg, shape: const StadiumBorder()),
                child: Text('Cuộn mới', style: arch(15, weight: 700, color: kBg)),
              ),
            ]),
            const SizedBox(height: 6),
            Text('Mỗi lần bấm máy, chạm “Ghi khung” ở màn đo sáng để lưu khẩu, tốc độ, giờ chụp. Sổ chỉ lưu trên máy bạn.',
                style: arch(14, color: kMuted, height: 1.45)),
            const SizedBox(height: 20),
            if (act != null) ...[
              const Label('Đang chụp'),
              const SizedBox(height: 8),
              _RollCard(roll: act, big: true),
              const SizedBox(height: 20),
            ],
            if (act == null && rollStore.rolls.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(16)),
                child: Text('Chưa có cuộn nào. Bấm “Cuộn mới” khi lắp phim vào máy.', style: arch(15, height: 1.45)),
              ),
            if (dang.isNotEmpty) ...[
              const Label('Chưa chụp xong'),
              const SizedBox(height: 8),
              for (final r in dang) Padding(padding: const EdgeInsets.only(bottom: 8), child: _RollCard(roll: r)),
              const SizedBox(height: 12),
            ],
            if (xong.isNotEmpty) ...[
              const Label('Đã chụp xong'),
              const SizedBox(height: 8),
              for (final r in xong) Padding(padding: const EdgeInsets.only(bottom: 8), child: _RollCard(roll: r)),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: rollStore.saveLocation,
              activeColor: kRed,
              onChanged: (v) async {
                rollStore.saveLocation = v;
                rollStore.changed();
                if (v) {
                  final l = await currentLocation();
                  if (l == null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Chưa lấy được vị trí. Kiểm tra quyền vị trí của Film Meter trong Cài đặt.')));
                  }
                }
              },
              title: Text('Lưu nơi chụp khi ghi khung', style: arch(15, weight: 600)),
              subtitle: Text('Dùng vị trí của điện thoại, chỉ lưu trong sổ trên máy bạn.', style: arch(13, color: kMuted)),
            ),
          ],
        );
      },
    );
  }
}

class _RollCard extends StatelessWidget {
  final Roll roll;
  final bool big;
  const _RollCard({required this.roll, this.big = false});

  @override
  Widget build(BuildContext context) {
    final r = roll;
    final p = r.exposures == 0 ? 0.0 : (r.used / r.exposures).clamp(0.0, 1.0);
    return Material(
      color: big ? kText : kCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RollDetail(roll: r))),
        child: Padding(
          padding: EdgeInsets.all(big ? 18 : 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: arch(big ? 22 : 17, weight: 700, color: big ? kBg : kText))),
              Text('ISO ${r.iso}', style: arch(14, weight: 600, color: big ? kBg : kText)),
            ]),
            const SizedBox(height: 4),
            Text(
              [
                '${r.used}/${r.exposures} kiểu',
                if (!r.finished) 'còn ${r.left}',
                if (r.camera.isNotEmpty) r.camera,
                'mở ${_day(r.createdAt)}',
              ].join(' · '),
              style: arch(13, color: big ? const Color(0xFFBDBDBD) : kMuted),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: p, minHeight: 6, backgroundColor: big ? const Color(0xFF333333) : kLine, color: big ? kBg : kText),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Mở cuộn mới (dùng ở tab Cuộn phim và ở màn đo sáng).
Future<void> showNewRollSheet(BuildContext context, {Roll? edit}) async {
  final nameCtl = TextEditingController(text: edit?.name ?? 'Cuộn ${rollStore.rolls.length + 1}');
  final camCtl = TextEditingController(text: edit?.camera ?? '');
  var iso = edit?.iso ?? app.iso;
  var exp = edit?.exposures ?? 36;
  const isos = [50, 100, 200, 250, 400, 500, 800, 1600];
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(edit == null ? 'Cuộn mới' : 'Sửa cuộn', style: arch(26, weight: 800, width: 75)),
              const SizedBox(height: 14),
              TextField(controller: nameCtl, decoration: const InputDecoration(labelText: 'Tên cuộn (tự đặt)'), textCapitalization: TextCapitalization.sentences),
              const SizedBox(height: 16),
              const Label('ISO'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final v in {...isos, iso}.toList()..sort())
                  ChoiceChip(
                    label: Text('$v'),
                    selected: v == iso,
                    onSelected: (_) => set(() => iso = v),
                    selectedColor: kText,
                    labelStyle: arch(14, weight: 600, color: v == iso ? kBg : kText),
                    showCheckmark: false,
                  ),
                ActionChip(
                  label: const Text('Khác…'),
                  onPressed: () async {
                    final i = await pickFromList(c, title: 'ISO', items: [for (final v in isoScale) '$v'], selected: isoScale.indexOf(iso).clamp(0, isoScale.length - 1));
                    if (i != null) set(() => iso = isoScale[i]);
                  },
                ),
              ]),
              const SizedBox(height: 16),
              const Label('Số kiểu'),
              const SizedBox(height: 8),
              ChoiceRow<int>(values: const [24, 27, 36], selected: exp, label: (v) => '$v kiểu', onChanged: (v) => set(() => exp = v)),
              const SizedBox(height: 16),
              TextField(controller: camCtl, decoration: const InputDecoration(labelText: 'Máy ảnh (không bắt buộc)')),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: () {
                    final name = nameCtl.text.trim().isEmpty ? 'Cuộn ${rollStore.rolls.length + 1}' : nameCtl.text.trim();
                    if (edit == null) {
                      rollStore.create(name: name, iso: iso, exposures: exp, camera: camCtl.text.trim());
                      app.update((s) => s.setIsoNearest(iso));
                    } else {
                      edit.name = name;
                      edit.iso = iso;
                      edit.exposures = exp;
                      edit.camera = camCtl.text.trim();
                      rollStore.changed();
                    }
                    Navigator.pop(c);
                  },
                  style: FilledButton.styleFrom(backgroundColor: kText, foregroundColor: kBg, shape: const StadiumBorder()),
                  child: Text(edit == null ? 'Mở cuộn và bắt đầu ghi' : 'Lưu', style: arch(16, weight: 700, color: kBg)),
                ),
              ),
              if (edit == null) ...[
                const SizedBox(height: 10),
                Text('App sẽ đặt ISO đo sáng theo cuộn này.', style: arch(13, color: kMuted)),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
}

/// Chi tiết một cuộn: danh sách khung, chấm điểm, ghi chú, chia sẻ.
class RollDetail extends StatelessWidget {
  final Roll roll;
  const RollDetail({super.key, required this.roll});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kBg,
        surfaceTintColor: kBg,
        foregroundColor: kText,
        title: Text(roll.name, style: arch(18, weight: 700)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => _menu(context, v),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'share', child: Text('Gửi bản tóm tắt')),
              const PopupMenuItem(value: 'csv', child: Text('Xuất bảng (CSV)')),
              const PopupMenuItem(value: 'edit', child: Text('Sửa cuộn')),
              PopupMenuItem(value: 'done', child: Text(roll.finished ? 'Chụp tiếp cuộn này' : 'Đánh dấu đã chụp xong')),
              const PopupMenuItem(value: 'del', child: Text('Xoá cuộn')),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: rollStore,
        builder: (context, _) {
          final r = roll;
          final isActive = rollStore.active?.id == r.id;
          final frames = [...r.frames]..sort((a, b) => b.no.compareTo(a.no));
          final count = [0, 0, 0, 0];
          for (final f in r.frames) {
            count[f.rating]++;
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text('ISO ${r.iso} · ${r.used}/${r.exposures} kiểu${r.camera.isEmpty ? '' : ' · ${r.camera}'}', style: arch(15, color: kMuted)),
              const SizedBox(height: 12),
              if (!r.finished && !isActive)
                OutlinedButton(
                  onPressed: () {
                    rollStore.setActive(r);
                    app.update((s) => s.setIsoNearest(r.iso));
                  },
                  style: OutlinedButton.styleFrom(foregroundColor: kText, side: const BorderSide(color: kText), shape: const StadiumBorder()),
                  child: const Text('Chụp cuộn này'),
                ),
              if (isActive) Text('Đang chụp cuộn này. Ghi khung ở màn Đo sáng.', style: arch(14, weight: 600, color: kRed)),
              if (r.frames.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Sau khi tráng: ${count[2]} đẹp · ${count[1]} thiếu sáng · ${count[3]} dư sáng · ${count[0]} chưa chấm', style: arch(13, color: kMuted)),
              ],
              const SizedBox(height: 10),
              if (frames.isEmpty)
                Padding(padding: const EdgeInsets.only(top: 20), child: Text('Chưa ghi khung nào.', style: arch(15, color: kMuted))),
              for (final f in frames) _FrameRow(roll: r, frame: f),
            ],
          );
        },
      ),
    );
  }

  Future<void> _menu(BuildContext context, String v) async {
    switch (v) {
      case 'share':
        await shareText(roll.name, rollStore.summary(roll));
      case 'csv':
        await shareText('${roll.name}.csv', rollStore.csv(roll));
      case 'edit':
        await showNewRollSheet(context, edit: roll);
      case 'done':
        rollStore.finish(roll, !roll.finished);
      case 'del':
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Xoá cuộn này?'),
            content: Text('Sẽ xoá “${roll.name}” và ${roll.used} khung đã ghi. Không khôi phục được.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Thôi')),
              FilledButton(onPressed: () => Navigator.pop(c, true), style: FilledButton.styleFrom(backgroundColor: kRed), child: const Text('Xoá')),
            ],
          ),
        );
        if (ok == true && context.mounted) {
          rollStore.delete(roll);
          Navigator.pop(context);
        }
    }
  }
}

class _FrameRow extends StatelessWidget {
  final Roll roll;
  final Frame frame;
  const _FrameRow({required this.roll, required this.frame});

  @override
  Widget build(BuildContext context) {
    final f = frame;
    final tag = ratingName(f.rating);
    final extra = [
      if (f.comp != 0) 'bù ${formatStops(f.comp)}',
      if (f.nd != 0) 'ND ${f.nd.toStringAsFixed(0)}',
      if (f.filter.isNotEmpty) 'kính ${f.filter}',
      if (f.kelvin > 0) '${f.kelvin}K',
      if (f.lat != null) 'có vị trí',
    ];
    return InkWell(
      onTap: () => _edit(context),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 44, child: Text('${f.no}', style: arch(24, weight: 800, width: 70))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_c(f.aperture)}   ${f.shutter}', style: arch(18, weight: 700)),
              const SizedBox(height: 2),
              Text([_when(f.at), ...extra].join(' · '), style: arch(13, color: kMuted)),
              if (f.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(f.note, style: arch(14, height: 1.4))),
            ]),
          ),
          if (tag.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: f.rating == 2 ? kText : kCard, borderRadius: BorderRadius.circular(999)),
              child: Text(tag, style: arch(12, weight: 700, color: f.rating == 2 ? kBg : (f.rating == 1 ? kRed : kText))),
            ),
        ]),
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final ctl = TextEditingController(text: frame.note);
    var rating = frame.rating;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Kiểu ${frame.no}: ${_c(frame.aperture)} · ${frame.shutter}', style: arch(22, weight: 800, width: 80)),
                const SizedBox(height: 4),
                Text(_when(frame.at), style: arch(13, color: kMuted)),
                const SizedBox(height: 16),
                const Label('Sau khi tráng, tấm này'),
                const SizedBox(height: 8),
                ChoiceRow<int>(values: const [1, 2, 3], selected: rating, label: ratingName, onChanged: (v) => set(() => rating = rating == v ? 0 : v)),
                const SizedBox(height: 14),
                TextField(controller: ctl, maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'Ghi chú (chủ thể, ánh sáng…)')),
                const SizedBox(height: 12),
                Row(children: [
                  if (frame.lat != null)
                    TextButton(
                      onPressed: () => openUrl('geo:${frame.lat},${frame.lng}?q=${frame.lat},${frame.lng}'),
                      style: TextButton.styleFrom(foregroundColor: kText),
                      child: const Text('Xem nơi chụp'),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      rollStore.deleteFrame(roll, frame);
                      Navigator.pop(c);
                    },
                    style: TextButton.styleFrom(foregroundColor: kRed),
                    child: const Text('Xoá khung'),
                  ),
                ]),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () {
                      frame.note = ctl.text.trim();
                      frame.rating = rating;
                      rollStore.changed();
                      HapticFeedback.selectionClick();
                      Navigator.pop(c);
                    },
                    style: FilledButton.styleFrom(backgroundColor: kText, foregroundColor: kBg, shape: const StadiumBorder()),
                    child: const Text('Lưu'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
