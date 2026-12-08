import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/ads/ad_manager.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/features/rewards/reward_flows.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

/// Get points (SPEC-APP §3.7): free daily points + rewarded "+3" with a daily cap.
class EarnScreen extends StatefulWidget {
  const EarnScreen({super.key});

  @override
  State<EarnScreen> createState() => _EarnScreenState();
}

class _EarnScreenState extends State<EarnScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AppServices.I.ads.loadRewarded(); // preload before the user taps
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.I;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('earn.title'.tr())),
      body: AnimatedBuilder(
        animation: Listenable.merge([s.economy.points, s.economy.revision, s.ads.rewardedState, s.config.current]),
        builder: (context, _) {
          final rules = s.rules;
          final max = s.config.value.ads.rewardedCaps.maxPerDay;
          final left = s.ads.rewardedRemainingToday;
          final state = s.ads.rewardedState.value;
          final exhausted = left <= 0;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: Palette.brand,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(children: [
                  const Icon(Icons.stars_rounded, color: Palette.pointGold, size: 48),
                  const SizedBox(width: 14),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('earn.balance'.tr(), style: const TextStyle(color: Colors.white70)),
                    Text('${s.economy.points.value}', key: const Key('earn-balance'), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            _card(
              theme,
              icon: Icons.card_giftcard_rounded,
              color: const Color(0xFF26A69A),
              title: 'earn.daily_title'.tr(),
              subtitle: s.economy.canClaimDaily ? 'earn.daily_body'.tr(args: ['${rules.dailyFreePoints}']) : 'earn.daily_claimed'.tr(),
              action: FilledButton(
                key: const Key('earn-claim'),
                onPressed: s.economy.canClaimDaily
                    ? () async {
                        final got = await s.economy.claimDaily(rules.dailyFreePoints);
                        if (got > 0 && context.mounted) toast(context, 'earn.got'.tr(args: ['$got']));
                      }
                    : null,
                child: Text('earn.daily_claim'.tr()),
              ),
            ),
            const SizedBox(height: 12),
            _card(
              theme,
              icon: Icons.play_circle_fill_rounded,
              color: const Color(0xFFEF5350),
              title: 'earn.ad_title'.tr(args: ['${rules.rewardPoints}']),
              subtitle: exhausted ? 'earn.ad_exhausted'.tr() : 'earn.ad_left'.tr(args: ['$left', '$max']),
              action: FilledButton(
                key: const Key('earn-watch'),
                onPressed: !exhausted && s.ads.rewardedReady && !_busy
                    ? () async {
                        setState(() => _busy = true);
                        await watchAdForPoints(context);
                        if (mounted) setState(() => _busy = false);
                      }
                    : null,
                child: Text(switch (state) {
                  _ when exhausted => 'earn.ad_watch'.tr(),
                  AdState.ready => 'earn.ad_watch'.tr(),
                  AdState.loading || AdState.idle || AdState.showing => 'earn.ad_loading'.tr(),
                  _ => 'earn.ad_unavailable'.tr(),
                }),
              ),
            ),
            if (exhausted || state == AdState.disabled || state == AdState.failed) ...[
              const SizedBox(height: 12),
              Text('earn.exhausted_note'.tr(), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 20),
            Text('earn.note'.tr(), textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]);
        },
      ),
    );
  }

  Widget _card(ThemeData theme, {required IconData icon, required Color color, required String title, required String subtitle, required Widget action}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          CircleAvatar(radius: 26, backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color, size: 30)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(subtitle, style: theme.textTheme.bodySmall),
            ]),
          ),
          const SizedBox(width: 8),
          action,
        ]),
      ),
    );
  }
}
