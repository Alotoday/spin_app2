import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:lucky_round/core/clock.dart';
import 'package:lucky_round/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-created wheels + "recent" list, stored as JSON in SharedPreferences.
class WheelStore {
  static const kWheels = 'wheels_v2';
  static const kRecent = 'recent_wheels_v2';
  static const int recentLimit = 5;

  final SharedPreferences prefs;
  final ValueNotifier<List<Wheel>> wheels = ValueNotifier(const []);
  final ValueNotifier<List<String>> recent = ValueNotifier(const []);

  WheelStore(this.prefs) {
    wheels.value = _read();
    recent.value = prefs.getStringList(kRecent) ?? const [];
  }

  List<Wheel> _read() {
    final raw = prefs.getString(kWheels);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list.whereType<Map<String, dynamic>>().map(Wheel.fromJson).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _write(List<Wheel> list) async {
    wheels.value = List.unmodifiable(list);
    await prefs.setString(kWheels, jsonEncode(list.map((w) => w.toJson()).toList()));
  }

  Wheel? byId(String id) {
    for (final w in wheels.value) {
      if (w.id == id) return w;
    }
    return null;
  }

  Future<void> save(Wheel wheel) async {
    final list = [...wheels.value];
    final i = list.indexWhere((w) => w.id == wheel.id);
    if (i >= 0) {
      list[i] = wheel;
    } else {
      list.add(wheel);
    }
    await _write(list);
  }

  Future<void> delete(String id) async {
    await _write(wheels.value.where((w) => w.id != id).toList());
    await _setRecent(recent.value.where((r) => r != id).toList());
  }

  /// Most recent first, at most [recentLimit]. Ids are custom wheel ids or
  /// `builtin:<key>`.
  Future<void> touch(String id) => _setRecent([id, ...recent.value.where((r) => r != id)].take(recentLimit).toList());

  Future<void> _setRecent(List<String> ids) async {
    recent.value = List.unmodifiable(ids);
    await prefs.setStringList(kRecent, ids);
  }
}

/// Spin history, newest first, capped at [limit] records.
class HistoryStore {
  static const kHistory = 'history_v2';
  static const int limit = 500;

  final SharedPreferences prefs;
  final ValueNotifier<List<SpinRecord>> records = ValueNotifier(const []);

  HistoryStore(this.prefs) {
    final raw = prefs.getString(kHistory);
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List;
        records.value = list.whereType<Map<String, dynamic>>().map(SpinRecord.fromJson).toList();
      } catch (_) {}
    }
  }

  Future<void> _write(List<SpinRecord> list) async {
    records.value = List.unmodifiable(list);
    await prefs.setString(kHistory, jsonEncode(list.map((r) => r.toJson()).toList()));
  }

  Future<void> add(SpinRecord r) {
    final list = [r, ...records.value];
    return _write(list.length > limit ? list.sublist(0, limit) : list);
  }

  Future<void> remove(String id) => _write(records.value.where((r) => r.id != id).toList());

  Future<void> clear({String? wheelId}) =>
      _write(wheelId == null ? const [] : records.value.where((r) => r.wheelId != wheelId).toList());

  /// How often each result came up for one wheel (teams mode excluded).
  static Map<String, int> frequency(Iterable<SpinRecord> records) {
    final out = <String, int>{};
    for (final r in records) {
      if (r.mode == SpinMode.teams) continue;
      for (final res in r.results) {
        out[res] = (out[res] ?? 0) + 1;
      }
    }
    return out;
  }
}

/// App preferences (SPEC-APP §5 Prefs).
class SettingsStore {
  static const kLanguage = 'USER_LANGUAGE'; // legacy key kept on purpose
  static const kThemeMode = 'pref_theme_mode';
  static const kSound = 'pref_sound_on';
  static const kHaptics = 'pref_haptics_on';
  static const kOnboardingDone = 'pref_onboarding_done';

  final SharedPreferences prefs;
  late final ValueNotifier<ThemeMode> themeMode = ValueNotifier(_parseTheme(prefs.getString(kThemeMode)));
  late final ValueNotifier<bool> soundOn = ValueNotifier(prefs.getBool(kSound) ?? true);
  late final ValueNotifier<bool> hapticsOn = ValueNotifier(prefs.getBool(kHaptics) ?? true);

  SettingsStore(this.prefs);

  static ThemeMode _parseTheme(String? s) => switch (s) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  String? get language {
    final l = prefs.getString(kLanguage);
    return (l == 'vi' || l == 'en') ? l : null;
  }

  Future<void> setLanguage(String lang) => prefs.setString(kLanguage, lang);

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode.value = m;
    await prefs.setString(kThemeMode, m.name);
  }

  Future<void> setSound(bool v) async {
    soundOn.value = v;
    await prefs.setBool(kSound, v);
  }

  Future<void> setHaptics(bool v) async {
    hapticsOn.value = v;
    await prefs.setBool(kHaptics, v);
  }

  bool get onboardingDone => prefs.getBool(kOnboardingDone) ?? false;
  Future<void> setOnboardingDone() => prefs.setBool(kOnboardingDone, true);

  /// Default language for a fresh install: Vietnamese device → vi, else en.
  static String defaultLanguageFor(String deviceLanguageCode) => deviceLanguageCode == 'vi' ? 'vi' : 'en';

  static String today(Now now) => dayKey(now());
}
