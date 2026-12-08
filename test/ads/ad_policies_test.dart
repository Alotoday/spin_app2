import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/ads/ad_counters.dart';
import 'package:lucky_round/ads/ad_policies.dart';
import 'package:lucky_round/remote/remote_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late AdCounters counters;
  var clock = DateTime(2026, 12, 20, 9);
  final installDay = DateTime(2026, 12, 18, 9);
  const caps = InterstitialCaps();

  setUp(() async {
    SharedPreferences.setMockInitialValues({AdCounters.kFirstOpenDate: '2026-12-18'});
    prefs = await SharedPreferences.getInstance();
    clock = DateTime(2026, 12, 20, 9);
    counters = AdCounters(prefs, now: () => clock);
  });

  Future<void> actions(int n) async {
    for (var i = 0; i < n; i++) {
      await counters.recordAction();
    }
  }

  InterstitialVerdict verdict({DateTime? sessionStart}) => interstitialVerdict(
        caps: caps,
        counters: counters,
        now: clock,
        sessionStart: sessionStart ?? clock.subtract(const Duration(minutes: 5)),
      );

  group('interstitial caps (defaults 3 actions, 60 s, 10/day, 60 s grace, skip install day)', () {
    test('needs 3 actions', () async {
      await actions(2);
      expect(verdict(), InterstitialVerdict.notEnoughActions);
      await actions(1);
      expect(verdict(), InterstitialVerdict.show);
    });

    test('at least 60 s between interstitials, then action counter restarts', () async {
      await actions(3);
      await counters.recordInterstitialShown();
      expect(counters.actionsSinceInterstitial, 0);
      await actions(3);
      clock = clock.add(const Duration(seconds: 59));
      expect(verdict(), InterstitialVerdict.tooSoon);
      clock = clock.add(const Duration(seconds: 2));
      expect(verdict(), InterstitialVerdict.show);
    });

    test('max 10 per day, reset next day', () async {
      for (var i = 0; i < 10; i++) {
        await counters.recordInterstitialShown();
        clock = clock.add(const Duration(minutes: 2));
      }
      await actions(3);
      expect(verdict(), InterstitialVerdict.dailyCapReached);
      clock = DateTime(2026, 12, 21, 9);
      expect(verdict(), InterstitialVerdict.show);
    });

    test('not in the first 60 s of a session', () async {
      await actions(3);
      expect(verdict(sessionStart: clock.subtract(const Duration(seconds: 30))), InterstitialVerdict.sessionGrace);
    });

    test('not on the install day', () async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      counters = AdCounters(prefs, now: () => clock);
      await counters.startSession();
      await actions(3);
      expect(verdict(), InterstitialVerdict.installDay);
      clock = clock.add(const Duration(days: 1));
      expect(verdict(), InterstitialVerdict.show);
    });

    test('not within 60 s after a rewarded ad', () async {
      await actions(3);
      await counters.recordRewardedShown();
      clock = clock.add(const Duration(seconds: 30));
      expect(verdict(), InterstitialVerdict.justWatchedRewarded);
    });

    test('remote caps override defaults', () async {
      await actions(1);
      final v = interstitialVerdict(
        caps: const InterstitialCaps(everyNActions: 1, sessionGraceSec: 0, skipFirstDay: false),
        counters: counters,
        now: clock,
        sessionStart: clock,
      );
      expect(v, InterstitialVerdict.show);
      expect(installDay.isBefore(clock), isTrue);
    });
  });

  group('app open (off by default; when on: ≥30 s background, caps, not first session)', () {
    bool allowed(Duration bg) => appOpenAllowed(caps: const AppOpenCaps(), counters: counters, now: clock, backgroundFor: bg);

    test('first session is skipped', () async {
      await counters.startSession();
      expect(allowed(const Duration(minutes: 1)), isFalse);
      await counters.startSession();
      expect(allowed(const Duration(minutes: 1)), isTrue);
    });

    test('short background, interval and daily cap', () async {
      await counters.startSession();
      await counters.startSession();
      expect(allowed(const Duration(seconds: 10)), isFalse);
      await counters.recordAppOpenShown();
      clock = clock.add(const Duration(hours: 1));
      expect(allowed(const Duration(minutes: 1)), isFalse, reason: '4 h minimum interval');
      clock = clock.add(const Duration(hours: 4));
      expect(allowed(const Duration(minutes: 1)), isTrue);
    });
  });
}
