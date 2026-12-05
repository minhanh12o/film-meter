import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Dải lỗ răng cưa của phim.
class Sprockets extends StatelessWidget {
  const Sprockets({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 21,
      decoration: const BoxDecoration(color: kCard, border: Border.symmetric(horizontal: BorderSide(color: kLine))),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(builder: (c, b) {
        final n = (b.maxWidth / 26).floor().clamp(4, 40);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(n, (_) => Container(width: 14, height: 9, decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(2)))),
        );
      }),
    );
  }
}

class Label extends StatelessWidget {
  final String text;
  final Color color;
  const Label(this.text, {super.key, this.color = kMuted});
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: kMono.copyWith(color: color));
}

class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool highlight;
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.highlight = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: highlight ? kRaised : kCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: highlight ? kAmber : kLine),
        ),
        child: child,
      );
}

/// Ô chỉnh giá trị với nút − / +.
class StepperBox extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final bool highlight;
  final VoidCallback? onTap;
  const StepperBox({super.key, required this.label, required this.value, this.onMinus, this.onPlus, this.highlight = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Box(
        highlight: highlight,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Column(children: [
          Label(label, color: highlight ? kAmber : kMuted),
          const SizedBox(height: 4),
          FittedBox(child: Text(value, style: kBig.copyWith(fontSize: 28))),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _btn(Icons.remove, onMinus, 'Giảm $label'),
            const SizedBox(width: 6),
            _btn(Icons.add, onPlus, 'Tăng $label'),
          ]),
        ]),
      ),
    );
  }

  Widget _btn(IconData i, VoidCallback? f, String tip) => SizedBox(
        width: 44,
        height: 38,
        child: OutlinedButton(
          onPressed: f,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: kText,
            side: const BorderSide(color: kLineStrong),
            backgroundColor: kBg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Icon(i, size: 18, semanticLabel: tip),
        ),
      );
}

/// Hàng nút chọn một trong nhiều.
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
            backgroundColor: on ? kText : kCard,
            foregroundColor: on ? kBg : kText,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: kLineStrong)),
          ),
          child: Text(label(v), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13), maxLines: 1),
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

/// Đồng hồ kim EV 0–20.
class Gauge extends StatelessWidget {
  final double? ev;
  const Gauge({super.key, this.ev});
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: (ev ?? 0).clamp(-2, 22).toDouble()),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutBack,
      builder: (c, v, _) => CustomPaint(painter: _GaugePainter(v, ev != null), size: const Size(double.infinity, 150)),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double ev;
  final bool active;
  _GaugePainter(this.ev, this.active);

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width / 2 - 20, size.height - 16);
    final c = Offset(size.width / 2, size.height - 8);
    final rect = Rect.fromCircle(center: c, radius: r);
    final track = Paint()
      ..color = kLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, track);
    final frac = (ev.clamp(0, 20)) / 20;
    if (active) {
      canvas.drawArc(rect, math.pi, math.pi * frac, false, track..color = kAmber);
    }
    final tick = Paint()
      ..color = kMuted
      ..strokeWidth = 2;
    for (var i = 0; i <= 20; i += 2) {
      final a = math.pi + math.pi * i / 20;
      final o = c + Offset(math.cos(a), math.sin(a)) * (r - 16);
      final o2 = c + Offset(math.cos(a), math.sin(a)) * (r - (i % 10 == 0 ? 30 : 24));
      canvas.drawLine(o, o2, tick);
    }
    for (final i in [0, 10, 20]) {
      final a = math.pi + math.pi * i / 20;
      final p = c + Offset(math.cos(a), math.sin(a)) * (r - 44);
      final tp = TextPainter(text: TextSpan(text: '$i', style: kMono), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    final a = math.pi + math.pi * frac;
    canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * (r - 8),
        Paint()
          ..color = active ? kRed : kLineStrong
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(c, 9, Paint()..color = kText);
    canvas.drawCircle(c, 3, Paint()..color = kBg);
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.ev != ev || o.active != active;
}
