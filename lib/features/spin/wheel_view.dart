import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/ui/palette.dart';

/// The wheel: segments sized by weight, clockwise from the top, rotated by
/// [angle] (radians, clockwise). The pointer is fixed at the top.
class WheelView extends StatelessWidget {
  final List<WheelItem> items;
  final double angle;
  final WheelSkin skin;
  final double size;

  const WheelView({super.key, required this.items, required this.angle, required this.skin, this.size = 300});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: items.map((i) => i.label).join(', '),
      child: SizedBox(
        width: size,
        height: size + 18,
        child: Stack(alignment: Alignment.topCenter, children: [
          Positioned(
            top: 14,
            child: RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: WheelPainter(items: items, angle: angle, skin: skin))),
          ),
          CustomPaint(size: const Size(34, 40), painter: _PointerPainter(skin.pointer)),
        ]),
      ),
    );
  }
}

class WheelPainter extends CustomPainter {
  final List<WheelItem> items;
  final double angle;
  final WheelSkin skin;

  WheelPainter({required this.items, required this.angle, required this.skin});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2;
    final rimW = outer * 0.06;
    final r = outer - rimW;

    // Rim with a gradient.
    canvas.drawCircle(
      c,
      outer,
      Paint()..shader = SweepGradient(colors: [...skin.rim, skin.rim.first]).createShader(Rect.fromCircle(center: c, radius: outer)),
    );

    if (items.isEmpty) {
      canvas.drawCircle(c, r, Paint()..color = Colors.grey.shade300);
      return;
    }

    final total = items.fold<int>(0, (s, i) => s + i.weight);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    var start = -pi / 2;
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    for (var i = 0; i < items.length; i++) {
      final sweep = 2 * pi * items[i].weight / total;
      final color = skin.segmentColor(i, items[i].colorValue);
      canvas.drawArc(rect, start, sweep, true, Paint()..color = color);
      canvas.drawArc(rect, start, sweep, true, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.55));
      // Tiny previews (home tiles, skin picker) are too small for readable labels.
      if (r >= 45) _label(canvas, items[i].label, start + sweep / 2, sweep, r, skin.textColor ?? Palette.onColor(color));
      start += sweep;
    }
    canvas.restore();

    // Rim studs.
    final stud = Paint()..color = Colors.white.withValues(alpha: 0.9);
    for (var k = 0; k < 16; k++) {
      final a = 2 * pi * k / 16;
      canvas.drawCircle(c + Offset(cos(a), sin(a)) * (outer - rimW / 2), rimW * 0.22, stud);
    }
    // Hub.
    canvas.drawCircle(c, r * 0.16, Paint()..color = skin.hub);
    canvas.drawCircle(c, r * 0.16, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03
      ..color = skin.rim.first);
    canvas.drawCircle(c, r * 0.05, Paint()..color = skin.rim.first);
  }

  void _label(Canvas canvas, String text, double mid, double sweep, double r, Color color) {
    final maxWidth = r * 0.66;
    // Font shrinks with many/small segments.
    final arcLen = sweep * r * 0.62;
    final maxFont = max(9.0, r * 0.11);
    final fontSize = (arcLen * 0.55).clamp(9.0, maxFont);
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    canvas.save();
    canvas.rotate(mid);
    canvas.translate(r * 0.92 - tp.width, -tp.height / 2);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  bool shouldRepaint(WheelPainter old) => old.angle != angle || old.items != items || old.skin != skin;
}

class _PointerPainter extends CustomPainter {
  final Color color;
  _PointerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 6)
      ..quadraticBezierTo(size.width / 2, -4, size.width, 6)
      ..close();
    canvas.drawShadow(path, Colors.black, 3, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawCircle(Offset(size.width / 2, 12), 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_PointerPainter old) => old.color != color;
}
