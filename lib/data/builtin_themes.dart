import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/ui/palette.dart';

/// A built-in theme from `assets/themes/{lang}.json`. Truth or Dare has two
/// wheels (Truth / Dare); the others have one.
class BuiltInTheme {
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final List<Wheel> wheels;

  const BuiltInTheme({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.wheels,
  });
}

class BuiltInThemes {
  static const icons = <String, IconData>{
    'restaurant': Icons.restaurant_rounded,
    'movie': Icons.movie_rounded,
    'sports_esports': Icons.sports_esports_rounded,
    'theater_comedy': Icons.theater_comedy_rounded,
    'thumbs_up_down': Icons.thumbs_up_down_rounded,
  };

  static final Map<String, List<BuiltInTheme>> _cache = {};

  static String wheelId(String key) => 'builtin:$key';

  static Future<List<BuiltInTheme>> load(String lang, [AssetBundle? bundle]) async {
    final l = lang == 'vi' ? 'vi' : 'en';
    final cached = _cache[l];
    if (cached != null) return cached;
    final raw = await (bundle ?? rootBundle).loadString('assets/themes/$l.json');
    final themes = parse(jsonDecode(raw) as Map<String, dynamic>);
    _cache[l] = themes;
    return themes;
  }

  static List<BuiltInTheme> parse(Map<String, dynamic> json) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return (json['themes'] as List).cast<Map<String, dynamic>>().map((t) {
      final normalOnly = t['normalOnly'] == true;
      final wheels = (t['wheels'] as List).cast<Map<String, dynamic>>().map((w) {
        final items = (w['items'] as List).cast<Map<String, dynamic>>();
        return Wheel(
          id: wheelId(w['key'] as String),
          name: w['name'] as String,
          items: [
            for (var i = 0; i < items.length; i++)
              WheelItem(id: items[i]['id'] as String, label: items[i]['label'] as String, color: Palette.itemColor(i).toARGB32()),
          ],
          isBuiltIn: true,
          builtInKey: w['key'] as String,
          normalOnly: normalOnly,
          createdAt: epoch,
          updatedAt: epoch,
        );
      }).toList();
      return BuiltInTheme(
        key: t['key'] as String,
        title: t['title'] as String,
        subtitle: t['subtitle'] as String? ?? '',
        icon: icons[t['icon']] ?? Icons.casino_rounded,
        color: Color(int.parse((t['color'] as String).substring(1), radix: 16) | 0xFF000000),
        wheels: wheels,
      );
    }).toList();
  }

  /// Finds a built-in wheel by its `builtin:<key>` id in the given language.
  static Wheel? findWheel(List<BuiltInTheme> themes, String id) {
    for (final t in themes) {
      for (final w in t.wheels) {
        if (w.id == id) return w;
      }
    }
    return null;
  }
}
