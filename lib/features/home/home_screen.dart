import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/core/locale_util.dart';
import 'package:lucky_round/data/builtin_themes.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/features/earn/earn_screen.dart';
import 'package:lucky_round/features/editor/wheel_editor_screen.dart';
import 'package:lucky_round/features/spin/spin_screen.dart';
import 'package:lucky_round/features/spin/wheel_view.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

Future<void> openWheel(BuildContext context, Wheel wheel) {
  // A floating toast from Home would sit over the SPIN button.
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => SpinScreen(wheel: wheel)));
}

/// Home (SPEC-APP §3.3). No ads on this screen.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<List<BuiltInTheme>>? _themes;
  String? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = currentLang(context);
    if (lang != _lang) {
      _lang = lang;
      _themes = BuiltInThemes.load(lang);
    }
  }

  void _openEarn() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EarnScreen()));

  Future<void> _openTheme(BuiltInTheme t) async {
    if (t.wheels.length == 1) return openWheel(context, t.wheels.first);
    final w = await showModalBottomSheet<Wheel>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('home.pick_wheel'.tr(), style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final w in t.wheels)
            ListTile(
              leading: CircleAvatar(backgroundColor: t.color, child: Icon(t.icon, color: Colors.white)),
              title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('home.items_count'.tr(args: ['${w.items.length}'])),
              onTap: () => Navigator.pop(ctx, w),
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (w != null && mounted) await openWheel(context, w);
  }

  Future<void> _wheelActions(Wheel w) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_rounded), title: Text('home.edit'.tr()), onTap: () => Navigator.pop(ctx, 'edit')),
          ListTile(leading: const Icon(Icons.copy_rounded), title: Text('home.duplicate'.tr()), onTap: () => Navigator.pop(ctx, 'dup')),
          ListTile(leading: const Icon(Icons.delete_outline_rounded), title: Text('common.delete'.tr()), onTap: () => Navigator.pop(ctx, 'del')),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WheelEditorScreen(initial: w)));
      case 'dup':
        await createWheelFlow(context, template: w);
      case 'del':
        if (await confirmDialog(context, title: 'delete.wheel_title'.tr(), body: 'delete.wheel_body'.tr(args: [w.name]), confirm: 'delete.confirm'.tr())) {
          await AppServices.I.wheels.delete(w.id);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.I;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/logo.png', width: 32, height: 32)),
          const SizedBox(width: 10),
          Flexible(child: Text('app.name'.tr(), overflow: TextOverflow.ellipsis)),
        ]),
        actions: [Padding(padding: const EdgeInsets.only(right: 12), child: PointsChip(onAdd: _openEarn))],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('fab-create'),
        onPressed: () => createWheelFlow(context),
        icon: const Icon(Icons.add_rounded),
        label: Text('home.create'.tr()),
      ),
      body: FutureBuilder<List<BuiltInTheme>>(
        future: _themes,
        builder: (context, snap) {
          final themes = snap.data ?? const <BuiltInTheme>[];
          return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
            AnimatedBuilder(
              animation: s.economy.revision,
              builder: (_, __) => s.economy.canClaimDaily ? _dailyBanner(theme) : const SizedBox.shrink(),
            ),
            SectionTitle('home.themes'.tr()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width > 600 ? 3 : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: [for (final t in themes) _ThemeTile(theme: t, onTap: () => _openTheme(t))],
              ),
            ),
            SectionTitle('home.my_wheels'.tr()),
            SizedBox(
              height: 150,
              child: ValueListenableBuilder<List<Wheel>>(
                valueListenable: s.wheels.wheels,
                builder: (_, wheels, __) => ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _CreateTile(onTap: () => createWheelFlow(context)),
                    for (final w in wheels.reversed) _WheelTile(wheel: w, onTap: () => openWheel(context, w), onLongPress: () => _wheelActions(w)),
                  ],
                ),
              ),
            ),
            ValueListenableBuilder<List<Wheel>>(
              valueListenable: s.wheels.wheels,
              builder: (_, wheels, __) => wheels.isEmpty
                  ? Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: Text('home.empty_my'.tr(), style: theme.textTheme.bodySmall))
                  : const SizedBox.shrink(),
            ),
            ValueListenableBuilder<List<String>>(
              valueListenable: s.wheels.recent,
              builder: (_, ids, __) {
                final recent = [
                  for (final id in ids) ?(id.startsWith('builtin:') ? BuiltInThemes.findWheel(themes, id) : s.wheels.byId(id)),
                ];
                if (recent.isEmpty) return const SizedBox.shrink();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SectionTitle('home.recent'.tr()),
                  for (final w in recent)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      leading: SizedBox(width: 40, height: 44, child: WheelView(items: w.items, angle: 0, skin: WheelSkin.byId(w.skinId), size: 40)),
                      title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('home.items_count'.tr(args: ['${w.items.length}'])),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => openWheel(context, w),
                    ),
                ]);
              },
            ),
          ]);
        },
      ),
    );
  }

  Widget _dailyBanner(ThemeData theme) {
    final s = AppServices.I;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        color: const Color(0xFFFFF3CD),
        child: ListTile(
          leading: const Icon(Icons.card_giftcard_rounded, color: Color(0xFFB26A00)),
          title: Text('home.daily_banner'.tr(args: ['${s.rules.dailyFreePoints}']), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF5D4000))),
          trailing: FilledButton(
            key: const Key('home-claim'),
            onPressed: () async {
              final got = await s.economy.claimDaily(s.rules.dailyFreePoints);
              if (got > 0 && mounted) toast(context, 'earn.got'.tr(args: ['$got']));
            },
            child: Text('home.daily_claim'.tr()),
          ),
        ),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  final BuiltInTheme theme;
  final VoidCallback onTap;
  const _ThemeTile({required this.theme, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: theme.color,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(backgroundColor: Colors.white24, child: Icon(theme.icon, color: Colors.white)),
            const Spacer(),
            Text(theme.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(theme.subtitle, style: const TextStyle(color: Colors.white70, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }
}

class _WheelTile extends StatelessWidget {
  final Wheel wheel;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _WheelTile({required this.wheel, required this.onTap, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            width: 120,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                WheelView(items: wheel.items, angle: 0, skin: WheelSkin.byId(wheel.skinId), size: 80),
                const SizedBox(height: 4),
                Text(wheel.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateTile extends StatelessWidget {
  final VoidCallback onTap;
  const _CreateTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 120,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: scheme.primary, width: 2)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_circle_rounded, size: 40, color: scheme.primary),
            const SizedBox(height: 6),
            Text('home.create'.tr(), style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}
