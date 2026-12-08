/// What happens when the user presses SPIN (SPEC-APP §6). Pure, so every branch
/// is unit tested.
enum SpinGate {
  /// Enough points: deduct the cost and spin.
  paid,

  /// Not enough points: show the "out of points" dialog (watch ad / free today).
  needPoints,

  /// Not enough points and no way to earn more right now (rewarded cap reached,
  /// ads off remotely, no ad consent, or the ad already failed once): spin for
  /// free. Users are never stuck.
  free,
}

SpinGate decideSpin({
  required int points,
  required int cost,
  required int rewardedRemainingToday,
  required bool rewardedPossible,
  required bool canClaimDaily,
  bool rewardedFailedOnce = false,
}) {
  if (points >= cost) return SpinGate.paid;
  if (canClaimDaily) return SpinGate.needPoints;
  if (!rewardedPossible || rewardedRemainingToday <= 0 || rewardedFailedOnce) return SpinGate.free;
  return SpinGate.needPoints;
}
