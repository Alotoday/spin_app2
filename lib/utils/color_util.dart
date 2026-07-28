import 'package:flutter/material.dart';

class ColorUtil {
  /// Chuyển chuỗi màu (ví dụ: "1F72F3", "0xFF1F72F3", "#1F72F3") thành Color
  static Color fromHex(String hexString) {
    final buffer = StringBuffer();
    String sanitized = hexString
        .toUpperCase()
        .replaceAll("#", "")
        .replaceAll("0X", "");

    if (sanitized.length == 6) {
      buffer.write("FF"); // Alpha mặc định là 100%
    } else if (sanitized.length == 8) {
      // đã có alpha
    } else {
      return Color(0xFF1F72F3);
    }

    buffer.write(sanitized);
    return Color(int.parse(buffer.toString(), radix: 16));
  }

  /// Chuyển Color → hex string (vd: "1F72F3" hoặc "FF1F72F3")
  static String toHex(Color color, {bool includeAlpha = false}) {
    final alpha = includeAlpha
        ? color.alpha.toRadixString(16).padLeft(2, '0')
        : '';
    return '$alpha${color.red.toRadixString(16).padLeft(2, '0')}'
            '${color.green.toRadixString(16).padLeft(2, '0')}'
            '${color.blue.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }
}
