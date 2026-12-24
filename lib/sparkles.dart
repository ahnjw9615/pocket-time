import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// One silent burst, painted over the field without restarting on a turn.
class StarBurst extends CustomPainter {
  StarBurst(this.animation, this.diameter, {this.compact = false})
    : super(repaint: animation);
  final Animation<double> animation;
  final double diameter;
  final bool compact;
  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    if (t <= 0 || t >= 1) return;
    final center = compact
        ? size.center(Offset.zero)
        : Offset(size.width / 2, size.height - 57 - diameter * .47);
    final paint = Paint()..isAntiAlias = false;
    for (int i = 0; i < 12; i++) {
      // Two staggered rings; the smaller glints finish the motion.
      final small = i.isOdd;
      final lag = (small ? 0.29 : 0.0) + (i * 5 % 12) * .016;
      final phase = (t - lag) / (small ? 0.50 : 0.67);
      if (phase <= 0 || phase >= 1) continue;
      final lift = 1 - math.pow(1 - phase, 3);
      final angle = math.pi * 2 * i / 12 - .35 + phase * .23;
      final radius = compact
          ? diameter * .235 + lift * (small ? 14 : 20)
          : diameter * .36 + lift * (small ? 40 : 52);
      final x = (center.dx + math.cos(angle) * radius * 1.15).roundToDouble();
      final rawY = (center.dy + math.sin(angle) * radius * .68 - 7 * phase)
          .roundToDouble();
      // Keep the outer glints clear of both HP panels.
      final y = compact
          ? rawY
          : x < center.dx
          ? math.max(67.0, rawY)
          : math.min(size.height - 67.0, rawY);
      final intensity = math.sin(phase * math.pi);
      final arm = (intensity * (compact ? (small ? 4 : 7) : (small ? 6 : 11)))
          .round();
      if (arm < 1) continue;
      final tint = small ? const Color(0xff83f9ff) : const Color(0xffffcb48);
      paint.color = tint.withValues(alpha: intensity * .35);
      canvas.drawCircle(Offset(x, y), arm * .91, paint);
      void box(int w, int h, Color color) {
        paint.color = color;
        canvas.drawRect(Rect.fromLTRB(x - w, y - h, x + w, y + h), paint);
      }

      box(2, arm + 1, tint);
      box(arm, 2, tint);
      if (arm >= 5) box(4, 4, tint);
      const white = Color(0xfffffbe5);
      box(1, arm, white);
      box(arm, 1, white);
      if (arm >= 4) box(2, 2, white);
    }
  }

  @override
  bool shouldRepaint(StarBurst old) =>
      old.compact != compact ||
      old.animation != animation ||
      old.diameter != diameter;
}
