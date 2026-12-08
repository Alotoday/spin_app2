import 'package:flutter/material.dart';

/// Colors and wheel skins. Flat, colorful, works in light and dark themes.
class Palette {
  const Palette._();

  static const Color brand = Color(0xFF6C4DFF);
  static const Color brandDark = Color(0xFF9B87FF);
  static const Color pointGold = Color(0xFFFFB300);

  /// Item colors assigned in order; chosen for readable white text.
  static const List<Color> items = [
    Color(0xFFEF5350), Color(0xFF42A5F5), Color(0xFF66BB6A), Color(0xFFFFA726),
    Color(0xFFAB47BC), Color(0xFF26C6DA), Color(0xFFEC407A), Color(0xFF8D6E63),
    Color(0xFF5C6BC0), Color(0xFF9CCC65), Color(0xFFFF7043), Color(0xFF26A69A),
  ];

  static Color itemColor(int index) => items[index % items.length];

  /// Black or white, whichever reads better on [bg].
  static Color onColor(Color bg) => bg.computeLuminance() > 0.55 ? const Color(0xFF1B1B1F) : Colors.white;
}

/// A wheel skin: rim, hub and pointer style, optionally a segment palette that
/// replaces item colors while drawing.
class WheelSkin {
  final String id;
  final String nameKey;
  final bool free;
  final List<Color> rim;
  final Color hub;
  final Color pointer;
  final List<Color>? segments;
  final Color? textColor;

  const WheelSkin({
    required this.id,
    required this.nameKey,
    required this.free,
    required this.rim,
    required this.hub,
    required this.pointer,
    this.segments,
    this.textColor,
  });

  Color segmentColor(int index, Color itemColor) => segments == null ? itemColor : segments![index % segments!.length];

  static const List<WheelSkin> all = [
    WheelSkin(id: 'classic', nameKey: 'skins.classic', free: true, rim: [Color(0xFF6C4DFF), Color(0xFF8E7BFF)], hub: Colors.white, pointer: Color(0xFFFF5252)),
    WheelSkin(
      id: 'pastel', nameKey: 'skins.pastel', free: true, rim: [Color(0xFFF8BBD0), Color(0xFFB3E5FC)], hub: Colors.white, pointer: Color(0xFFF06292),
      segments: [Color(0xFFFFCDD2), Color(0xFFC8E6C9), Color(0xFFBBDEFB), Color(0xFFFFF9C4), Color(0xFFE1BEE7), Color(0xFFFFE0B2)],
      textColor: Color(0xFF37474F),
    ),
    WheelSkin(
      id: 'ocean', nameKey: 'skins.ocean', free: true, rim: [Color(0xFF0277BD), Color(0xFF26C6DA)], hub: Color(0xFFE0F7FA), pointer: Color(0xFFFFCA28),
      segments: [Color(0xFF0288D1), Color(0xFF26A69A), Color(0xFF00ACC1), Color(0xFF1E88E5), Color(0xFF00897B), Color(0xFF039BE5)],
    ),
    WheelSkin(
      id: 'neon', nameKey: 'skins.neon', free: false, rim: [Color(0xFF00E5FF), Color(0xFFD500F9)], hub: Color(0xFF12002B), pointer: Color(0xFF76FF03),
      segments: [Color(0xFF6200EA), Color(0xFF00B8D4), Color(0xFFC51162), Color(0xFF00C853), Color(0xFFAA00FF), Color(0xFFFF6D00)],
    ),
    WheelSkin(
      id: 'candy', nameKey: 'skins.candy', free: false, rim: [Color(0xFFFF4081), Color(0xFFFFD740)], hub: Color(0xFFFFF3E0), pointer: Color(0xFF7C4DFF),
      segments: [Color(0xFFFF80AB), Color(0xFFFFD180), Color(0xFFB388FF), Color(0xFF84FFFF), Color(0xFFFF9E80), Color(0xFFCCFF90)],
      textColor: Color(0xFF3E2723),
    ),
    WheelSkin(
      id: 'forest', nameKey: 'skins.forest', free: false, rim: [Color(0xFF2E7D32), Color(0xFF8D6E63)], hub: Color(0xFFF1F8E9), pointer: Color(0xFFFFB300),
      segments: [Color(0xFF388E3C), Color(0xFF6D4C41), Color(0xFF689F38), Color(0xFF827717), Color(0xFF2E7D32), Color(0xFF5D4037)],
    ),
    WheelSkin(
      id: 'sunset', nameKey: 'skins.sunset', free: false, rim: [Color(0xFFFF6F00), Color(0xFFD81B60)], hub: Color(0xFFFFF8E1), pointer: Color(0xFF4A148C),
      segments: [Color(0xFFFF7043), Color(0xFFEC407A), Color(0xFFFFA726), Color(0xFFAB47BC), Color(0xFFEF5350), Color(0xFFFFCA28)],
    ),
    WheelSkin(
      id: 'mono', nameKey: 'skins.mono', free: false, rim: [Color(0xFF212121), Color(0xFF757575)], hub: Colors.white, pointer: Color(0xFFE53935),
      segments: [Color(0xFF263238), Color(0xFF546E7A), Color(0xFF37474F), Color(0xFF78909C)],
    ),
  ];

  static WheelSkin byId(String id) => all.firstWhere((s) => s.id == id, orElse: () => all.first);
}
