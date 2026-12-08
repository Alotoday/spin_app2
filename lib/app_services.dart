import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/ads/ad_manager.dart';
import 'package:lucky_round/ads/consent_gateway.dart';
import 'package:lucky_round/config/app_config.dart';
import 'package:lucky_round/core/clock.dart';
import 'package:lucky_round/data/stores.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:lucky_round/remote/remote_config_service.dart';
import 'package:lucky_round/telemetry/telemetry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Process-wide services, created once in main() before runApp().
class AppServices {
  static late AppServices I;

  final SharedPreferences prefs;
  final RemoteConfigService config;
  final EconomyStore economy;
  final AdCounters counters;
  final AdManager ads;
  final WheelStore wheels;
  final HistoryStore history;
  final SettingsStore settings;
  final Telemetry telemetry;
  final int buildNumber;
  final String versionName;

  AppServices({
    required this.prefs,
    required this.config,
    required this.economy,
    required this.counters,
    required this.ads,
    required this.wheels,
    required this.history,
    required this.settings,
    required this.telemetry,
    required this.buildNumber,
    required this.versionName,
  });

  EconomySettings get rules => config.value.economy;

  /// Device region from the system locale (no GeoIP), 'ZZ' when unknown.
  static String deviceCountry(String? countryCode) {
    final c = (countryCode ?? '').toUpperCase();
    return RegExp(r'^[A-Z]{2}$').hasMatch(c) ? c : 'ZZ';
  }

  /// Queues the anonymous summary of what happened since the last call.
  Future<void> recordTelemetrySegment({required String lang, required String? countryCode}) => telemetry.enqueue(SessionSummary(
        date: dayKey(DateTime.now()),
        versionCode: buildNumber,
        country: deviceCountry(countryCode),
        lang: lang,
        firstOpenDate: counters.firstOpenDate,
        ads: ads.stats.takeDelta(),
      ));

  Future<void> sendTelemetry() {
    final t = config.value.telemetry;
    final endpoint = t.endpoint.isNotEmpty ? t.endpoint : AppConfig.defaultEventsUrl;
    return telemetry.send(enabled: t.enabled, endpoint: endpoint, installationId: InstallationId.get(prefs));
  }

  factory AppServices.create(SharedPreferences prefs, {int buildNumber = 0, String versionName = '', ConsentProvider? consent}) {
    final config = RemoteConfigService(prefs: prefs)..loadCached();
    final economy = EconomyStore(prefs);
    final counters = AdCounters(prefs);
    final manager = AdManager(adsConfig: () => config.value.ads, economy: economy, counters: counters, consent: consent);
    config.current.addListener(manager.onConfigChanged);
    return AppServices(
      prefs: prefs,
      config: config,
      economy: economy,
      counters: counters,
      ads: manager,
      wheels: WheelStore(prefs),
      history: HistoryStore(prefs),
      settings: SettingsStore(prefs),
      telemetry: Telemetry(prefs: prefs, appCode: AppConfig.appCode, platform: AppConfig.platform, timeout: AppConfig.eventsTimeout),
      buildNumber: buildNumber,
      versionName: versionName,
    );
  }
}
