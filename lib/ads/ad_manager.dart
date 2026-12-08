import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/ads/ad_ids.dart';
import 'package:lucky_round/ads/ad_policies.dart';
import 'package:lucky_round/ads/ad_session_stats.dart';
import 'package:lucky_round/ads/ad_unit_resolver.dart';
import 'package:lucky_round/ads/consent_gateway.dart';
import 'package:lucky_round/core/clock.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:lucky_round/remote/remote_config.dart';

enum AdState {
  /// Not loaded and not loading (before init, or between attempts).
  idle,
  loading,
  ready,
  showing,

  /// Last load failed. A new attempt happens on the next explicit request.
  failed,

  /// Will not load in this session state: no consent, switched off remotely,
  /// or no unit id.
  disabled,
}

/// Owns every full-screen ad (SPEC-APP §7):
///
/// * UMP consent first; nothing is requested unless `canRequestAds()` is true.
/// * Rewarded: preloaded, shown only on a user tap, reloaded after each show,
///   up to `caps.rewarded.max_per_day` rewards per calendar day (all purposes).
///   The reward is granted only from `onUserEarnedReward`.
/// * Interstitial: only after the result popup of a spin is closed, when every
///   cap in [interstitialVerdict] allows it. Never waits for a load.
/// * App Open: code present, off unless enabled remotely.
class AdManager with WidgetsBindingObserver {
  final AdsConfig Function() adsConfig;
  final EconomyStore economy;
  final AdCounters counters;
  final ConsentProvider consent;
  final Now now;
  final AdSessionStats stats = AdSessionStats();

  final ValueNotifier<AdState> rewardedState = ValueNotifier(AdState.idle);
  final ValueNotifier<AdState> interstitialState = ValueNotifier(AdState.idle);
  final ValueNotifier<AdState> appOpenState = ValueNotifier(AdState.idle);
  final ValueNotifier<bool> canRequestAds = ValueNotifier(false);
  final ValueNotifier<bool> privacyOptionsRequired = ValueNotifier(false);

  /// When this process started (for the interstitial session grace).
  late final DateTime sessionStart;
  bool _initialized = false;
  bool _fullScreenOpen = false;
  DateTime? _backgroundedAt;

  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;
  AppOpenAd? _appOpen;

  /// True once a rewarded load failed in this session (for the "spin anyway"
  /// rule, SPEC-APP §6 step 4). Cleared when a rewarded ad loads again.
  final ValueNotifier<bool> rewardedFailedOnce = ValueNotifier(false);

  AdManager({
    required this.adsConfig,
    required this.economy,
    required this.counters,
    ConsentProvider? consent,
    Now? now,
  })  : consent = consent ?? ConsentGateway.instance,
        now = now ?? DateTime.now {
    sessionStart = this.now();
  }

  AdsConfig get _ads => adsConfig();

  bool get initialized => _initialized;

  /// Consent → initialize SDK → preload. Safe to call more than once.
  Future<void> init() async {
    if (_initialized) return;
    WidgetsBinding.instance.addObserver(this);
    final result = await consent.ensureReady();
    canRequestAds.value = result.canRequestAds;
    privacyOptionsRequired.value = result.privacyOptionsRequired;
    if (!result.canRequestAds) {
      rewardedState.value = AdState.disabled;
      interstitialState.value = AdState.disabled;
      appOpenState.value = AdState.disabled;
      return;
    }
    try {
      await MobileAds.instance.initialize();
    } catch (_) {
      rewardedState.value = AdState.disabled;
      interstitialState.value = AdState.disabled;
      return;
    }
    _initialized = true;
    loadRewarded();
    loadInterstitial();
    loadAppOpen();
  }

  /// Re-evaluate after the remote config changed (e.g. a format switched on/off).
  void onConfigChanged() {
    if (!_initialized) return;
    for (final f in AdFormat.values) {
      final unit = AdUnitResolver.resolve(f, _ads);
      final state = _stateOf(f);
      if (unit == null) {
        state.value = AdState.disabled;
        _dispose(f);
      } else if (state.value == AdState.disabled) {
        state.value = AdState.idle;
      }
    }
    loadRewarded();
    loadInterstitial();
    loadAppOpen();
  }

  ValueNotifier<AdState> _stateOf(AdFormat f) => switch (f) {
        AdFormat.rewarded => rewardedState,
        AdFormat.interstitial => interstitialState,
        AdFormat.appOpen => appOpenState,
      };

  void _dispose(AdFormat f) {
    switch (f) {
      case AdFormat.rewarded:
        _rewarded?.dispose();
        _rewarded = null;
      case AdFormat.interstitial:
        _interstitial?.dispose();
        _interstitial = null;
      case AdFormat.appOpen:
        _appOpen?.dispose();
        _appOpen = null;
    }
  }

  // ================================================================ rewarded

  int get rewardedRemainingToday => economy.rewardedRemaining(_ads.rewardedCaps.maxPerDay);

  /// The format is usable in principle (consent given, switched on, unit known).
  bool get rewardedPossible =>
      canRequestAds.value && AdUnitResolver.resolve(AdFormat.rewarded, _ads) != null;

  bool get rewardedReady => rewardedState.value == AdState.ready && rewardedRemainingToday > 0;

  void loadRewarded() {
    if (!_initialized) return;
    final s = rewardedState.value;
    if (s == AdState.loading || s == AdState.ready || s == AdState.showing) return;
    final unit = AdUnitResolver.resolve(AdFormat.rewarded, _ads);
    if (unit == null) {
      rewardedState.value = AdState.disabled;
      return;
    }
    rewardedState.value = AdState.loading;
    stats.request(AdFormat.rewarded);
    unawaited(RewardedAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          rewardedFailedOnce.value = false;
          rewardedState.value = AdState.ready;
        },
        onAdFailedToLoad: (_) {
          stats.fail(AdFormat.rewarded);
          rewardedFailedOnce.value = true;
          rewardedState.value = AdState.failed;
        },
      ),
    ));
  }

  /// Shows the rewarded ad after an explicit user tap. Completes when the ad is
  /// closed, with true if the reward was earned ([onReward] already awaited).
  Future<bool> showRewarded({required Future<void> Function() onReward}) async {
    final ad = _rewarded;
    if (ad == null || !rewardedReady || _fullScreenOpen) return false;
    _rewarded = null;
    _fullScreenOpen = true;
    rewardedState.value = AdState.showing;
    final done = Completer<bool>();
    var earned = false;
    Future<void>? rewardWork;

    void finish() {
      _fullScreenOpen = false;
      rewardedState.value = AdState.idle;
      loadRewarded();
      if (!done.isCompleted) {
        (rewardWork ?? Future<void>.value()).whenComplete(() => done.complete(earned));
      }
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdShowedFullScreenContent: (_) {
        stats.show(AdFormat.rewarded);
        unawaited(counters.recordRewardedShown());
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        stats.fail(AdFormat.rewarded);
        a.dispose();
        finish();
      },
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        finish();
      },
    );
    try {
      await ad.show(onUserEarnedReward: (_, __) {
        if (earned) return; // never grant twice
        earned = true;
        rewardWork = () async {
          await economy.recordRewardedView();
          try {
            await onReward();
          } catch (_) {
            // A failing reward handler must not break the ad lifecycle.
          }
        }();
      });
    } catch (_) {
      stats.fail(AdFormat.rewarded);
      ad.dispose();
      finish();
    }
    return done.future;
  }

  // ================================================================ interstitial

  void loadInterstitial() {
    if (!_initialized) return;
    final s = interstitialState.value;
    if (s == AdState.loading || s == AdState.ready || s == AdState.showing) return;
    final unit = AdUnitResolver.resolve(AdFormat.interstitial, _ads);
    if (unit == null) {
      interstitialState.value = AdState.disabled;
      return;
    }
    interstitialState.value = AdState.loading;
    stats.request(AdFormat.interstitial);
    unawaited(InterstitialAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          interstitialState.value = AdState.ready;
        },
        onAdFailedToLoad: (_) {
          stats.fail(AdFormat.interstitial);
          interstitialState.value = AdState.failed;
        },
      ),
    ));
  }

  /// Call after the result popup of a spin is closed. Counts the action, then
  /// shows an interstitial only if every cap allows it and one is already loaded.
  /// Returns the verdict (show = an ad was actually shown).
  Future<InterstitialVerdict> onSpinActionCompleted() async {
    await counters.recordAction();
    final verdict = interstitialVerdict(caps: _ads.interstitialCaps, counters: counters, now: now(), sessionStart: sessionStart);
    if (verdict != InterstitialVerdict.show) return verdict;
    final ad = _interstitial;
    if (ad == null || interstitialState.value != AdState.ready || _fullScreenOpen) {
      if (interstitialState.value == AdState.failed || interstitialState.value == AdState.idle) loadInterstitial();
      return InterstitialVerdict.noAdLoaded;
    }
    _interstitial = null;
    _fullScreenOpen = true;
    interstitialState.value = AdState.showing;
    final done = Completer<void>();
    void finish() {
      _fullScreenOpen = false;
      interstitialState.value = AdState.idle;
      loadInterstitial();
      if (!done.isCompleted) done.complete();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdShowedFullScreenContent: (_) => stats.show(AdFormat.interstitial),
      onAdFailedToShowFullScreenContent: (a, _) {
        stats.fail(AdFormat.interstitial);
        a.dispose();
        finish();
      },
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        finish();
      },
    );
    // Count it as shown now: resets the action counter and starts the interval.
    await counters.recordInterstitialShown();
    try {
      await ad.show();
    } catch (_) {
      stats.fail(AdFormat.interstitial);
      finish();
    }
    return InterstitialVerdict.show;
  }

  // ================================================================ app open

  void loadAppOpen() {
    if (!_initialized) return;
    final s = appOpenState.value;
    if (s == AdState.loading || s == AdState.ready || s == AdState.showing) return;
    final unit = AdUnitResolver.resolve(AdFormat.appOpen, _ads);
    if (unit == null) {
      appOpenState.value = AdState.disabled;
      return;
    }
    appOpenState.value = AdState.loading;
    stats.request(AdFormat.appOpen);
    unawaited(AppOpenAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen = ad;
          appOpenState.value = AdState.ready;
        },
        onAdFailedToLoad: (_) {
          stats.fail(AdFormat.appOpen);
          appOpenState.value = AdState.failed;
        },
      ),
    ));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _backgroundedAt;
      _backgroundedAt = null;
      if (since != null) unawaited(maybeShowAppOpen(now().difference(since)));
    }
  }

  Future<bool> maybeShowAppOpen(Duration backgroundFor) async {
    final ad = _appOpen;
    if (ad == null || _fullScreenOpen || appOpenState.value != AdState.ready) {
      loadAppOpen();
      return false;
    }
    if (!appOpenAllowed(caps: _ads.appOpenCaps, counters: counters, now: now(), backgroundFor: backgroundFor)) return false;
    _appOpen = null;
    _fullScreenOpen = true;
    appOpenState.value = AdState.showing;
    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdShowedFullScreenContent: (_) {
        stats.show(AdFormat.appOpen);
        unawaited(counters.recordAppOpenShown());
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        stats.fail(AdFormat.appOpen);
        a.dispose();
        _fullScreenOpen = false;
        appOpenState.value = AdState.idle;
        loadAppOpen();
      },
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _fullScreenOpen = false;
        appOpenState.value = AdState.idle;
        loadAppOpen();
      },
    );
    await ad.show();
    return true;
  }

  // ================================================================ privacy

  Future<void> showPrivacyOptions() async {
    await consent.showPrivacyOptionsForm();
  }
}
