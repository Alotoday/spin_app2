import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/ui/palette.dart';

/// Points pill shown in app bars. Tapping opens "Get points" when [onAdd] is set.
class PointsChip extends StatelessWidget {
  final VoidCallback? onAdd;
  const PointsChip({super.key, this.onAdd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: AppServices.I.economy.points,
      builder: (context, points, _) => Semantics(
        label: 'common.points'.tr(args: ['$points']),
        button: onAdd != null,
        child: Material(
          color: scheme.surfaceContainerHighest,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onAdd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.stars_rounded, color: Palette.pointGold, size: 22),
                const SizedBox(width: 6),
                Text('$points', key: const Key('points-value'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                if (onAdd != null) ...[
                  const SizedBox(width: 6),
                  CircleAvatar(radius: 13, backgroundColor: scheme.primary, child: Icon(Icons.add_rounded, size: 18, color: scheme.onPrimary)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 12, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ?trailing,
        ]),
      );
}

Future<bool> confirmDialog(BuildContext context, {required String title, required String body, required String confirm, bool destructive = true}) async {
  final scheme = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok == true;
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
