import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:lucky_round/app_services.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/data/stores.dart';
import 'package:lucky_round/ui/palette.dart';
import 'package:lucky_round/ui/widgets.dart';

/// History + simple stats per wheel (SPEC-APP §3.6).
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _wheelId;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.I;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('nav.history'.tr()),
        actions: [
          ValueListenableBuilder<List<SpinRecord>>(
            valueListenable: s.history.records,
            builder: (_, records, __) => IconButton(
              key: const Key('history-clear'),
              tooltip: 'history.clear'.tr(),
              onPressed: records.isEmpty
                  ? null
                  : () async {
                      if (await confirmDialog(context, title: 'delete.history_title'.tr(), body: 'delete.history_all'.tr(), confirm: 'delete.confirm'.tr())) {
                        await s.history.clear(wheelId: _wheelId);
                        setState(() => _wheelId = null);
                      }
                    },
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
          ),
        ],
      ),
      body: ValueListenableBuilder<List<SpinRecord>>(
        valueListenable: s.history.records,
        builder: (context, all, _) {
          if (all.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.history_rounded, size: 64, color: theme.colorScheme.outline),
                  const SizedBox(height: 12),
                  Text('history.empty'.tr(), textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                ]),
              ),
            );
          }
          final wheels = <String, String>{};
          for (final r in all) {
            wheels.putIfAbsent(r.wheelId, () => r.wheelName);
          }
          if (_wheelId != null && !wheels.containsKey(_wheelId)) _wheelId = null;
          final shown = _wheelId == null ? all : all.where((r) => r.wheelId == _wheelId).toList();
          return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: DropdownButtonFormField<String?>(
                key: const Key('history-filter'),
                initialValue: _wheelId,
                isExpanded: true,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.filter_list_rounded)),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text('history.all'.tr())),
                  for (final e in wheels.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _wheelId = v),
              ),
            ),
            if (_wheelId != null) _stats(theme, shown) else Padding(padding: const EdgeInsets.fromLTRB(20, 6, 20, 4), child: Text('history.stats_hint'.tr(), style: theme.textTheme.bodySmall)),
            for (final r in shown)
              Dismissible(
                key: ValueKey(r.id),
                direction: DismissDirection.endToStart,
                background: Container(color: theme.colorScheme.errorContainer, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline_rounded)),
                confirmDismiss: (_) => confirmDialog(context, title: 'delete.history_title'.tr(), body: 'delete.history_one'.tr(), confirm: 'delete.confirm'.tr()),
                onDismissed: (_) => s.history.remove(r.id),
                child: ListTile(
                  title: Text(_resultText(r), style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${r.wheelName} · ${'spin.modes.${r.mode.name}'.tr()} · ${DateFormat.yMd(context.locale.toString()).add_Hm().format(r.at)}'),
                ),
              ),
          ]);
        },
      ),
    );
  }

  String _resultText(SpinRecord r) {
    final teams = r.teams;
    if (teams != null) return '${'history.teams_count'.tr(args: ['${teams.length}'])}: ${teams.map((t) => t.join(', ')).join(' | ')}';
    return r.results.join(', ');
  }

  Widget _stats(ThemeData theme, List<SpinRecord> records) {
    final freq = HistoryStore.frequency(records).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxV = freq.isEmpty ? 1 : freq.first.value;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${'history.stats'.tr()} · ${'history.spins'.tr(args: ['${records.length}'])}', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          for (var i = 0; i < freq.length && i < 12; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 110, child: Text(freq[i].key, overflow: TextOverflow.ellipsis)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: freq[i].value / maxV, minHeight: 14, color: Palette.itemColor(i), backgroundColor: theme.colorScheme.surfaceContainerHighest),
                  ),
                ),
                SizedBox(width: 36, child: Text('${freq[i].value}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
        ]),
      ),
    );
  }
}
