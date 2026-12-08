import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/features/rewards/reward_flows.dart';
import 'package:lucky_round/features/spin/spin_feedback.dart';
import 'package:lucky_round/features/spin/wheel_view.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

/// Number of custom wheels the user may have (free + unlocked slots).
int wheelSlotLimit() => AppServices.I.rules.freeCustomWheels + AppServices.I.economy.extraWheelSlots;

/// Creates a new custom wheel (empty, or a copy of [template]). Beyond the free
/// slots the user is offered 1 rewarded ad per extra slot (permanent).
/// Returns the saved wheel, or null.
Future<Wheel?> createWheelFlow(BuildContext context, {Wheel? template}) async {
  final s = AppServices.I;
  if (s.wheels.wheels.value.length >= wheelSlotLimit()) {
    final ok = await rewardOfferDialog(
      context,
      title: 'unlock.slot_title'.tr(),
      body: 'unlock.slot_body'.tr(args: ['${s.rules.freeCustomWheels}']),
      icon: Icons.add_box_rounded,
      onReward: s.economy.addWheelSlot,
    );
    if (!ok || !context.mounted) return null;
    toast(context, 'unlock.slot_done'.tr());
  }
  final now = DateTime.now();
  final draft = template == null
      ? Wheel(
          id: newId(),
          name: '',
          items: [
            WheelItem(id: newId(), label: '', color: Palette.itemColor(0).toARGB32()),
            WheelItem(id: newId(), label: '', color: Palette.itemColor(1).toARGB32()),
          ],
          createdAt: now,
          updatedAt: now,
        )
      : template.copyWith(
          id: newId(),
          name: template.isBuiltIn ? template.name : '${template.name} ${'editor.copy_suffix'.tr()}',
          items: template.items.map((i) => WheelItem(id: newId(), label: i.label, color: i.color, weight: i.weight)).toList(),
          isBuiltIn: false,
          normalOnly: false,
          createdAt: now,
          updatedAt: now,
        );
  if (!context.mounted) return null;
  return Navigator.of(context).push<Wheel>(MaterialPageRoute(builder: (_) => WheelEditorScreen(initial: draft, isNew: true)));
}

class WheelEditorScreen extends StatefulWidget {
  final Wheel initial;
  final bool isNew;
  const WheelEditorScreen({super.key, required this.initial, this.isNew = false});

  @override
  State<WheelEditorScreen> createState() => _WheelEditorScreenState();
}

class _WheelEditorScreenState extends State<WheelEditorScreen> {
  late final TextEditingController _name = TextEditingController(text: widget.initial.name);
  late final List<WheelItem> _items = [...widget.initial.items];
  final Map<String, TextEditingController> _ctrls = {};
  late String _skinId = widget.initial.skinId;
  late String _soundId = widget.initial.soundId;
  late bool _soundOn = widget.initial.soundOn;
  late int _duration = widget.initial.spinDurationSec;
  bool _advanced = false;
  bool _dirty = false;
  List<String> _errors = const [];
  final SpinFeedback _preview = SpinFeedback();

  @override
  void initState() {
    super.initState();
    _advanced = _items.any((i) => i.weight != 1);
    _name.addListener(_markDirty);
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    unawaited(_preview.dispose());
    super.dispose();
  }

  void _markDirty() => _dirty = true;

  TextEditingController _ctrl(WheelItem item) => _ctrls.putIfAbsent(item.id, () {
        final c = TextEditingController(text: item.label);
        c.addListener(() {
          final i = _items.indexWhere((x) => x.id == item.id);
          if (i >= 0 && _items[i].label != c.text) {
            _items[i] = _items[i].copyWith(label: c.text);
            _dirty = true;
          }
        });
        return c;
      });

  Wheel _build() => widget.initial.copyWith(
        name: _name.text.trim(),
        items: _items.map((i) => i.copyWith(label: i.label.trim())).where((i) => i.label.isNotEmpty).toList(),
        skinId: _skinId,
        soundId: _soundId,
        soundOn: _soundOn,
        spinDurationSec: _duration,
        updatedAt: DateTime.now(),
      );

  void _addItem([String label = '']) {
    if (_items.length >= Wheel.maxItems) return;
    setState(() {
      _items.add(WheelItem(id: newId(), label: label, color: Palette.itemColor(_items.length).toARGB32()));
      _dirty = true;
    });
  }

  Future<void> _bulkAdd() async {
    final ctrl = TextEditingController();
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('editor.bulk'.tr(), style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: ctrl, autofocus: true, minLines: 5, maxLines: 10, decoration: InputDecoration(hintText: 'editor.bulk_hint'.tr())),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text('editor.bulk_add'.tr())),
        ]),
      ),
    );
    ctrl.dispose();
    if (text == null) return;
    // Fill empty rows first, then append.
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).map((l) => l.length > Wheel.maxItemLength ? l.substring(0, Wheel.maxItemLength) : l);
    for (final line in lines) {
      final empty = _items.indexWhere((i) => i.label.trim().isEmpty);
      if (empty >= 0) {
        _items[empty] = _items[empty].copyWith(label: line);
        _ctrls[_items[empty].id]?.text = line;
      } else {
        _addItem(line);
      }
    }
    setState(() => _dirty = true);
  }

  Future<void> _pickColor(int index) async {
    final color = await showModalBottomSheet<Color>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Wrap(spacing: 12, runSpacing: 12, children: [
          for (final c in Palette.items)
            InkWell(
              onTap: () => Navigator.pop(ctx, c),
              customBorder: const CircleBorder(),
              child: CircleAvatar(radius: 24, backgroundColor: c, child: c.toARGB32() == _items[index].color ? const Icon(Icons.check_rounded, color: Colors.white) : null),
            ),
        ]),
      ),
    );
    if (color != null) {
      setState(() {
        _items[index] = _items[index].copyWith(color: color.toARGB32());
        _dirty = true;
      });
    }
  }

  Future<void> _selectSkin(WheelSkin skin) async {
    final e = AppServices.I.economy;
    if (!skin.free && !e.unlockedSkins.contains(skin.id)) {
      final ok = await rewardOfferDialog(
        context,
        title: 'unlock.skin_title'.tr(args: [skin.nameKey.tr()]),
        body: 'unlock.skin_body'.tr(),
        icon: Icons.palette_rounded,
        preview: WheelView(items: _previewItems, angle: 0.3, skin: skin, size: 140),
        onReward: () => e.unlockSkin(skin.id),
      );
      if (!ok || !mounted) return;
      toast(context, 'unlock.skin_done'.tr(args: [skin.nameKey.tr()]));
    }
    setState(() {
      _skinId = skin.id;
      _dirty = true;
    });
  }

  List<WheelItem> get _previewItems {
    final real = _items.where((i) => i.label.trim().isNotEmpty).toList();
    return real.length >= 2 ? real : [for (var i = 0; i < 6; i++) WheelItem(id: '$i', label: '', color: Palette.itemColor(i).toARGB32())];
  }

  Future<void> _save() async {
    final wheel = _build();
    final errors = wheel.validate();
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    await AppServices.I.wheels.save(wheel);
    _dirty = false;
    if (!mounted) return;
    toast(context, 'editor.saved'.tr());
    Navigator.of(context).pop(wheel);
  }

  Future<void> _duplicate() async {
    final copy = await createWheelFlow(context, template: _build());
    if (copy != null && mounted) Navigator.of(context).pop(copy);
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(context,
        title: 'delete.wheel_title'.tr(), body: 'delete.wheel_body'.tr(args: [widget.initial.name]), confirm: 'delete.confirm'.tr());
    if (!ok) return;
    await AppServices.I.wheels.delete(widget.initial.id);
    _dirty = false;
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    return confirmDialog(context, title: 'editor.discard_title'.tr(), body: 'editor.discard_body'.tr(), confirm: 'editor.discard'.tr());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unlocked = AppServices.I.economy.unlockedSkins;
    final exists = !widget.isNew && AppServices.I.wheels.byId(widget.initial.id) != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text((widget.isNew ? 'editor.new_title' : 'editor.edit_title').tr()),
          actions: [
            if (exists)
              PopupMenuButton<String>(
                onSelected: (v) => v == 'dup' ? _duplicate() : _delete(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'dup', child: ListTile(leading: const Icon(Icons.copy_rounded), title: Text('editor.duplicate'.tr()))),
                  PopupMenuItem(value: 'del', child: ListTile(leading: const Icon(Icons.delete_outline_rounded), title: Text('editor.delete'.tr()))),
                ],
              ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
          Center(child: WheelView(items: _previewItems, angle: 0, skin: WheelSkin.byId(_skinId), size: 180)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('editor-name'),
            controller: _name,
            maxLength: Wheel.maxNameLength,
            decoration: InputDecoration(labelText: 'editor.name'.tr(), hintText: 'editor.name_hint'.tr()),
          ),
          if (_errors.isNotEmpty)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_errors.map((e) => e.tr()).join('\n'), style: TextStyle(color: theme.colorScheme.onErrorContainer)),
              ),
            ),
          Row(children: [
            Expanded(child: Text('editor.items'.tr(args: ['${_items.length}']), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            TextButton.icon(onPressed: _bulkAdd, icon: const Icon(Icons.playlist_add_rounded), label: Text('editor.bulk'.tr())),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('editor.advanced'.tr()),
            value: _advanced,
            onChanged: (v) => setState(() => _advanced = v),
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _items.length,
            onReorder: (a, b) => setState(() {
              final item = _items.removeAt(a);
              _items.insert(b > a ? b - 1 : b, item);
              _dirty = true;
            }),
            itemBuilder: (context, i) {
              final item = _items[i];
              return Padding(
                key: ValueKey(item.id),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.drag_indicator_rounded))),
                  InkWell(
                    onTap: () => _pickColor(i),
                    customBorder: const CircleBorder(),
                    child: Semantics(label: 'editor.color'.tr(), button: true, child: CircleAvatar(radius: 14, backgroundColor: item.colorValue)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: Key('editor-item-$i'),
                      controller: _ctrl(item),
                      maxLength: Wheel.maxItemLength,
                      decoration: InputDecoration(hintText: 'editor.item_hint'.tr(args: ['${i + 1}']), counterText: '', isDense: true),
                    ),
                  ),
                  if (_advanced) ...[
                    const SizedBox(width: 6),
                    DropdownButton<int>(
                      value: item.weight,
                      underline: const SizedBox.shrink(),
                      items: [for (var w = 1; w <= 10; w++) DropdownMenuItem(value: w, child: Text('×$w'))],
                      onChanged: (w) => setState(() {
                        _items[i] = _items[i].copyWith(weight: w);
                        _dirty = true;
                      }),
                    ),
                  ],
                  IconButton(
                    tooltip: 'common.delete'.tr(),
                    onPressed: _items.length <= Wheel.minItems
                        ? null
                        : () => setState(() {
                              _ctrls.remove(item.id)?.dispose();
                              _items.removeAt(i);
                              _dirty = true;
                            }),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ]),
              );
            },
          ),
          if (_items.length < Wheel.maxItems)
            OutlinedButton.icon(key: const Key('editor-add'), onPressed: () => _addItem(), icon: const Icon(Icons.add_rounded), label: Text('editor.add_item'.tr())),
          SectionTitle('editor.skin'.tr()),
          SizedBox(
            height: 124,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final skin in WheelSkin.all)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: InkWell(
                    key: Key('skin-${skin.id}'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _selectSkin(skin),
                    child: Container(
                      width: 86,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _skinId == skin.id ? theme.colorScheme.primary : Colors.transparent, width: 2.5),
                      ),
                      child: Column(children: [
                        Stack(alignment: Alignment.center, children: [
                          WheelView(items: _previewItems, angle: 0.4, skin: skin, size: 58),
                          if (!skin.free && !unlocked.contains(skin.id))
                            const CircleAvatar(radius: 14, backgroundColor: Colors.black54, child: Icon(Icons.lock_rounded, size: 16, color: Colors.white)),
                        ]),
                        const SizedBox(height: 4),
                        Text(skin.nameKey.tr(), style: theme.textTheme.labelSmall, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('editor.sound'.tr()),
            value: _soundOn,
            onChanged: (v) => setState(() {
              _soundOn = v;
              _dirty = true;
            }),
          ),
          if (_soundOn)
            Wrap(spacing: 8, children: [
              for (final id in SpinFeedback.sounds)
                ChoiceChip(
                  label: Text('editor.sounds.$id'.tr()),
                  selected: _soundId == id,
                  onSelected: (_) async {
                    setState(() {
                      _soundId = id;
                      _dirty = true;
                    });
                    await _preview.prepare(id);
                    _preview.tick(sound: AppServices.I.settings.soundOn.value, haptics: false);
                  },
                ),
            ]),
          const SizedBox(height: 12),
          Text('editor.duration'.tr(args: ['$_duration']), style: theme.textTheme.titleSmall),
          Slider(
            value: _duration.toDouble(),
            min: Wheel.minDuration.toDouble(),
            max: Wheel.maxDuration.toDouble(),
            divisions: Wheel.maxDuration - Wheel.minDuration,
            label: '$_duration',
            onChanged: (v) => setState(() {
              _duration = v.round();
              _dirty = true;
            }),
          ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(key: const Key('editor-save'), onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text('editor.save'.tr())),
          ),
        ),
      ),
    );
  }
}
