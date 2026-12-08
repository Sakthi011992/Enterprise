import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_chat_panel.dart';
import 'ai_l10n.dart';
import 'ai_mapping_card.dart';
import 'ai_preview_card.dart';
import 'ai_result_card.dart';
import 'ai_side_panels.dart';

/// `/ai`: chat on the left, the import work (mapping, preview, result) on the right. Below 1000 px they stack.
class AiScreen extends ConsumerWidget {
  const AiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final flow = ref.watch(aiFlowProvider);
    final credits = ref.watch(aiCreditsProvider).valueOrNull;
    final steps = ref.watch(aiChecklistProvider).valueOrNull;
    final done = steps == null ? null : steps.where((s) => s.done).length;

    final error = flow.error;
    final work = <Widget>[
      if (flow.mapping != null) AiMappingCard(key: const ValueKey('ai-mapping-card')),
      if (flow.preview != null) AiPreviewCard(key: const ValueKey('ai-preview-card')),
      if (flow.result != null) AiResultCard(key: const ValueKey('ai-result-card')),
    ];

    return Scaffold(
      backgroundColor: t.color.background.canvas,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.lg, t.spacing.lg, t.spacing.lg, 0),
            child: PageHeader(
              title: l.ai_title,
              breadcrumb: l.ai_breadcrumb,
              actions: [
                if (credits != null) _CreditsChip(credits: credits),
                AppButton(
                  key: const ValueKey('ai-checklist-btn'),
                  label: done == null ? l.ai_setup_checklist : '${l.ai_setup_checklist} ${l.ai_checklist_progress(done, steps!.length)}',
                  icon: Icons.checklist_outlined,
                  onPressed: () => showAiChecklistPanel(context),
                ),
                AppButton(
                  key: const ValueKey('ai-history-btn'),
                  label: l.ai_change_history,
                  icon: Icons.history,
                  onPressed: () => showAiHistoryPanel(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 1000;
              final chat = AiChatPanel(key: const ValueKey('ai-chat-panel'));
              final workColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final w in work) ...[w, SizedBox(height: t.spacing.lg)],
                ],
              );
              return SingleChildScrollView(
                padding: EdgeInsets.all(t.spacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) ...[
                      InlineAlert(
                        key: const ValueKey('ai-error'),
                        message: aiErrorMessage(l, error),
                        actionLabel: l.ai_dismiss,
                        onAction: () => ref.read(aiFlowProvider.notifier).dismissError(),
                      ),
                      SizedBox(height: t.spacing.md),
                    ],
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 420, child: chat),
                          SizedBox(width: t.spacing.lg),
                          Expanded(child: work.isEmpty ? const SizedBox.shrink() : workColumn),
                        ],
                      )
                    else ...[
                      chat,
                      SizedBox(height: t.spacing.lg),
                      workColumn,
                    ],
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _CreditsChip extends StatelessWidget {
  const _CreditsChip({required this.credits});

  final AiCredits credits;

  @override
  Widget build(BuildContext context) {
    final l = context.aiL10n;
    final limit = credits.limit;
    final left = credits.remaining;
    return StatusBadge(
      key: const ValueKey('ai-credits-chip'),
      label: limit == null || left == null ? l.ai_credits_unlimited : l.ai_credits_chip(left, limit),
      tone: credits.exhausted ? StatusTone.danger : StatusTone.neutral,
    );
  }
}
