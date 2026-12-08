import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/remote/remote_config.dart';

/// Why an interstitial is (not) shown; useful in tests and logs.
enum InterstitialVerdict {
  show,
  notEnoughActions,
  tooSoon,
  dailyCapReached,
  sessionGrace,
  installDay,
  justWatchedRewarded,

  /// Caps allow it but no interstitial is loaded right now (never waits).
  noAdLoaded,
}

/// SPEC-APP §7.3. All conditions must hold. Evaluated after the result popup of
/// a spin is closed and the action has already been counted.
InterstitialVerdict interstitialVerdict({
  required InterstitialCaps caps,
  required AdCounters counters,
  required DateTime now,
  required DateTime sessionStart,
}) {
  if (counters.actionsSinceInterstitial < caps.everyNActions) return InterstitialVerdict.notEnoughActions;
  final last = counters.lastInterstitialAt;
  if (last != null && now.difference(last).inSeconds < caps.minIntervalSec) return InterstitialVerdict.tooSoon;
  if (counters.interstitialToday >= caps.maxPerDay) return InterstitialVerdict.dailyCapReached;
  if (now.difference(sessionStart).inSeconds < caps.sessionGraceSec) return InterstitialVerdict.sessionGrace;
  if (caps.skipFirstDay && counters.isInstallDay) return InterstitialVerdict.installDay;
  final rw = counters.lastRewardedAt;
  if (rw != null && now.difference(rw).inSeconds < 60) return InterstitialVerdict.justWatchedRewarded;
  return InterstitialVerdict.show;
}

/// SPEC-APP §7.4: only when enabled remotely, after ≥ 30 s in background, within
/// caps, never in the first session.
bool appOpenAllowed({
  required AppOpenCaps caps,
  required AdCounters counters,
  required DateTime now,
  required Duration backgroundFor,
}) {
  if (backgroundFor < const Duration(seconds: 30)) return false;
  if (caps.skipFirstSession && counters.sessionCount <= 1) return false;
  if (counters.appOpenToday >= caps.maxPerDay) return false;
  final last = counters.lastAppOpenAt;
  if (last != null && now.difference(last).inSeconds < caps.minIntervalSec) return false;
  return true;
}
