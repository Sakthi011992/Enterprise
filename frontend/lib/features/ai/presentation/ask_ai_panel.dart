import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/glass.dart';
import '../../../core/ui/ui.dart';
import '../data/ai_providers.dart';
import 'ai_chat_panel.dart';
import 'ai_l10n.dart';
import 'ai_mapping_card.dart';
import 'ai_preview_card.dart';
import 'ai_result_card.dart';

/// Whether the Ask AI side panel is open (tablet and web).
final askAiOpenProvider = StateProvider<bool>((ref) => false);

/// Ask AI from any page: a side panel on wide screens, a bottom sheet on a
/// phone. Same conversation as the full `/ai` page, which "Open full page"
/// goes to for big imports.
class AskAiPanel extends ConsumerWidget {
  const AskAiPanel({super.key, this.onClose});

  /// Closes the panel or the sheet.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.aiL10n;
    final flow = ref.watch(aiFlowProvider);
    final error = flow.error;
    return Column(
      key: const ValueKey('ask-ai-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.xs, t.spacing.sm),
          child: Row(
            children: [
              Icon(Icons.auto_awesome, color: t.color.border.accent),
              SizedBox(width: t.spacing.sm),
              Expanded(child: Text('Ask AI', style: Theme.of(context).textTheme.titleMedium)),
              AppIconButton(
                key: const ValueKey('ask-ai-full'),
                icon: Icons.open_in_full,
                tooltip: 'Open full page',
                onPressed: () {
                  onClose?.call();
                  context.go('/ai');
                },
              ),
              AppIconButton(
                key: const ValueKey('ask-ai-close'),
                icon: Icons.close,
                tooltip: 'Close',
                onPressed: onClose,
              ),
            ],
          ),
        ),
        Divider(height: t.borderWidth.hairline, color: t.color.border.subtle),
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(t.spacing.md),
            children: [
              if (error != null) ...[
                InlineAlert(
                  message: aiErrorMessage(l, error),
                  actionLabel: l.ai_dismiss,
                  onAction: () => ref.read(aiFlowProvider.notifier).dismissError(),
                ),
                SizedBox(height: t.spacing.md),
              ],
              const AiChatPanel(key: ValueKey('ask-ai-chat')),
              if (flow.mapping != null) ...[SizedBox(height: t.spacing.md), const AiMappingCard()],
              if (flow.preview != null) ...[SizedBox(height: t.spacing.md), const AiPreviewCard()],
              if (flow.result != null) ...[SizedBox(height: t.spacing.md), const AiResultCard()],
            ],
          ),
        ),
      ],
    );
  }
}

/// Opens Ask AI where it fits: the side panel on wide screens, a sheet on a phone.
void openAskAi(BuildContext context, WidgetRef ref, {required bool narrow}) {
  if (!narrow) {
    final open = ref.read(askAiOpenProvider.notifier);
    open.state = !open.state;
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => FractionallySizedBox(
      heightFactor: AskAiTokens.sheetHeight,
      child: AskAiPanel(onClose: () => Navigator.of(sheet).pop()),
    ),
  );
}

/// The side panel beside the page, on tablet and web.
class AskAiSidePanel extends ConsumerWidget {
  const AskAiSidePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return Container(
      width: AskAiTokens.panelWidth,
      decoration: BoxDecoration(
        color: t.solid(t.color.background.surface),
        border: Border(left: BorderSide(color: t.color.border.subtle, width: t.borderWidth.hairline)),
      ),
      child: AskAiPanel(onClose: () => ref.read(askAiOpenProvider.notifier).state = false),
    );
  }
}
