import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/economy/economy_store.dart';
import 'package:lucky_round/economy/spin_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  var clock = DateTime(2026, 12, 20, 9);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = DateTime(2026, 12, 20, 9);
  });

  EconomyStore store() => EconomyStore(prefs, now: () => clock);

  test('points use the legacy USER_POINT key and never go negative', () async {
    SharedPreferences.setMockInitialValues({'USER_POINT': 7});
    prefs = await SharedPreferences.getInstance();
    final e = store();
    expect(e.points.value, 7);
    expect(await e.spend(5), isTrue);
    expect(e.points.value, 2);
    expect(await e.spend(3), isFalse, reason: 'not enough points: nothing deducted');
    expect(e.points.value, 2);
    await e.setPoints(-10);
    expect(e.points.value, 0);
    expect(prefs.getInt('USER_POINT'), 0);
  });

  test('daily free points once per calendar day', () async {
    final e = store();
    expect(e.canClaimDaily, isTrue);
    expect(await e.claimDaily(5), 5);
    expect(await e.claimDaily(5), 0);
    expect(e.points.value, 5);
    clock = DateTime(2026, 12, 20, 23, 59);
    expect(e.canClaimDaily, isFalse);
    clock = DateTime(2026, 12, 21, 0, 1);
    expect(e.canClaimDaily, isTrue);
    expect(await e.claimDaily(5), 5);
    expect(e.points.value, 10);
  });

  test('rewarded views counted per day across all purposes', () async {
    final e = store();
    for (var i = 0; i < 3; i++) {
      await e.recordRewardedView();
    }
    expect(e.rewardedToday, 3);
    expect(e.rewardedRemaining(20), 17);
    expect(e.rewardedRemaining(2), 0);
    clock = clock.add(const Duration(days: 1));
    expect(e.rewardedToday, 0, reason: 'new day resets the counter');
  });

  test('skins and extra wheel slots are permanent', () async {
    final e = store();
    await e.unlockSkin('neon');
    await e.unlockSkin('neon');
    await e.addWheelSlot();
    final e2 = store();
    expect(e2.unlockedSkins, {'neon'});
    expect(e2.extraWheelSlots, 1);
  });

  group('decideSpin (SPEC-APP §6)', () {
    test('enough points → paid', () {
      expect(decideSpin(points: 1, cost: 1, rewardedRemainingToday: 20, rewardedPossible: true, canClaimDaily: false), SpinGate.paid);
    });
    test('no points, ads available → out-of-points dialog', () {
      expect(decideSpin(points: 0, cost: 1, rewardedRemainingToday: 20, rewardedPossible: true, canClaimDaily: false), SpinGate.needPoints);
    });
    test('no points but daily gift unclaimed → dialog even without ads', () {
      expect(decideSpin(points: 0, cost: 1, rewardedRemainingToday: 0, rewardedPossible: false, canClaimDaily: true), SpinGate.needPoints);
    });
    test('no points and rewarded cap reached → free spin', () {
      expect(decideSpin(points: 0, cost: 1, rewardedRemainingToday: 0, rewardedPossible: true, canClaimDaily: false), SpinGate.free);
    });
    test('no points and ads off / no consent → free spin', () {
      expect(decideSpin(points: 0, cost: 1, rewardedRemainingToday: 20, rewardedPossible: false, canClaimDaily: false), SpinGate.free);
    });
    test('no points and the rewarded ad failed once → free spin', () {
      expect(decideSpin(points: 0, cost: 1, rewardedRemainingToday: 20, rewardedPossible: true, canClaimDaily: false, rewardedFailedOnce: true), SpinGate.free);
    });
    test('spin cost 0 is always paid', () {
      expect(decideSpin(points: 0, cost: 0, rewardedRemainingToday: 0, rewardedPossible: false, canClaimDaily: false), SpinGate.paid);
    });
  });
}
