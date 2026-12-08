import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/data/migration.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/data/stores.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Wheel wheel(String id, {List<String> labels = const ['A', 'B']}) => Wheel(
      id: id,
      name: 'W $id',
      items: [for (var i = 0; i < labels.length; i++) WheelItem(id: 'i$i', label: labels[i], color: 0xFF000000)],
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('Migration (SPEC-APP §11)', () {
    final now = DateTime(2026, 12, 20, 10);

    test('fresh install gets initial points and onboarding', () async {
      expect(await Migration.run(prefs, initialPoints: 10, now: () => now), MigrationOutcome.freshInstall);
      expect(prefs.getInt(EconomyStore.kPoints), 10);
      expect(SettingsStore(prefs).onboardingDone, isFalse);
      expect(prefs.getString(AdCounters.kFirstOpenDate), isNull, reason: 'set on first session start');
      expect(await Migration.run(prefs, initialPoints: 99, now: () => now), MigrationOutcome.alreadyMigrated);
      expect(prefs.getInt(EconomyStore.kPoints), 10, reason: 'runs once');
    });

    test('update from the store version keeps points, language, theme, installation id', () async {
      SharedPreferences.setMockInitialValues({
        'USER_LOAD_INIT_DATA': true,
        'USER_POINT': 7,
        'USER_LANGUAGE': 'en',
        'USER_THEME': 'dark',
        'INIT_POINT': 3,
        'AD_ID_ANDROID': 'x',
        'REMOTE_CONFIG_JSON': '{}',
        'REMOTE_CONFIG_FETCHED_AT': 1,
        'REMOTE_CONFIG_INSTALLATION_ID': '11111111-2222-4333-8444-555555555555',
      });
      prefs = await SharedPreferences.getInstance();
      expect(await Migration.run(prefs, initialPoints: 10, now: () => now), MigrationOutcome.upgradedFromV1);
      expect(prefs.getInt('USER_POINT'), 7, reason: 'no initial_points for existing users');
      expect(SettingsStore(prefs).language, 'en');
      expect(SettingsStore(prefs).themeMode.value, ThemeMode.dark);
      expect(SettingsStore(prefs).onboardingDone, isTrue);
      expect(prefs.getString(AdCounters.kFirstOpenDate), '2026-12-19', reason: 'not treated as install day');
      expect(prefs.getString(Migration.kInstallationId), '11111111-2222-4333-8444-555555555555');
      for (final k in ['USER_LOAD_INIT_DATA', 'USER_THEME', 'INIT_POINT', 'AD_ID_ANDROID', 'REMOTE_CONFIG_JSON', 'REMOTE_CONFIG_FETCHED_AT']) {
        expect(prefs.containsKey(k), isFalse, reason: k);
      }
      expect(prefs.getBool(Migration.kMigrated), isTrue);
      // Session start keeps the preset install day.
      await AdCounters(prefs, now: () => now).startSession();
      expect(AdCounters(prefs, now: () => now).isInstallDay, isFalse);
    });
  });

  group('WheelStore', () {
    test('save, update, delete, persisted', () async {
      final s = WheelStore(prefs);
      await s.save(wheel('a'));
      await s.save(wheel('b'));
      await s.save(wheel('a', labels: ['X', 'Y', 'Z']));
      final s2 = WheelStore(prefs);
      expect(s2.wheels.value.map((w) => w.id), ['a', 'b']);
      expect(s2.byId('a')!.items.map((i) => i.label), ['X', 'Y', 'Z']);
      await s2.delete('a');
      expect(WheelStore(prefs).wheels.value.map((w) => w.id), ['b']);
    });

    test('recent: most recent first, max 5, deleted wheels removed', () async {
      final s = WheelStore(prefs);
      for (final id in ['1', '2', '3', 'builtin:eat', '4', '5', '2']) {
        await s.touch(id);
      }
      expect(s.recent.value, ['2', '5', '4', 'builtin:eat', '3']);
      await s.save(wheel('2'));
      await s.delete('2');
      expect(WheelStore(prefs).recent.value, ['5', '4', 'builtin:eat', '3']);
    });
  });

  group('HistoryStore', () {
    SpinRecord rec(int i, {String wheelId = 'w', SpinMode mode = SpinMode.normal, List<String>? results}) =>
        SpinRecord(id: 'r$i', wheelId: wheelId, wheelName: 'W', mode: mode, results: results ?? ['R${i % 3}'], at: DateTime(2026, 1, 1).add(Duration(minutes: i)));

    test('keeps at most 500 records, newest first', () async {
      final h = HistoryStore(prefs);
      for (var i = 0; i < 505; i++) {
        await h.add(rec(i));
      }
      final h2 = HistoryStore(prefs);
      expect(h2.records.value.length, 500);
      expect(h2.records.value.first.id, 'r504');
      expect(h2.records.value.last.id, 'r5');
    });

    test('remove one, clear per wheel, frequency excludes teams', () async {
      final h = HistoryStore(prefs);
      await h.add(rec(1, results: ['Pho']));
      await h.add(rec(2, results: ['Pho', 'Pizza'], mode: SpinMode.multi));
      await h.add(rec(3, wheelId: 'x', results: ['Yes']));
      await h.add(SpinRecord(id: 't', wheelId: 'w', wheelName: 'W', mode: SpinMode.teams, results: const [], teams: const [['a'], ['b']], at: DateTime(2026)));
      expect(HistoryStore.frequency(h.records.value.where((r) => r.wheelId == 'w')), {'Pho': 2, 'Pizza': 1});
      await h.remove('r1');
      expect(h.records.value.length, 3);
      await h.clear(wheelId: 'w');
      expect(h.records.value.map((r) => r.id), ['r3']);
      await h.clear();
      expect(HistoryStore(prefs).records.value, isEmpty);
      expect(SpinRecord.fromJson(SpinRecord(id: 'z', wheelId: 'w', wheelName: 'W', mode: SpinMode.teams, results: const [], teams: const [['a', 'b']], at: DateTime(2026)).toJson()).teams, [
        ['a', 'b'],
      ]);
    });
  });

  test('Wheel.validate: name and 2–30 items of ≤ 40 chars', () {
    expect(wheel('a').validate(), isEmpty);
    expect(wheel('a', labels: ['A']).validate(), contains('editor.err_min_items'));
    expect(wheel('a', labels: List.generate(31, (i) => '$i')).validate(), contains('editor.err_max_items'));
    expect(wheel('a', labels: ['A', 'x' * 41]).validate(), contains('editor.err_item_long'));
    expect(wheel('a').copyWith(name: ' ').validate(), contains('editor.err_name_required'));
    expect(wheel('a', labels: ['A', '', ' ', 'B']).validate(), isEmpty, reason: 'blank rows are ignored');
  });
}
