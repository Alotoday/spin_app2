import 'package:lucky_round/remote/remote_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UpdateRequirement { none, optional, force }

/// Client-side rule from SPEC-ADHUB §4.3c:
/// build < min_version_code → force; build < latest_version_code → optional.
class UpdatePolicy {
  static const Duration snooze = Duration(days: 3);
  static const kSnoozedUntil = 'update_snoozed_until_ms';
  static const kSnoozedFor = 'update_snoozed_version';

  static UpdateRequirement evaluate({required int buildNumber, required UpdateConfig config}) {
    if (config.minVersionCode > 0 && buildNumber < config.minVersionCode) return UpdateRequirement.force;
    if (config.latestVersionCode > 0 && buildNumber < config.latestVersionCode) return UpdateRequirement.optional;
    return UpdateRequirement.none;
  }

  /// "Later" hides the optional prompt for 3 days, but a newer latest version
  /// shows it again right away.
  static bool isSnoozed(SharedPreferences prefs, UpdateConfig config, DateTime now) {
    final until = prefs.getInt(kSnoozedUntil);
    final forVersion = prefs.getInt(kSnoozedFor);
    if (until == null || forVersion != config.latestVersionCode) return false;
    return now.millisecondsSinceEpoch < until;
  }

  static Future<void> snoozeNow(SharedPreferences prefs, UpdateConfig config, DateTime now) async {
    await prefs.setInt(kSnoozedUntil, now.add(snooze).millisecondsSinceEpoch);
    await prefs.setInt(kSnoozedFor, config.latestVersionCode);
  }

  /// Picks the note for the current language, falling back to English, then any.
  static String localized(Map<String, String> texts, String lang) {
    final v = texts[lang];
    if (v != null && v.trim().isNotEmpty) return v;
    final en = texts['en'];
    if (en != null && en.trim().isNotEmpty) return en;
    return texts.values.firstWhere((t) => t.trim().isNotEmpty, orElse: () => '');
  }
}
