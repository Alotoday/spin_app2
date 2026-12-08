import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/core/clock.dart';
import 'package:lucky_round/data/stores.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum MigrationOutcome { freshInstall, upgradedFromV1, alreadyMigrated }

/// One-time setup of the v2 data layout (SPEC-APP §11).
///
/// * Users updating from the store version keep points (`USER_POINT`),
///   language (`USER_LANGUAGE`) and theme (`USER_THEME`); they get no
///   `initial_points`, skip onboarding, and are not treated as "first day".
/// * Fresh installs get `initial_points`.
/// * Old remote-config cache and unused keys are removed; the installation id
///   (`REMOTE_CONFIG_INSTALLATION_ID`) is kept for telemetry.
class Migration {
  static const kMigrated = 'migrated_v2';
  static const kInstallationId = 'REMOTE_CONFIG_INSTALLATION_ID';

  static const legacyMarkers = ['USER_POINT', 'USER_LOAD_INIT_DATA', 'USER_LANGUAGE', 'USER_THEME', 'INIT_POINT', 'REMOTE_CONFIG_JSON'];

  static const obsoleteKeys = [
    'USER_LOAD_INIT_DATA',
    'USER_THEME',
    'AD_ID_ANDROID',
    'AD_ID_IOS',
    'AD_INTERVAL',
    'AD_WAITING_TIME',
    'DEFAULT_LANGUAGE',
    'INIT_POINT',
    'PRIMARY_COLOR',
    'THEME',
    'REMOTE_CONFIG_JSON',
    'REMOTE_CONFIG_FETCHED_AT',
    'REMOTE_CONFIG_EXPIRES_AT',
    'REMOTE_CONFIG_TRUSTED',
  ];

  static Future<MigrationOutcome> run(SharedPreferences prefs, {required int initialPoints, Now? now}) async {
    final clock = now ?? DateTime.now;
    if (prefs.getBool(kMigrated) == true) return MigrationOutcome.alreadyMigrated;

    final isUpgrade = legacyMarkers.any(prefs.containsKey);
    MigrationOutcome outcome;
    if (isUpgrade) {
      final points = prefs.getInt(EconomyStore.kPoints) ?? 0;
      await prefs.setInt(EconomyStore.kPoints, points < 0 ? 0 : points);
      final theme = prefs.getString('USER_THEME');
      if (theme == 'light' || theme == 'dark') {
        await prefs.setString(SettingsStore.kThemeMode, theme!);
      }
      final yesterday = clock().subtract(const Duration(days: 1));
      await prefs.setString(AdCounters.kFirstOpenDate, dayKey(yesterday));
      await prefs.setBool(SettingsStore.kOnboardingDone, true);
      outcome = MigrationOutcome.upgradedFromV1;
    } else {
      await prefs.setInt(EconomyStore.kPoints, initialPoints);
      outcome = MigrationOutcome.freshInstall;
    }
    for (final k in obsoleteKeys) {
      await prefs.remove(k);
    }
    await prefs.setBool(kMigrated, true);
    return outcome;
  }
}
