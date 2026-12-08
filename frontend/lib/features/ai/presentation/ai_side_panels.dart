import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_l10n.dart';

/// A panel that slides in from the right edge (the design's drawers).
Future<void> _showSidePanel(BuildContext context, {required String title, required Widget child, required Key key}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (dialogContext, _, __) {
      final t = dialogContext.tokens;
      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          key: key,
          color: t.color.background.raised,
          child: SizedBox(
            width: 420,
            height: double.infinity,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.all(t.spacing.md),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(title, style: Theme.of(dialogContext).textTheme.titleLarge),
                        ),
                        IconButton(
                          key: const ValueKey('ai-panel-close'),
                          tooltip: dialogContext.aiL10n.ai_close,
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Future<void> showAiChecklistPanel(BuildContext context) => _showSidePanel(
      context,
      title: context.aiL10n.ai_setup_checklist,
      key: const ValueKey('ai-checklist-panel'),
      child: const _ChecklistBody(),
    );

Future<void> showAiHistoryPanel(BuildContext context) => _showSidePanel(
      context,
      title: context.aiL10n.ai_change_history,
      key: const ValueKey('ai-history-panel'),
      child: const _HistoryBody(),
    );

class _ChecklistBody extends ConsumerWidget {
  const _ChecklistBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final steps = ref.watch(aiChecklistProvider);
    return steps.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(message: aiErrorMessage(l, e), onRetry: () => ref.invalidate(aiChecklistProvider)),
      data: (list) {
        final done = list.where((s) => s.done).length;
        return ListView(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
          children: [
            Text(
              l.ai_checklist_progress(done, list.length),
              key: const ValueKey('ai-cl-progress'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SizedBox(height: t.spacing.sm),
            for (final s in list)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                child: Row(
                  key: ValueKey('ai-cl-${s.key}'),
                  children: [
                    Icon(
                      s.done ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: s.done ? context.ext.onSuccessSubtle : t.color.content.muted,
                    ),
                    SizedBox(width: t.spacing.sm),
                    Expanded(child: Text(aiChecklistLabel(l, s))),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HistoryBody extends ConsumerWidget {
  const _HistoryBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final history = ref.watch(aiHistoryProvider);
    return history.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(message: aiErrorMessage(l, e), onRetry: () => ref.invalidate(aiHistoryProvider)),
      data: (list) {
        if (list.isEmpty) {
          return Center(child: Text(l.ai_hist_empty, key: const ValueKey('ai-hist-empty')));
        }
        return ListView(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
          children: [for (final cs in list) _HistoryRow(set: cs)],
        );
      },
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow({required this.set});

  final AiChangeSetSummary set;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final c = set.counts;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: AppCard(
        key: ValueKey('ai-hist-${set.id}'),
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(set.title, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(label: aiKindLabel(l, set.kind)),
                StatusBadge(
                  key: ValueKey('ai-hist-status-${set.id}'),
                  label: aiStatusLabel(l, set.status),
                  tone: aiStatusTone(set.status),
                ),
                Text(l.ai_hist_counts(c.created, c.update, c.needsInput)),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            Wrap(spacing: t.spacing.sm, children: [
              if (set.canUndo)
                AppButton(
                  key: ValueKey('ai-hist-undo-${set.id}'),
                  label: l.ai_hist_undo,
                  icon: Icons.undo,
                  onPressed: () async {
                    final ok = await showConfirmDialog(
                      context,
                      title: l.ai_undo_title,
                      message: l.ai_undo_message,
                      confirmLabel: l.ai_undo_confirm,
                      destructive: true,
                    );
                    if (!ok || !context.mounted) return;
                    await ref.read(aiFlowProvider.notifier).undo(set.id);
                  },
                ),
              if (set.status == AiStatus.draft)
                AppButton(
                  key: ValueKey('ai-hist-open-${set.id}'),
                  label: l.ai_hist_open,
                  onPressed: () {
                    Navigator.of(context).pop();
                    ref.read(aiFlowProvider.notifier).open(set.id);
                  },
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
