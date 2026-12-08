import 'dart:async';
import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/economy/spin_gate.dart';
import 'package:lucky_round/features/earn/earn_screen.dart';
import 'package:lucky_round/features/editor/wheel_editor_screen.dart';
import 'package:lucky_round/features/spin/spin_dialogs.dart';
import 'package:lucky_round/features/spin/spin_engine.dart';
import 'package:lucky_round/features/spin/spin_feedback.dart';
import 'package:lucky_round/features/spin/wheel_view.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

/// The single spin screen for built-in and custom wheels (SPEC-APP §3.4).
class SpinScreen extends StatefulWidget {
  final Wheel wheel;
  final SpinEngine? engine;
  const SpinScreen({super.key, required this.wheel, this.engine});

  @override
  State<SpinScreen> createState() => _SpinScreenState();
}

class _SpinScreenState extends State<SpinScreen> with SingleTickerProviderStateMixin {
  late Wheel _wheel = widget.wheel;
  late final SpinEngine _engine = widget.engine ?? SpinEngine();
  late List<WheelItem> _active = [..._wheel.items];
  SpinMode _mode = SpinMode.normal;
  int _multiCount = 2;
  int _teamCount = 2;
  double _angle = 0;
  bool _spinning = false;
  int _lastTickIndex = -1;
  final SpinFeedback _feedback = SpinFeedback();
  late final AnimationController _ctrl = AnimationController(vsync: this);
  Animation<double>? _anim;

  @override
  void initState() {
    super.initState();
    // After the first frame: updating "recent" rebuilds Home, which must not happen mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(AppServices.I.wheels.touch(_wheel.id)));
    unawaited(_feedback.prepare(_wheel.soundId));
    _ctrl.addListener(_onTick);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    unawaited(_feedback.dispose());
    super.dispose();
  }

  void _onTick() {
    final a = _anim;
    if (a == null) return;
    setState(() => _angle = a.value);
    final idx = SpinEngine.indexAt(_active, _angle);
    if (idx != _lastTickIndex) {
      _lastTickIndex = idx;
      final s = AppServices.I.settings;
      _feedback.tick(sound: s.soundOn.value && _wheel.soundOn, haptics: false);
    }
  }

  bool get _eliminationFinished => _mode == SpinMode.elimination && _active.length <= 1;

  Future<void> _onSpinPressed() async {
    if (_spinning) return;
    if (_active.length < 2) {
      toast(context, (_mode == SpinMode.elimination ? 'spin.elimination_done' : 'spin.need_two').tr());
      return;
    }
    final s = AppServices.I;
    final cost = s.rules.spinCost;
    var gate = decideSpin(
      points: s.economy.points.value,
      cost: cost,
      rewardedRemainingToday: s.ads.rewardedRemainingToday,
      rewardedPossible: s.ads.rewardedPossible,
      canClaimDaily: s.economy.canClaimDaily,
      rewardedFailedOnce: s.ads.rewardedFailedOnce.value,
    );
    if (gate == SpinGate.needPoints) {
      final choice = await showOutOfPointsDialog(context);
      if (!mounted) return;
      switch (choice) {
        case OutOfPointsChoice.cancel:
          return;
        case OutOfPointsChoice.spinFree:
          gate = SpinGate.free;
        case OutOfPointsChoice.gotPoints:
          if (s.economy.points.value < cost) return;
          gate = SpinGate.paid;
      }
    }
    if (gate == SpinGate.paid && !await s.economy.spend(cost)) return;
    await _spin();
  }

  Future<void> _spin() async {
    final s = AppServices.I;
    setState(() => _spinning = true);
    final items = _active;
    late final SpinOutcome outcome;
    late final int landIndex;
    switch (_mode) {
      case SpinMode.normal:
      case SpinMode.elimination:
        landIndex = _engine.pickIndex(items);
        outcome = SpinOutcome(mode: _mode, results: [items[landIndex].label]);
      case SpinMode.multi:
        final picks = _engine.pickMany(items, _multiCount.clamp(2, max(2, items.length - 1)));
        landIndex = items.indexOf(picks.first);
        outcome = SpinOutcome(mode: _mode, results: picks.map((p) => p.label).toList());
      case SpinMode.teams:
        final teams = _engine.teams(items, _teamCount.clamp(2, min(6, items.length)));
        landIndex = Random().nextInt(items.length);
        outcome = SpinOutcome(mode: _mode, results: const [], teams: teams.map((t) => t.map((i) => i.label).toList()).toList());
    }
    final target = _engine.targetAngle(items: items, index: landIndex, currentAngle: _angle, extraTurns: 3 + _wheel.spinDurationSec);
    _anim = Tween<double>(begin: _angle, end: target).animate(CurvedAnimation(parent: _ctrl, curve: const Cubic(0.15, 0.85, 0.25, 1)));
    _ctrl.duration = Duration(seconds: _wheel.spinDurationSec);
    _lastTickIndex = SpinEngine.indexAt(items, _angle);
    await _ctrl.forward(from: 0);
    if (!mounted) return;
    _feedback.finish(sound: s.settings.soundOn.value && _wheel.soundOn, haptics: s.settings.hapticsOn.value);

    var shown = outcome;
    if (_mode == SpinMode.elimination) {
      final removed = items[landIndex];
      setState(() => _active = [..._active]..remove(removed));
      if (_active.length == 1) {
        shown = SpinOutcome(mode: _mode, results: [_active.first.label], lastOne: true);
      }
    }
    await s.history.add(SpinRecord(
      id: newId(),
      wheelId: _wheel.id,
      wheelName: _wheel.name,
      mode: _mode,
      results: outcome.results,
      teams: outcome.teams,
      at: DateTime.now(),
    ));
    if (!mounted) return;
    setState(() => _spinning = false);
    final action = await showResultDialog(context, wheelName: _wheel.name, outcome: shown);
    // Interstitial: only after the result popup is closed, never during a spin.
    await s.ads.onSpinActionCompleted();
    if (!mounted) return;
    switch (action) {
      case ResultAction.again:
        await _onSpinPressed();
      case ResultAction.remove:
        final label = outcome.results.first;
        setState(() => _active = _active.where((i) => i.label != label).toList());
        toast(context, 'spin.removed'.tr(args: [label]));
      case ResultAction.close:
        break;
    }
  }

  void _reset() => setState(() => _active = [..._wheel.items]);

  Future<void> _edit() async {
    Wheel? edited;
    if (_wheel.isBuiltIn) {
      edited = await createWheelFlow(context, template: _wheel);
    } else {
      edited = await Navigator.of(context).push<Wheel>(MaterialPageRoute(builder: (_) => WheelEditorScreen(initial: _wheel)));
    }
    if (edited != null && mounted) {
      setState(() {
        _wheel = edited!;
        _active = [..._wheel.items];
        if (_wheel.normalOnly) _mode = SpinMode.normal;
      });
      unawaited(_feedback.prepare(_wheel.soundId));
    } else if (!_wheel.isBuiltIn && AppServices.I.wheels.byId(_wheel.id) == null && mounted) {
      Navigator.of(context).pop(); // deleted in the editor
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;
    final wheelSize = min(size.width - 40, size.height * 0.46).clamp(220.0, 460.0);
    final s = AppServices.I;
    return Scaffold(
      appBar: AppBar(
        title: Text(_wheel.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: _wheel.isBuiltIn ? 'spin.save_copy'.tr() : 'spin.edit'.tr(),
            onPressed: _spinning ? null : _edit,
            icon: Icon(_wheel.isBuiltIn ? Icons.bookmark_add_rounded : Icons.edit_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PointsChip(onAdd: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EarnScreen()))),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (!_wheel.normalOnly)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                for (final m in SpinMode.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('mode-${m.name}'),
                      label: Text('spin.modes.${m.name}'.tr()),
                      selected: _mode == m,
                      onSelected: _spinning
                          ? null
                          : (_) => setState(() {
                                _mode = m;
                                _active = [..._wheel.items];
                              }),
                    ),
                  ),
              ]),
            ),
          if (_mode == SpinMode.multi || _mode == SpinMode.teams) _stepper(theme),
          Expanded(
            child: Center(
              child: GestureDetector(
                onTap: _spinning ? null : _onSpinPressed,
                child: WheelView(items: _active, angle: _angle, skin: WheelSkin.byId(_wheel.skinId), size: wheelSize),
              ),
            ),
          ),
          if (_mode == SpinMode.elimination)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('spin.remaining'.tr(args: ['${_active.length}']), style: theme.textTheme.titleSmall),
                const SizedBox(width: 12),
                if (_active.length < _wheel.items.length)
                  OutlinedButton.icon(onPressed: _spinning ? null : _reset, icon: const Icon(Icons.restart_alt_rounded), label: Text('spin.reset'.tr())),
              ]),
            ),
          ValueListenableBuilder<int>(
            valueListenable: s.economy.points,
            builder: (_, points, __) => Text(
              points >= s.rules.spinCost ? 'spin.cost'.tr(args: ['${s.rules.spinCost}']) : 'common.points'.tr(args: ['$points']),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
            child: SizedBox(
              width: double.infinity,
              height: 64,
              child: FilledButton(
                key: const Key('spin-button'),
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.brand,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 2),
                ),
                onPressed: _spinning || _eliminationFinished ? null : _onSpinPressed,
                child: Text('spin.spin'.tr()),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _stepper(ThemeData theme) {
    final isMulti = _mode == SpinMode.multi;
    final value = isMulti ? _multiCount : _teamCount;
    final minV = 2;
    final maxV = isMulti ? max(2, _active.length - 1) : max(2, min(6, _active.length));
    final label = isMulti ? 'spin.count'.tr(args: ['$value']) : 'spin.teams'.tr(args: ['$value']);
    void set(int v) => setState(() {
          if (isMulti) {
            _multiCount = v;
          } else {
            _teamCount = v;
          }
        });
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton.filledTonal(onPressed: value > minV && !_spinning ? () => set(value - 1) : null, icon: const Icon(Icons.remove_rounded), tooltip: '-'),
        SizedBox(width: 140, child: Text(label, textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        IconButton.filledTonal(onPressed: value < maxV && !_spinning ? () => set(value + 1) : null, icon: const Icon(Icons.add_rounded), tooltip: '+'),
      ]),
    );
  }
}
