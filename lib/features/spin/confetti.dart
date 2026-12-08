import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucky_round/ui/palette.dart';

/// Lightweight confetti burst (no package). Plays once over its child area.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..forward();
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    final rnd = Random();
    _pieces = List.generate(70, (i) {
      final a = -pi / 2 + (rnd.nextDouble() - 0.5) * pi * 0.9;
      final v = 380 + rnd.nextDouble() * 420;
      return _Piece(
        vx: cos(a) * v,
        vy: sin(a) * v,
        color: Palette.items[i % Palette.items.length],
        spin: (rnd.nextDouble() - 0.5) * 12,
        w: 6 + rnd.nextDouble() * 6,
        h: 10 + rnd.nextDouble() * 8,
      );
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_pieces, _c.value)),
      ),
    );
  }
}

class _Piece {
  final double vx, vy, spin, w, h;
  final Color color;
  _Piece({required this.vx, required this.vy, required this.color, required this.spin, required this.w, required this.h});
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final secs = t * 1.8;
    final origin = Offset(size.width / 2, size.height * 0.55);
    final paint = Paint();
    for (final p in pieces) {
      final x = origin.dx + p.vx * secs;
      final y = origin.dy + p.vy * secs + 0.5 * 900 * secs * secs;
      paint.color = p.color.withValues(alpha: (1 - t).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * secs);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.w, height: p.h), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
