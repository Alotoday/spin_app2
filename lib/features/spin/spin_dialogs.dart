import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/ads/ad_manager.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/features/rewards/reward_flows.dart';
import 'package:lucky_round/features/share/share_result.dart';
import 'package:lucky_round/features/spin/confetti.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

enum ResultAction { again, remove, close }

class SpinOutcome {
  final SpinMode mode;
  final List<String> results;
  final List<List<String>>? teams;
  final bool lastOne;
  const SpinOutcome({required this.mode, required this.results, this.teams, this.lastOne = false});
}

/// Result popup with confetti (SPEC-APP §3.4). Share stays inside the popup.
Future<ResultAction> showResultDialog(BuildContext context, {required String wheelName, required SpinOutcome outcome}) async {
  final action = await showGeneralDialog<ResultAction>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'result',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (ctx, _, __) => _ResultDialog(wheelName: wheelName, outcome: outcome),
    transitionBuilder: (ctx, a, _, child) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
  );
  return action ?? ResultAction.close;
}

class _ResultDialog extends StatefulWidget {
  final String wheelName;
  final SpinOutcome outcome;
  const _ResultDialog({required this.wheelName, required this.outcome});

  @override
  State<_ResultDialog> createState() => _ResultDialogState();
}

class _ResultDialogState extends State<_ResultDialog> {
  bool _sharing = false;

  String get _headline {
    final o = widget.outcome;
    if (o.lastOne) return 'result.last_one'.tr();
    if (o.mode == SpinMode.multi) return 'result.picked'.tr(args: ['${o.results.length}']);
    if (o.mode == SpinMode.teams) return 'spin.modes.teams'.tr();
    return 'result.title'.tr();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.outcome;
    final theme = Theme.of(context);
    return Stack(children: [
      Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Material(
            borderRadius: BorderRadius.circular(28),
            color: theme.colorScheme.surface,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 420, maxHeight: MediaQuery.of(context).size.height * 0.8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(widget.wheelName, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text(_headline, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  const SizedBox(height: 12),
                  Flexible(child: SingleChildScrollView(child: _body(theme))),
                  const SizedBox(height: 16),
                  Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                    if (!o.lastOne)
                      FilledButton.icon(onPressed: () => Navigator.pop(context, ResultAction.again), icon: const Icon(Icons.refresh_rounded), label: Text('result.again'.tr())),
                    if (o.mode == SpinMode.normal && !o.lastOne)
                      OutlinedButton.icon(onPressed: () => Navigator.pop(context, ResultAction.remove), icon: const Icon(Icons.remove_circle_outline_rounded), label: Text('result.remove'.tr())),
                    OutlinedButton.icon(
                      onPressed: _sharing ? null : _share,
                      icon: _sharing ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.ios_share_rounded),
                      label: Text('result.share'.tr()),
                    ),
                    TextButton(key: const Key('result-close'), onPressed: () => Navigator.pop(context, ResultAction.close), child: Text('result.close'.tr())),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
      const Positioned.fill(child: Confetti()),
    ]);
  }

  Widget _body(ThemeData theme) {
    final o = widget.outcome;
    final teams = o.teams;
    if (teams != null) {
      return Column(children: [
        for (var i = 0; i < teams.length; i++)
          Card(
            color: Palette.itemColor(i).withValues(alpha: 0.15),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: Palette.itemColor(i), child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              title: Text('result.team'.tr(args: ['${i + 1}']), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(teams[i].join(', ')),
            ),
          ),
      ]);
    }
    if (o.results.length == 1) {
      return Text(o.results.first, key: const Key('result-text'), textAlign: TextAlign.center, style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900));
    }
    return Column(children: [
      for (var i = 0; i < o.results.length; i++)
        ListTile(
          dense: true,
          leading: CircleAvatar(radius: 14, backgroundColor: Palette.itemColor(i), child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12))),
          title: Text(o.results[i], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        ),
    ]);
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    await ShareCard.share(ShareContent(wheelName: widget.wheelName, headline: _headline, results: widget.outcome.results, teams: widget.outcome.teams));
    if (mounted) setState(() => _sharing = false);
  }
}

enum OutOfPointsChoice { gotPoints, spinFree, cancel }

/// "You're out of points" (SPEC-APP §3.9): watch ad (+3) if available and
/// loaded, claim today's free points if unclaimed, and "Spin anyway" when the
/// rewarded cap is used up or the ad failed to load.
Future<OutOfPointsChoice> showOutOfPointsDialog(BuildContext context) async {
  final choice = await showDialog<OutOfPointsChoice>(
    context: context,
    builder: (ctx) => const _OutOfPointsDialog(),
  );
  return choice ?? OutOfPointsChoice.cancel;
}

class _OutOfPointsDialog extends StatelessWidget {
  const _OutOfPointsDialog();

  @override
  Widget build(BuildContext context) {
    final s = AppServices.I;
    final rules = s.rules;
    return AnimatedBuilder(
      animation: Listenable.merge([s.ads.rewardedState, s.ads.rewardedFailedOnce, s.economy.revision]),
      builder: (context, _) {
        final ads = s.ads;
        final remaining = ads.rewardedRemainingToday;
        final exhausted = !ads.rewardedPossible || remaining <= 0;
        final failed = ads.rewardedFailedOnce.value || ads.rewardedState.value == AdState.failed;
        final canClaim = s.economy.canClaimDaily;
        return AlertDialog(
          icon: const Icon(Icons.stars_rounded, color: Palette.pointGold, size: 40),
          title: Text('oop.title'.tr(), textAlign: TextAlign.center),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('oop.body'.tr(args: ['${rules.spinCost}']), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (canClaim)
              FilledButton.tonalIcon(
                key: const Key('oop-claim'),
                onPressed: () async {
                  await s.economy.claimDaily(rules.dailyFreePoints);
                  if (context.mounted) Navigator.pop(context, OutOfPointsChoice.gotPoints);
                },
                icon: const Icon(Icons.card_giftcard_rounded),
                label: Text('oop.claim'.tr(args: ['${rules.dailyFreePoints}'])),
              ),
            if (canClaim) const SizedBox(height: 8),
            if (!exhausted && !failed)
              FilledButton.icon(
                key: const Key('oop-watch'),
                onPressed: ads.rewardedReady
                    ? () async {
                        final ok = await watchAdForPoints(context);
                        if (ok && context.mounted) Navigator.pop(context, OutOfPointsChoice.gotPoints);
                      }
                    : null,
                icon: ads.rewardedReady ? const Icon(Icons.play_circle_fill_rounded) : const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                label: Text(ads.rewardedReady ? 'oop.watch'.tr(args: ['${rules.rewardPoints}']) : 'oop.loading'.tr()),
              ),
            if (exhausted || failed) ...[
              Text(failed && !exhausted ? 'oop.ad_failed'.tr() : 'oop.exhausted'.tr(), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('oop-spin-anyway'),
                onPressed: () => Navigator.pop(context, OutOfPointsChoice.spinFree),
                icon: const Icon(Icons.casino_rounded),
                label: Text('oop.spin_anyway'.tr()),
              ),
            ],
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(context, OutOfPointsChoice.cancel), child: Text('common.close'.tr()))],
        );
      },
    );
  }
}

/// Convenience for screens: a small "toast" when an action is not possible.
void notPossible(BuildContext context, String key) => toast(context, key.tr());
