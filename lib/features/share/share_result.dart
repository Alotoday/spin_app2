import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// What to put on the share card.
class ShareContent {
  final String wheelName;
  final String headline; // e.g. "Result" / "Last one standing"
  final List<String> results;
  final List<List<String>>? teams;
  const ShareContent({required this.wheelName, required this.headline, required this.results, this.teams});
}

/// Renders a 1080×1350 PNG (SPEC-APP §3.4.2): wheel name, result, app logo,
/// "Get LuckyRound on Google Play" + store link. No text or wheel links are shared.
class ShareCard {
  static const width = 1080.0;
  static const height = 1350.0;

  static Future<Uint8List> render(ShareContent c, {required String footer, ui.Image? logo}) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, width, height));
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, width, height),
      Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(width, height), [Palette.brand, const Color(0xFFEC407A)]),
    );
    // Confetti dots.
    for (var i = 0; i < 40; i++) {
      final x = (i * 137.0) % width;
      final y = (i * 251.0) % (height * 0.4);
      canvas.drawCircle(Offset(x, y), 6 + (i % 4) * 3, Paint()..color = Palette.itemColor(i).withValues(alpha: 0.6));
    }
    // Card.
    final card = RRect.fromRectAndRadius(const Rect.fromLTWH(70, 230, width - 140, 840), const Radius.circular(56));
    canvas.drawRRect(card, Paint()..color = Colors.white);

    double y = 290;
    y = _text(canvas, c.wheelName, y, 52, const Color(0xFF6B6680), FontWeight.w700, maxLines: 2);
    y = _text(canvas, c.headline.toUpperCase(), y + 18, 40, Palette.brand, FontWeight.w800);
    y += 30;
    final teams = c.teams;
    if (teams != null) {
      for (var t = 0; t < teams.length && y < 1000; t++) {
        y = _text(canvas, '${'result.team'.tr(args: ['${t + 1}'])}: ${teams[t].join(', ')}', y, 40, const Color(0xFF1B1B1F), FontWeight.w600, maxLines: 2);
        y += 12;
      }
    } else if (c.results.length == 1) {
      _text(canvas, c.results.first, y + 60, 104, const Color(0xFF1B1B1F), FontWeight.w900, maxLines: 4);
    } else {
      for (var i = 0; i < c.results.length && y < 1000; i++) {
        y = _text(canvas, '${i + 1}. ${c.results[i]}', y, 54, const Color(0xFF1B1B1F), FontWeight.w700);
        y += 10;
      }
    }

    // Logo + footer.
    if (logo != null) {
      canvas.drawImageRect(logo, Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()), const Rect.fromLTWH(width / 2 - 70, 60, 140, 140), Paint());
    }
    _text(canvas, footer, 1130, 44, Colors.white, FontWeight.w800);
    _text(canvas, AppConfig.playStoreUrl.replaceFirst('https://', ''), 1200, 30, Colors.white.withValues(alpha: 0.85), FontWeight.w500);

    final img = await rec.endRecording().toImage(width.toInt(), height.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  static double _text(Canvas canvas, String s, double y, double size, Color color, FontWeight weight, {int maxLines = 1}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: weight, height: 1.2)),
      textAlign: TextAlign.center,
      textDirection: ui.TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: width - 220);
    tp.paint(canvas, Offset((width - tp.width) / 2, y));
    return y + tp.height;
  }

  static Future<ui.Image?> _logo() async {
    try {
      final data = await rootBundle.load('assets/images/logo.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 280);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  /// Renders and opens the system share sheet. Returns false on failure.
  static Future<bool> share(ShareContent c) async {
    try {
      final png = await render(c, footer: 'share.footer'.tr(), logo: await _logo());
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/luckyround_result.png');
      await file.writeAsBytes(png, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'image/png')]));
      return true;
    } catch (_) {
      return false;
    }
  }
}
