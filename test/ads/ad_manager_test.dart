import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/ads/ad_ids.dart';
import 'package:lucky_round/ads/ad_manager.dart';
import 'package:lucky_round/ads/ad_policies.dart';
import 'package:lucky_round/ads/consent_gateway.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_gma_platform.dart';

class FakeConsent implements ConsentProvider {
  final bool can;
  int privacyFormShown = 0;
  FakeConsent(this.can);
  @override
  Future<ConsentResult> ensureReady() async => ConsentResult(canRequestAds: can, privacyOptionsRequired: can, errorMessage: null);
  @override
  Future<String?> showPrivacyOptionsForm() async {
    privacyFormShown++;
    return null;
  }
}

const rw = 'loadRewardedAd';
const it = 'loadInterstitialAd';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeGmaPlatform platform;
  late SharedPreferences prefs;
  late EconomyStore economy;
  late AdCounters counters;
  var clock = DateTime(2026, 12, 20, 9);
  var ads = const AdsConfig();

  setUp(() async {
    SharedPreferences.setMockInitialValues({AdCounters.kFirstOpenDate: '2026-12-01'});
    prefs = await SharedPreferences.getInstance();
    clock = DateTime(2026, 12, 20, 9);
    ads = const AdsConfig();
    economy = EconomyStore(prefs, now: () => clock);
    counters = AdCounters(prefs, now: () => clock);
    platform = FakeGmaPlatform()..install();
    AdIds.useTestIds = true;
  });

  tearDown(() => platform.uninstall());

  AdManager manager({bool consent = true}) =>
      AdManager(adsConfig: () => ads, economy: economy, counters: counters, consent: FakeConsent(consent), now: () => clock);

  test('no consent → nothing initialized or requested; spins still possible', () async {
    final m = manager(consent: false);
    await m.init();
    expect(platform.countOf('MobileAds#initialize'), 0);
    expect(platform.countOf(rw) + platform.countOf(it), 0);
    expect(m.rewardedState.value, AdState.disabled);
    expect(m.rewardedPossible, isFalse);
  });

  test('consent → initialize once, preload rewarded + interstitial with Google test ids in debug', () async {
    final m = manager();
    await m.init();
    await m.init();
    expect(platform.countOf('MobileAds#initialize'), 1);
    expect(platform.countOf(rw), 1);
    expect(platform.countOf(it), 1);
    expect(platform.countOf('loadAppOpenAd'), 0, reason: 'app open is off by default');
    expect(platform.requestedUnits, containsAll([AdIds.googleTestAndroid[AdFormat.rewarded], AdIds.googleTestAndroid[AdFormat.interstitial]]));
    expect(m.stats.requests(AdFormat.rewarded), 1);
  });

  test('rewarded: reward granted once in onUserEarnedReward, ad reloaded, many views per session', () async {
    final m = manager();
    await m.init();
    await platform.emitAdLoaded(load: rw);
    expect(m.rewardedReady, isTrue);

    var rewards = 0;
    for (var round = 1; round <= 3; round++) {
      final future = m.showRewarded(onReward: () async => rewards++);
      await Future<void>.delayed(Duration.zero);
      expect(m.rewardedState.value, AdState.showing);
      // A second tap while showing is ignored.
      expect(await m.showRewarded(onReward: () async => rewards += 100), isFalse);
      await platform.emitAdShowed(load: rw);
      await platform.emitUserEarnedReward(load: rw);
      await platform.emitUserEarnedReward(load: rw); // duplicate callback
      await platform.emitAdDismissed(load: rw);
      expect(await future, isTrue);
      expect(rewards, round);
      expect(economy.rewardedToday, round);
      expect(platform.countOf(rw), round + 1, reason: 'reloaded right after each show');
      await platform.emitAdLoaded(load: rw);
    }
    expect(m.stats.shows(AdFormat.rewarded), 3);
  });

  test('rewarded: closing before the reward grants nothing', () async {
    final m = manager();
    await m.init();
    await platform.emitAdLoaded(load: rw);
    var rewards = 0;
    final future = m.showRewarded(onReward: () async => rewards++);
    await platform.emitAdDismissed(load: rw);
    expect(await future, isFalse);
    expect(rewards, 0);
    expect(economy.rewardedToday, 0);
  });

  test('rewarded: daily cap (all purposes together) blocks showing', () async {
    ads = const AdsConfig(rewardedCaps: RewardedCaps(maxPerDay: 2));
    final m = manager();
    await m.init();
    await economy.recordRewardedView();
    await economy.recordRewardedView();
    await platform.emitAdLoaded(load: rw);
    expect(m.rewardedRemainingToday, 0);
    expect(m.rewardedReady, isFalse);
    expect(await m.showRewarded(onReward: () async {}), isFalse);
    expect(platform.countOf('showAdWithoutView'), 0);
  });

  test('rewarded: load failure is remembered for the "spin anyway" rule', () async {
    final m = manager();
    await m.init();
    await platform.emitAdFailedToLoad(load: rw);
    expect(m.rewardedState.value, AdState.failed);
    expect(m.rewardedFailedOnce.value, isTrue);
    expect(m.stats.fails(AdFormat.rewarded), 1);
    m.loadRewarded();
    await platform.emitAdLoaded(load: rw);
    expect(m.rewardedFailedOnce.value, isFalse);
  });

  test('remote switch off: master or format disables loading', () async {
    ads = const AdsConfig(masterEnabled: false);
    final m = manager();
    await m.init();
    expect(platform.countOf(rw) + platform.countOf(it), 0);
    expect(m.rewardedPossible, isFalse);
    ads = const AdsConfig(interstitial: AdFormatConfig(enabled: false));
    m.onConfigChanged();
    expect(platform.countOf(rw), 1);
    expect(platform.countOf(it), 0);
  });

  test('interstitial: only after enough spin actions and outside the session grace', () async {
    final m = manager();
    await m.init();
    await platform.emitAdLoaded(load: it);
    expect(await m.onSpinActionCompleted(), InterstitialVerdict.notEnoughActions);
    expect(await m.onSpinActionCompleted(), InterstitialVerdict.notEnoughActions);
    expect(await m.onSpinActionCompleted(), InterstitialVerdict.sessionGrace, reason: 'session just started');
    clock = clock.add(const Duration(minutes: 2));
    expect(await m.onSpinActionCompleted(), InterstitialVerdict.show);
    await platform.emitAdShowed(load: it);
    await platform.emitAdDismissed(load: it);
    expect(counters.actionsSinceInterstitial, 0);
    expect(counters.interstitialToday, 1);
    expect(platform.countOf(it), 2, reason: 'next one preloaded');
    expect(await m.onSpinActionCompleted(), InterstitialVerdict.notEnoughActions);
  });

  test('interstitial: never waits for a load', () async {
    final m = manager();
    await m.init();
    clock = clock.add(const Duration(minutes: 2));
    for (var i = 0; i < 2; i++) {
      await m.onSpinActionCompleted();
    }
    expect(await m.onSpinActionCompleted(), InterstitialVerdict.noAdLoaded);
    expect(platform.countOf('showAdWithoutView'), 0);
  });

  test('privacy options form is reachable', () async {
    final consent = FakeConsent(true);
    final m = AdManager(adsConfig: () => ads, economy: economy, counters: counters, consent: consent, now: () => clock);
    await m.init();
    expect(m.privacyOptionsRequired.value, isTrue);
    await m.showPrivacyOptions();
    expect(consent.privacyFormShown, 1);
  });
}
