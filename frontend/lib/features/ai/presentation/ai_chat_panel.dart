import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/ui.dart';
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_l10n.dart';

/// The thread, the attached files, quick actions and the composer.
class AiChatPanel extends ConsumerStatefulWidget {
  const AiChatPanel({super.key});

  @override
  ConsumerState<AiChatPanel> createState() => _AiChatPanelState();
}

class _AiChatPanelState extends ConsumerState<AiChatPanel> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send([String? override]) async {
    final text = override ?? _text.text;
    final ok = await ref.read(aiFlowProvider.notifier).send(text);
    if (ok && override == null && mounted) {
      _text.clear();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.aiL10n;
    final t = context.tokens;
    final flow = ref.watch(aiFlowProvider);
    final canSend = !flow.busy && (_text.text.trim().isNotEmpty || flow.pendingFiles.isNotEmpty);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (flow.messages.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.md),
              child: Text(
                l.ai_thread_empty,
                key: const ValueKey('ai-thread-empty'),
                style: TextStyle(color: t.color.content.secondary),
              ),
            )
          else
            for (var i = 0; i < flow.messages.length; i++) ...[
              _Bubble(key: ValueKey('ai-msg-$i'), message: flow.messages[i]),
              SizedBox(height: t.spacing.sm),
            ],
          if (flow.pendingFiles.isNotEmpty) ...[
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [for (final f in flow.pendingFiles) _FileChip(file: f)],
            ),
            SizedBox(height: t.spacing.sm),
          ],
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              ActionChip(
                key: const ValueKey('ai-qa-floor'),
                avatar: const Icon(Icons.dashboard_customize_outlined, size: 18),
                label: Text(l.ai_qa_floor),
                onPressed: () => context.go('/settings/floor'),
              ),
              ActionChip(
                key: const ValueKey('ai-qa-theme'),
                avatar: const Icon(Icons.palette_outlined, size: 18),
                label: Text('${l.ai_qa_theme} · ${l.ai_qa_soon}'),
                onPressed: null,
              ),
              ActionChip(
                key: const ValueKey('ai-qa-translate'),
                avatar: const Icon(Icons.translate, size: 18),
                label: Text(l.ai_qa_translate),
                onPressed: flow.busy ? null : () => _send(l.ai_qa_translate_msg),
              ),
              ActionChip(
                key: const ValueKey('ai-qa-queue'),
                avatar: const Icon(Icons.groups_2_outlined, size: 18),
                label: Text(l.ai_qa_queue),
                onPressed: () => context.go('/settings/queue'),
              ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Container(
            padding: EdgeInsets.all(t.spacing.sm),
            decoration: BoxDecoration(
              border: Border.all(color: t.color.border.standard, style: BorderStyle.solid),
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Row(
              children: [
                Icon(Icons.upload_file_outlined, color: t.color.content.secondary),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: Text(l.ai_drop_hint, style: TextStyle(color: t.color.content.secondary)),
                ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('ai-input'),
            label: l.ai_msg_hint,
            controller: _text,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => canSend ? _send() : null,
          ),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              AppButton(
                key: const ValueKey('ai-attach'),
                label: l.ai_attach,
                icon: Icons.attach_file,
                onPressed: flow.busy ? null : () => ref.read(aiFlowProvider.notifier).attach(),
              ),
              AppButton(
                key: const ValueKey('ai-send'),
                label: l.ai_send,
                icon: Icons.send,
                variant: AppButtonVariant.primary,
                loading: flow.busy,
                onPressed: canSend ? _send : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FileChip extends ConsumerWidget {
  const _FileChip({required this.file});

  final AiFileRef file;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final sub = file.sheets.isEmpty ? file.kind : l.ai_file_rows(file.sheets.first.rowCount);
    return Container(
      key: ValueKey('ai-file-${file.id}'),
      padding: EdgeInsets.only(left: t.spacing.sm, right: t.spacing.xs),
      decoration: BoxDecoration(
        border: Border.all(color: t.color.border.standard),
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.description_outlined, size: 18),
          SizedBox(width: t.spacing.xs),
          Flexible(child: Text('${file.name} · $sub', overflow: TextOverflow.ellipsis)),
          IconButton(
            key: ValueKey('ai-file-remove-${file.id}'),
            tooltip: l.ai_remove_file,
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => ref.read(aiFlowProvider.notifier).removePending(file.id),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({super.key, required this.message});

  final AiMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final user = message.isUser;
    final fg = user ? t.color.content.onInverse : t.color.content.primary;
    final csId = message.changeSetId;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          padding: EdgeInsets.all(t.spacing.md),
          decoration: BoxDecoration(
            color: user ? t.color.background.inverse : t.color.background.surface,
            borderRadius: BorderRadius.circular(t.radius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.attachments.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(bottom: t.spacing.xs),
                  child: Wrap(spacing: t.spacing.xs, children: [
                    for (final a in message.attachments)
                      Chip(
                        avatar: const Icon(Icons.description_outlined, size: 16),
                        label: Text(a),
                        visualDensity: VisualDensity.compact,
                      ),
                  ]),
                ),
              if (message.text.isNotEmpty) Text(message.text, style: TextStyle(color: fg)),
              if (csId != null) ...[
                SizedBox(height: t.spacing.sm),
                AppButton(
                  key: ValueKey('ai-review-$csId'),
                  label: l.ai_review_proposal,
                  icon: Icons.fact_check_outlined,
                  onPressed: () => ref.read(aiFlowProvider.notifier).open(csId),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
