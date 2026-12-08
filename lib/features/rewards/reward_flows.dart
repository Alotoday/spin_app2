import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/ads/ad_manager.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

/// Shows a rewarded ad after an explicit tap and runs [onReward] only from
/// onUserEarnedReward. Returns true when the reward was granted.
Future<bool> watchRewarded(BuildContext context, {required Future<void> Function() onReward}) async {
  final ads = AppServices.I.ads;
  if (!ads.rewardedReady) {
    ads.loadRewarded();
    toast(context, 'unlock.not_ready'.tr());
    return false;
  }
  final earned = await ads.showRewarded(onReward: onReward);
  if (!earned && context.mounted) toast(context, 'unlock.no_reward'.tr());
  return earned;
}

/// "+3 points" rewarded flow used by the Earn screen and the out-of-points dialog.
Future<bool> watchAdForPoints(BuildContext context) async {
  final reward = AppServices.I.rules.rewardPoints;
  final ok = await watchRewarded(context, onReward: () => AppServices.I.economy.addPoints(reward));
  if (ok && context.mounted) toast(context, 'earn.got'.tr(args: ['$reward']));
  return ok;
}

/// Dialog offering a rewarded ad for a clear, named reward (skin / wheel slot).
Future<bool> rewardOfferDialog(
  BuildContext context, {
  required String title,
  required String body,
  required IconData icon,
  Widget? preview,
  required Future<void> Function() onReward,
}) async {
  final watch = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(icon, color: Palette.pointGold, size: 36),
      title: Text(title, textAlign: TextAlign.center),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (preview != null) ...[preview, const SizedBox(height: 12)],
        Text(body, textAlign: TextAlign.center),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
        ValueListenableBuilder(
          valueListenable: AppServices.I.ads.rewardedState,
          builder: (_, __, ___) {
            final ads = AppServices.I.ads;
            final ready = ads.rewardedReady;
            // No consent / switched off / daily cap reached: say so instead of spinning forever.
            if (!ads.rewardedPossible || ads.rewardedRemainingToday <= 0 || ads.rewardedState.value == AdState.failed) {
              return FilledButton(onPressed: null, child: Text('earn.ad_unavailable'.tr()));
            }
            return FilledButton.icon(
              onPressed: ready ? () => Navigator.pop(ctx, true) : null,
              icon: ready ? const Icon(Icons.play_circle_fill_rounded) : const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              label: Text('unlock.watch'.tr()),
            );
          },
        ),
      ],
    ),
  );
  if (watch != true || !context.mounted) return false;
  return watchRewarded(context, onReward: onReward);
}
