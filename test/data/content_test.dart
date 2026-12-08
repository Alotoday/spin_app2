import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/data/builtin_themes.dart';

Set<String> _keys(Map<String, dynamic> m, [String p = '']) => {
      for (final e in m.entries)
        if (e.value is Map<String, dynamic>) ..._keys(e.value as Map<String, dynamic>, '$p${e.key}.') else '$p${e.key}',
    };

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  test('en.json and vi.json have the same keys and no empty strings', () {
    final en = _json('lib/l10n/en.json');
    final vi = _json('lib/l10n/vi.json');
    expect(_keys(en), _keys(vi));
    void noEmpty(Map<String, dynamic> m, String file) {
      for (final e in m.entries) {
        if (e.value is Map<String, dynamic>) {
          noEmpty(e.value as Map<String, dynamic>, file);
        } else {
          expect((e.value as String).trim(), isNotEmpty, reason: '$file: ${e.key}');
        }
      }
    }

    noEmpty(en, 'en');
    noEmpty(vi, 'vi');
  });

  test('every tr() key used in lib/ exists in the translations', () {
    final keys = _keys(_json('lib/l10n/en.json'));
    final used = <String>{};
    final re = RegExp(r"""'([a-z_]+(?:\.[a-z0-9_]+)+)'\.tr\(""");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in re.allMatches(f.readAsStringSync())) {
        used.add(m.group(1)!);
      }
    }
    expect(used, isNotEmpty);
    expect(used.difference(keys), isEmpty, reason: 'missing translations');
  });

  test('no hard-coded gambling words in the UI text', () {
    for (final file in ['lib/l10n/en.json', 'lib/l10n/vi.json', 'assets/themes/en.json', 'assets/themes/vi.json']) {
      final text = File(file).readAsStringSync().toLowerCase();
      for (final banned in ['jackpot', 'casino', ' bet ', 'win money', 'gamble', 'cờ bạc', 'cá cược']) {
        expect(text.contains(banned), isFalse, reason: '$file contains "$banned"');
      }
    }
  });

  for (final lang in ['vi', 'en']) {
    test('built-in themes ($lang): 5 themes, 12–20 items, stable unique ids', () {
      final themes = BuiltInThemes.parse(_json('assets/themes/$lang.json'));
      expect(themes.map((t) => t.key), ['eat', 'watch', 'play', 'truth_dare', 'yes_no']);
      final truthDare = themes.firstWhere((t) => t.key == 'truth_dare');
      expect(truthDare.wheels.map((w) => w.builtInKey), ['truth', 'dare']);
      for (final t in themes) {
        for (final w in t.wheels) {
          expect(w.id, 'builtin:${w.builtInKey}');
          expect(w.isBuiltIn, isTrue);
          final ids = w.items.map((i) => i.id).toSet();
          expect(ids.length, w.items.length, reason: 'unique item ids in ${w.id}');
          if (t.key == 'yes_no') {
            expect(w.items.length, 2);
            expect(w.normalOnly, isTrue);
          } else {
            expect(w.items.length, inInclusiveRange(12, 20), reason: w.id);
          }
          for (final i in w.items) {
            expect(i.label.length, lessThanOrEqualTo(60));
          }
        }
      }
    });
  }

  test('theme content differs by language (VI local, EN American)', () {
    final vi = BuiltInThemes.parse(_json('assets/themes/vi.json')).first.wheels.first.items.map((i) => i.label);
    final en = BuiltInThemes.parse(_json('assets/themes/en.json')).first.wheels.first.items.map((i) => i.label);
    expect(vi, contains('Phở'));
    expect(en, contains('Tacos'));
  });
}
