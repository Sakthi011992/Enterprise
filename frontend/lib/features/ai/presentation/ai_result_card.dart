import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_l10n.dart';

/// Summary of an applied change set: counts, copyable invite links for imported staff, and Undo.
class AiResultCard extends ConsumerWidget {
  const AiResultCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.aiL10n;
    final t = context.tokens;
    final flow = ref.watch(aiFlowProvider);
    final ctrl = ref.read(aiFlowProvider.notifier);
    final r = flow.result;
    final setId = flow.resultSetId;
    if (r == null) return const SizedBox.shrink();
    final partial = r.status == AiStatus.partiallyApplied;

    return AppCard(
      title: flow.undone ? l.ai_result_title_undone : (partial ? l.ai_result_title_partial : l.ai_result_title),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.ai_result_summary(r.applied, r.skipped, r.failed),
            key: const ValueKey('ai-result-summary'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (flow.undone) ...[
            SizedBox(height: t.spacing.sm),
            Text(l.ai_result_undone, key: const ValueKey('ai-undone'), style: TextStyle(color: t.color.content.secondary)),
          ],
          if (r.inviteLinks.isNotEmpty && !flow.undone) ...[
            SizedBox(height: t.spacing.md),
            Text(l.ai_invite_title, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: t.spacing.xs),
            Text(l.ai_invite_note, style: TextStyle(color: t.color.content.secondary)),
            SizedBox(height: t.spacing.sm),
            for (var i = 0; i < r.inviteLinks.length; i++)
              Container(
                key: ValueKey('ai-invite-$i'),
                padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: t.color.border.subtle))),
                child: Row(children: [
                  Expanded(
                    flex: 2,
                    child: Text(r.inviteLinks[i].name, overflow: TextOverflow.ellipsis),
                  ),
                  Expanded(
                    flex: 5,
                    child: Text(
                      r.inviteLinks[i].url,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.color.content.secondary),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('ai-copy-link-$i'),
                    tooltip: l.ai_copy,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: r.inviteLinks[i].url));
                      if (context.mounted) showAppToast(context, l.ai_copied);
                    },
                  ),
                ]),
              ),
            SizedBox(height: t.spacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                key: const ValueKey('ai-copy-all'),
                label: l.ai_copy_all,
                icon: Icons.copy_all_outlined,
                onPressed: () async {
                  final text = [for (final x in r.inviteLinks) '${x.name}: ${x.url}'].join('\n');
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) showAppToast(context, l.ai_copied);
                },
              ),
            ),
          ],
          SizedBox(height: t.spacing.md),
          Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: [
            if (!flow.undone && setId != null)
              AppButton(
                key: const ValueKey('ai-undo'),
                label: l.ai_result_undo,
                icon: Icons.undo,
                loading: flow.busy,
                onPressed: flow.busy
                    ? null
                    : () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: l.ai_undo_title,
                          message: l.ai_undo_message,
                          confirmLabel: l.ai_undo_confirm,
                          destructive: true,
                        );
                        if (!ok || !context.mounted) return;
                        await ctrl.undo(setId);
                      },
              ),
            AppButton(
              key: const ValueKey('ai-result-done'),
              label: l.ai_done,
              variant: AppButtonVariant.primary,
              onPressed: ctrl.closeWork,
            ),
          ]),
        ],
      ),
    );
  }
}
