import 'package:flutter/material.dart';

import 'theme.dart';

/// Nhãn nhỏ màu xám, viết thường như câu.
class Label extends StatelessWidget {
  final String text;
  final Color color;
  const Label(this.text, {super.key, this.color = kMuted});
  @override
  Widget build(BuildContext context) => Text(text, style: arch(13, color: color));
}

/// Khối nền xám nhạt, không viền. [highlight] thêm viền đen.
class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool highlight;
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.highlight = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: highlight ? kBg : kCard,
          borderRadius: BorderRadius.circular(14),
          border: highlight ? Border.all(color: kText, width: 1.5) : null,
        ),
        child: child,
      );
}

/// Hàng lựa chọn: ô được chọn nền đen chữ trắng.
class ChoiceRow<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final bool wrap;
  const ChoiceRow({super.key, required this.values, required this.selected, required this.label, required this.onChanged, this.wrap = false});

  @override
  Widget build(BuildContext context) {
    Widget chip(T v) {
      final on = v == selected;
      return SizedBox(
        height: 44,
        child: TextButton(
          onPressed: () => onChanged(v),
          style: TextButton.styleFrom(
            backgroundColor: on ? kText : kBg,
            foregroundColor: on ? kBg : kText,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: on ? kText : kLineStrong)),
          ),
          child: Text(label(v), style: arch(14, weight: on ? 600 : 400, color: on ? kBg : kText), maxLines: 1),
        ),
      );
    }

    if (wrap) return Wrap(spacing: 6, runSpacing: 6, children: values.map(chip).toList());
    return Row(
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: chip(values[i])),
        ]
      ],
    );
  }
}

/// Bảng chọn một giá trị trong danh sách (mở từ dưới lên).
Future<int?> pickFromList(BuildContext context, {required String title, required List<String> items, required int selected, Widget? footer}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      final ctl = ScrollController(initialScrollOffset: (selected * 52.0 - 150).clamp(0, double.infinity).toDouble());
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(title, style: arch(22, weight: 700, width: 75))),
            if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: footer),
            Flexible(
              child: ListView.builder(
                controller: ctl,
                itemCount: items.length,
                itemExtent: 52,
                itemBuilder: (c, i) {
                  final on = i == selected;
                  return InkWell(
                    onTap: () => Navigator.pop(c, i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(children: [
                        Expanded(child: Text(items[i], style: arch(22, weight: on ? 700 : 400, width: 75))),
                        if (on) Container(width: 8, height: 8, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      );
    },
  );
}
