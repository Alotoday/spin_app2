import 'package:lucky_round/core/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted frequency-cap counters (SPEC-APP §5 AdCounters).
class AdCounters {
  static const kFirstOpenDate = 'ads_first_open_date';
  static const kSessionCount = 'ads_session_count';
  static const kInterstitialToday = 'ads_it_today';
  static const kInterstitialDate = 'ads_it_date';
  static const kLastInterstitialAt = 'ads_it_last_ms';
  static const kActionsSince = 'ads_it_actions_since';
  static const kAppOpenToday = 'ads_ao_today';
  static const kAppOpenDate = 'ads_ao_date';
  static const kLastAppOpenAt = 'ads_ao_last_ms';
  static const kLastRewardedAt = 'ads_rw_last_ms';

  final SharedPreferences prefs;
  final Now now;

  AdCounters(this.prefs, {Now? now}) : now = now ?? DateTime.now;

  String get _today => dayKey(now());

  /// Sets the install day once (migration may preset it to yesterday for
  /// users updating from the old version) and counts sessions.
  Future<void> startSession() async {
    if (!prefs.containsKey(kFirstOpenDate)) {
      await prefs.setString(kFirstOpenDate, _today);
    }
    await prefs.setInt(kSessionCount, sessionCount + 1);
  }

  String get firstOpenDate => prefs.getString(kFirstOpenDate) ?? _today;
  int get sessionCount => prefs.getInt(kSessionCount) ?? 0;
  bool get isInstallDay => firstOpenDate == _today;

  int get interstitialToday => prefs.getString(kInterstitialDate) == _today ? (prefs.getInt(kInterstitialToday) ?? 0) : 0;
  DateTime? get lastInterstitialAt => _time(kLastInterstitialAt);
  int get actionsSinceInterstitial => prefs.getInt(kActionsSince) ?? 0;

  int get appOpenToday => prefs.getString(kAppOpenDate) == _today ? (prefs.getInt(kAppOpenToday) ?? 0) : 0;
  DateTime? get lastAppOpenAt => _time(kLastAppOpenAt);
  DateTime? get lastRewardedAt => _time(kLastRewardedAt);

  DateTime? _time(String key) {
    final ms = prefs.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> recordAction() => prefs.setInt(kActionsSince, actionsSinceInterstitial + 1);

  Future<void> recordInterstitialShown() async {
    await prefs.setString(kInterstitialDate, _today);
    await prefs.setInt(kInterstitialToday, interstitialToday + 1);
    await prefs.setInt(kLastInterstitialAt, now().millisecondsSinceEpoch);
    await prefs.setInt(kActionsSince, 0);
  }

  Future<void> recordAppOpenShown() async {
    await prefs.setString(kAppOpenDate, _today);
    await prefs.setInt(kAppOpenToday, appOpenToday + 1);
    await prefs.setInt(kLastAppOpenAt, now().millisecondsSinceEpoch);
  }

  Future<void> recordRewardedShown() => prefs.setInt(kLastRewardedAt, now().millisecondsSinceEpoch);
}
