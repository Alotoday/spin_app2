import 'package:flutter/foundation.dart';
import 'package:lucky_round/core/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Points, daily free claim, rewarded views per day and permanent unlocks.
///
/// Points live under the legacy key `USER_POINT` so users updating from the
/// store version keep their balance without any copy step. Points never go
/// below zero and cannot be bought or exchanged (SPEC-APP §6).
class EconomyStore {
  static const kPoints = 'USER_POINT';
  static const kLastDailyClaim = 'eco_last_daily_claim';
  static const kRewardedCount = 'eco_rewarded_count';
  static const kRewardedDate = 'eco_rewarded_date';
  static const kSkins = 'eco_unlocked_skins';
  static const kExtraSlots = 'eco_extra_wheel_slots';

  final SharedPreferences prefs;
  final Now now;
  late final ValueNotifier<int> points = ValueNotifier(prefs.getInt(kPoints) ?? 0);

  /// Bumped on any change that affects "free today"/rewarded counters/unlocks.
  final ValueNotifier<int> revision = ValueNotifier(0);

  EconomyStore(this.prefs, {Now? now}) : now = now ?? DateTime.now;

  String get _today => dayKey(now());

  bool get hasPointsKey => prefs.containsKey(kPoints);

  Future<void> setPoints(int value) async {
    final v = value < 0 ? 0 : value;
    await prefs.setInt(kPoints, v);
    points.value = v;
  }

  Future<void> addPoints(int delta) => setPoints(points.value + delta);

  /// Deducts [cost] if affordable. Returns false (and changes nothing) otherwise.
  Future<bool> spend(int cost) async {
    if (cost <= 0) return true;
    if (points.value < cost) return false;
    await setPoints(points.value - cost);
    return true;
  }

  // ---------------------------------------------------------------- daily free
  bool get canClaimDaily => prefs.getString(kLastDailyClaim) != _today;

  /// Adds [amount] once per calendar day. Returns the amount added (0 if already claimed).
  Future<int> claimDaily(int amount) async {
    if (!canClaimDaily) return 0;
    await prefs.setString(kLastDailyClaim, _today);
    await addPoints(amount);
    revision.value++;
    return amount;
  }

  // ---------------------------------------------------------------- rewarded
  int get rewardedToday => prefs.getString(kRewardedDate) == _today ? (prefs.getInt(kRewardedCount) ?? 0) : 0;

  int rewardedRemaining(int maxPerDay) {
    final left = maxPerDay - rewardedToday;
    return left < 0 ? 0 : left;
  }

  /// Called from onUserEarnedReward only. Counts every rewarded purpose together.
  Future<void> recordRewardedView() async {
    final count = rewardedToday + 1;
    await prefs.setString(kRewardedDate, _today);
    await prefs.setInt(kRewardedCount, count);
    revision.value++;
  }

  // ---------------------------------------------------------------- unlocks
  Set<String> get unlockedSkins => (prefs.getStringList(kSkins) ?? const []).toSet();

  Future<void> unlockSkin(String skinId) async {
    final s = unlockedSkins..add(skinId);
    await prefs.setStringList(kSkins, s.toList()..sort());
    revision.value++;
  }

  int get extraWheelSlots => prefs.getInt(kExtraSlots) ?? 0;

  Future<void> addWheelSlot() async {
    await prefs.setInt(kExtraSlots, extraWheelSlots + 1);
    revision.value++;
  }
}
