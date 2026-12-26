import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lunar/age.dart';

/// La bàn tám hướng, bắc ở trên: hướng hợp và hướng nên tránh khác màu.
class CompassPainter extends CustomPainter {
  const CompassPainter({
    required this.cung,
    required this.name,
    required this.labels,
    required this.good,
    required this.bad,
    required this.text,
  });

  final Cung cung;

  /// Tên cung, ghi ở giữa.
  final String name;
  final Map<Direction, String> labels;
  final Color good;
  final Color bad;
  final TextStyle text;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final inner = outer * 0.42;
    final goods = goodDirectionsOf(cung);

    void write(String label, Offset at, double fontSize, Color? color) {
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: text.copyWith(fontSize: fontSize, height: 1, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, at - painter.size.center(Offset.zero));
      painter.dispose();
    }

    const gap = 0.03;
    for (final direction in Direction.values) {
      final isGood = goods.contains(direction);
      final color = isGood ? good : bad;
      final middle = direction.index * pi / 4 - pi / 2;
      final start = middle - pi / 8 + gap;
      const sweep = pi / 4 - gap * 2;
      canvas.drawPath(
        Path()
          ..arcTo(
            Rect.fromCircle(center: center, radius: outer),
            start,
            sweep,
            true,
          )
          ..arcTo(
            Rect.fromCircle(center: center, radius: inner),
            start + sweep,
            -sweep,
            false,
          )
          ..close(),
        Paint()
          ..isAntiAlias = true
          ..color = color.withValues(alpha: isGood ? 0.24 : 0.1),
      );
      final at = center + Offset(cos(middle), sin(middle)) * outer * 0.71;
      write(labels[direction]!, at, 13, color);
    }
    write(name, center, 14, null);
  }

  @override
  bool shouldRepaint(CompassPainter old) =>
      old.cung != cung || old.good != good || old.text != text;
}
