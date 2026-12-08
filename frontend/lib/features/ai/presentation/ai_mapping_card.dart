import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_l10n.dart';

/// Column mapping of the uploaded file: header, target dropdown, confidence chip and a sample value.
class AiMappingCard extends ConsumerWidget {
  const AiMappingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final flow = ref.watch(aiFlowProvider);
    final ctrl = ref.read(aiFlowProvider.notifier);
    final columns = flow.mapping ?? const <AiMappingColumn>[];
    final fileName = flow.file?.name ?? '';

    return AppCard(
      title: l.ai_map_title(fileName),
      child: LayoutBuilder(builder: (context, c) {
        final narrow = c.maxWidth < 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: t.spacing.md,
              runSpacing: t.spacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 220,
                  child: AppSelect<String>(
                    key: const ValueKey('ai-kind'),
                    label: l.ai_kind_label,
                    value: flow.kind,
                    items: [
                      for (final k in AiKinds.fileKinds) AppSelectItem(k, aiKindLabel(l, k)),
                    ],
                    onChanged: (k) {
                      if (k != null) ctrl.setKind(k);
                    },
                  ),
                ),
                AppButton(
                  key: const ValueKey('ai-map-save'),
                  label: flow.mappingSaved ? l.ai_map_saved : l.ai_map_save,
                  icon: flow.mappingSaved ? Icons.check : Icons.bookmark_add_outlined,
                  onPressed: flow.busy
                      ? null
                      : () async {
                          final ok = await ctrl.saveMapping();
                          if (ok && context.mounted) showAppToast(context, l.ai_map_saved);
                        },
                ),
              ],
            ),
            SizedBox(height: t.spacing.md),
            if (!narrow) _headerRow(context),
            for (var i = 0; i < columns.length; i++)
              narrow ? _CardRow(index: i, column: columns[i], kind: flow.kind) : _WideRow(index: i, column: columns[i], kind: flow.kind),
            SizedBox(height: t.spacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: AppButton(
                key: const ValueKey('ai-map-build'),
                label: l.ai_map_build,
                variant: AppButtonVariant.primary,
                loading: flow.busy,
                onPressed: flow.busy ? null : ctrl.build,
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _headerRow(BuildContext context) {
    final l = context.aiL10n;
    final t = context.tokens;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: t.color.content.secondary);
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs),
      child: Row(children: [
        Expanded(flex: 3, child: Text(l.ai_map_col_file, style: style)),
        Expanded(flex: 4, child: Text(l.ai_map_col_target, style: style)),
        Expanded(flex: 2, child: Text(l.ai_map_col_conf, style: style)),
        Expanded(flex: 2, child: Text(l.ai_map_col_sample, style: style)),
      ]),
    );
  }
}

/// Dropdown of the targets for [kind], plus the suggested one when it is a free label.
class _TargetSelect extends ConsumerWidget {
  const _TargetSelect({required this.index, required this.column, required this.kind});

  final int index;
  final AiMappingColumn column;
  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final current = column.target ?? 'ignore';
    final targets = [...aiTargetsFor(kind)];
    if (!targets.contains(current)) targets.insert(0, current);
    return AppSelect<String>(
      key: ValueKey('ai-map-target-$index'),
      label: l.ai_map_col_target,
      value: current,
      items: [for (final x in targets) AppSelectItem(x, aiTargetLabel(l, x))],
      onChanged: (v) => ref.read(aiFlowProvider.notifier).setTarget(index, v),
    );
  }
}

class _ConfidenceBadge extends StatelessWidget {
  const _ConfidenceBadge({required this.index, required this.column});

  final int index;
  final AiMappingColumn column;

  @override
  Widget build(BuildContext context) => StatusBadge(
        key: ValueKey('ai-map-conf-$index'),
        label: aiConfidenceLabel(context.aiL10n, column.confidence),
        tone: aiConfidenceTone(column.confidence),
      );
}

class _WideRow extends StatelessWidget {
  const _WideRow({required this.index, required this.column, required this.kind});

  final int index;
  final AiMappingColumn column;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      key: ValueKey('ai-map-row-$index'),
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.color.border.subtle))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(flex: 3, child: Text(column.header, key: ValueKey('ai-map-header-$index'))),
        Expanded(flex: 4, child: Padding(padding: EdgeInsets.only(right: t.spacing.sm), child: _TargetSelect(index: index, column: column, kind: kind))),
        Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: _ConfidenceBadge(index: index, column: column))),
        Expanded(flex: 2, child: Text(column.sample, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({required this.index, required this.column, required this.kind});

  final int index;
  final AiMappingColumn column;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final l = context.aiL10n;
    final t = context.tokens;
    return Container(
      key: ValueKey('ai-map-row-$index'),
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        border: Border.all(color: t.color.border.subtle),
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(column.header, key: ValueKey('ai-map-header-$index'), style: const TextStyle(fontWeight: FontWeight.w600))),
          _ConfidenceBadge(index: index, column: column),
        ]),
        SizedBox(height: t.spacing.xs),
        _TargetSelect(index: index, column: column, kind: kind),
        if (column.sample.isNotEmpty) Text('${l.ai_map_col_sample}: ${column.sample}', style: TextStyle(color: t.color.content.secondary)),
      ]),
    );
  }
}
