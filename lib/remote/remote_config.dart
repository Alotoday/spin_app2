// Remote config schema 2 (docs/SPEC-ADHUB.md §5) with embedded defaults.
//
// Priority: valid remote → cached → embedded default, key by key. Any key that
// is missing or has the wrong type falls back to its default; a document with
// `schema != 2` is ignored as a whole.

enum ConfigSource { embedded, cache, remote }

int _int(Object? v, int fallback, {int min = 0, int max = 1 << 30}) {
  if (v is int && v >= min && v <= max) return v;
  if (v is double && v == v.roundToDouble() && v >= min && v <= max) return v.toInt();
  return fallback;
}

bool _bool(Object? v, bool fallback) => v is bool ? v : fallback;

String _str(Object? v, String fallback) => v is String ? v : fallback;

Map<String, dynamic> _map(Object? v) => v is Map<String, dynamic> ? v : const {};

Map<String, String> _langMap(Object? v) {
  final out = <String, String>{};
  _map(v).forEach((k, val) {
    if (val is String) out[k] = val;
  });
  return out;
}

class AdFormatConfig {
  final bool enabled;
  final String unitId;
  const AdFormatConfig({required this.enabled, this.unitId = ''});

  factory AdFormatConfig.parse(Object? json, AdFormatConfig d) {
    final m = _map(json);
    return AdFormatConfig(enabled: _bool(m['enabled'], d.enabled), unitId: _str(m['unit_id'], d.unitId).trim());
  }
}

class InterstitialCaps {
  final int everyNActions;
  final int minIntervalSec;
  final int maxPerDay;
  final int sessionGraceSec;
  final bool skipFirstDay;
  const InterstitialCaps({
    this.everyNActions = 3,
    this.minIntervalSec = 60,
    this.maxPerDay = 10,
    this.sessionGraceSec = 60,
    this.skipFirstDay = true,
  });

  factory InterstitialCaps.parse(Object? json) {
    const d = InterstitialCaps();
    final m = _map(json);
    return InterstitialCaps(
      everyNActions: _int(m['every_n_actions'], d.everyNActions, min: 1, max: 1000),
      minIntervalSec: _int(m['min_interval_sec'], d.minIntervalSec, max: 86400),
      maxPerDay: _int(m['max_per_day'], d.maxPerDay, max: 1000),
      sessionGraceSec: _int(m['session_grace_sec'], d.sessionGraceSec, max: 86400),
      skipFirstDay: _bool(m['skip_first_day'], d.skipFirstDay),
    );
  }
}

class RewardedCaps {
  final int maxPerDay;
  const RewardedCaps({this.maxPerDay = 20});
  factory RewardedCaps.parse(Object? json) =>
      RewardedCaps(maxPerDay: _int(_map(json)['max_per_day'], 20, max: 1000));
}

class AppOpenCaps {
  final int minIntervalSec;
  final int maxPerDay;
  final bool skipFirstSession;
  const AppOpenCaps({this.minIntervalSec = 14400, this.maxPerDay = 3, this.skipFirstSession = true});
  factory AppOpenCaps.parse(Object? json) {
    const d = AppOpenCaps();
    final m = _map(json);
    return AppOpenCaps(
      minIntervalSec: _int(m['min_interval_sec'], d.minIntervalSec, max: 7 * 86400),
      maxPerDay: _int(m['max_per_day'], d.maxPerDay, max: 1000),
      skipFirstSession: _bool(m['skip_first_session'], d.skipFirstSession),
    );
  }
}

class AdsConfig {
  final bool masterEnabled;
  final AdFormatConfig rewarded;
  final AdFormatConfig interstitial;
  final AdFormatConfig appOpen;
  final InterstitialCaps interstitialCaps;
  final RewardedCaps rewardedCaps;
  final AppOpenCaps appOpenCaps;

  const AdsConfig({
    this.masterEnabled = true,
    this.rewarded = const AdFormatConfig(enabled: true),
    this.interstitial = const AdFormatConfig(enabled: true),
    this.appOpen = const AdFormatConfig(enabled: false),
    this.interstitialCaps = const InterstitialCaps(),
    this.rewardedCaps = const RewardedCaps(),
    this.appOpenCaps = const AppOpenCaps(),
  });

  factory AdsConfig.parse(Object? json) {
    const d = AdsConfig();
    final m = _map(json);
    final caps = _map(m['caps']);
    return AdsConfig(
      masterEnabled: _bool(m['master_enabled'], d.masterEnabled),
      rewarded: AdFormatConfig.parse(m['rewarded'], d.rewarded),
      interstitial: AdFormatConfig.parse(m['interstitial'], d.interstitial),
      appOpen: AdFormatConfig.parse(m['app_open'], d.appOpen),
      interstitialCaps: InterstitialCaps.parse(caps['interstitial']),
      rewardedCaps: RewardedCaps.parse(caps['rewarded']),
      appOpenCaps: AppOpenCaps.parse(caps['app_open']),
    );
  }
}

class UpdateConfig {
  final int latestVersionCode;
  final String latestVersionName;
  final int minVersionCode;
  final String storeUrl;
  final Map<String, String> notes;

  const UpdateConfig({
    this.latestVersionCode = 0,
    this.latestVersionName = '',
    this.minVersionCode = 0,
    this.storeUrl = '',
    this.notes = const {},
  });

  factory UpdateConfig.parse(Object? json) {
    final m = _map(json);
    return UpdateConfig(
      latestVersionCode: _int(m['latest_version_code'], 0),
      latestVersionName: _str(m['latest_version_name'], ''),
      minVersionCode: _int(m['min_version_code'], 0),
      storeUrl: _str(m['store_url'], ''),
      notes: _langMap(m['notes']),
    );
  }
}

class MaintenanceConfig {
  final bool enabled;
  final Map<String, String> message;
  const MaintenanceConfig({this.enabled = false, this.message = const {}});
  factory MaintenanceConfig.parse(Object? json) {
    final m = _map(json);
    return MaintenanceConfig(enabled: _bool(m['enabled'], false), message: _langMap(m['message']));
  }
}

class TelemetryConfig {
  final bool enabled;
  final String endpoint;
  const TelemetryConfig({this.enabled = true, this.endpoint = ''});
}

/// App-specific values from the free key-value `settings` object.
class EconomySettings {
  final int initialPoints;
  final int spinCost;
  final int dailyFreePoints;
  final int rewardPoints;
  final int freeCustomWheels;

  const EconomySettings({
    this.initialPoints = 10,
    this.spinCost = 1,
    this.dailyFreePoints = 5,
    this.rewardPoints = 3,
    this.freeCustomWheels = 5,
  });

  factory EconomySettings.parse(Map<String, dynamic> s) {
    const d = EconomySettings();
    return EconomySettings(
      initialPoints: _int(s['initial_points'], d.initialPoints, max: 1000),
      spinCost: _int(s['spin_cost'], d.spinCost, max: 100),
      dailyFreePoints: _int(s['daily_free_points'], d.dailyFreePoints, max: 1000),
      rewardPoints: _int(s['reward_points'], d.rewardPoints, min: 1, max: 1000),
      freeCustomWheels: _int(s['free_custom_wheels'], d.freeCustomWheels, min: 1, max: 100),
    );
  }
}

class RemoteConfig {
  final int version;
  final int ttlSec;
  final AdsConfig ads;
  final UpdateConfig update;
  final MaintenanceConfig maintenance;
  final EconomySettings economy;
  final Map<String, dynamic> settings;
  final TelemetryConfig telemetry;
  final ConfigSource source;

  const RemoteConfig({
    this.version = 0,
    this.ttlSec = 21600,
    this.ads = const AdsConfig(),
    this.update = const UpdateConfig(),
    this.maintenance = const MaintenanceConfig(),
    this.economy = const EconomySettings(),
    this.settings = const {},
    this.telemetry = const TelemetryConfig(),
    this.source = ConfigSource.embedded,
  });

  static const RemoteConfig defaults = RemoteConfig();

  /// Returns null when the document must be ignored (not schema 2, or meant for
  /// another app/platform).
  static RemoteConfig? tryParse(Object? json, {required String appCode, required String platform, ConfigSource source = ConfigSource.remote}) {
    if (json is! Map<String, dynamic>) return null;
    if (json['schema'] != 2) return null;
    if (json['app'] is String && json['app'] != appCode) return null;
    if (json['platform'] is String && json['platform'] != platform) return null;
    final settings = Map<String, dynamic>.from(_map(json['settings']));
    final telemetryJson = _map(json['telemetry']);
    return RemoteConfig(
      version: _int(json['version'], 0),
      ttlSec: _int(json['ttl_sec'], 21600, min: 60, max: 7 * 86400),
      ads: AdsConfig.parse(json['ads']),
      update: UpdateConfig.parse(json['update']),
      maintenance: MaintenanceConfig.parse(json['maintenance']),
      economy: EconomySettings.parse(settings),
      settings: settings,
      telemetry: TelemetryConfig(
        enabled: _bool(telemetryJson['enabled'], true),
        endpoint: _str(telemetryJson['endpoint'], ''),
      ),
      source: source,
    );
  }

  RemoteConfig withSource(ConfigSource s) => RemoteConfig(
        version: version,
        ttlSec: ttlSec,
        ads: ads,
        update: update,
        maintenance: maintenance,
        economy: economy,
        settings: settings,
        telemetry: telemetry,
        source: s,
      );
}
