import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../data/supply_repository.dart';
import 'indent_card.dart';
import 'indent_detail_dialog.dart';
import 'new_request_dialog.dart';
import 'receive_dialog.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens "New request" and reports the result with a toast. Shared by the
/// tab and the screen header.
Future<void> startNewRequest(BuildContext context, WidgetRef ref, {Indent? existing}) async {
  final saved = await showNewRequestDialog(context, existing: existing);
  if (saved == null || !context.mounted) return;
  refreshSupply(ref);
  final l = context.supL10n;
  showAppToast(
    context,
    saved.status == IndentStatus.submitted ? l.sup_toast_submitted(saved.number) : l.sup_toast_draft_saved(saved.number),
  );
}

/// Supply > Requests: what this outlet asked other outlets for.
class RequestsTab extends ConsumerWidget {
  const RequestsTab({super.key});

  Future<void> _submit(BuildContext context, WidgetRef ref, Indent i) async {
    final l = context.supL10n;
    try {
      final done = await ref.read(supplyRepositoryProvider).submit(i.id);
      refreshSupply(ref);
      if (context.mounted) showAppToast(context, l.sup_toast_submitted(done.number));
    } catch (e) {
      if (context.mounted) showAppToast(context, supErrorMessage(l, e));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, Indent i) async {
    final l = context.supL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.sup_cancel_request_title(i.number),
      message: l.sup_cancel_request_message,
      confirmLabel: l.sup_cancel_request_confirm,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(supplyRepositoryProvider).cancel(i.id);
      refreshSupply(ref);
      if (context.mounted) showAppToast(context, l.sup_toast_cancelled(i.number));
    } catch (e) {
      if (context.mounted) showAppToast(context, supErrorMessage(l, e));
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Indent i) async {
    final l = context.supL10n;
    try {
      final detail = await ref.read(supplyRepositoryProvider).indent(i.id);
      if (!context.mounted) return;
      await startNewRequest(context, ref, existing: detail);
    } catch (e) {
      if (context.mounted) showAppToast(context, supErrorMessage(l, e));
    }
  }

  Future<void> _receive(BuildContext context, WidgetRef ref, Indent i) async {
    final l = context.supL10n;
    try {
      final detail = await ref.read(supplyRepositoryProvider).indent(i.id);
      if (!context.mounted) return;
      final done = await showReceiveDialog(context, detail);
      if (done == null || !context.mounted) return;
      refreshSupply(ref);
      showAppToast(context, l.sup_toast_received(done.number));
    } catch (e) {
      if (context.mounted) showAppToast(context, supErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.supL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.supplyIndent, AccessLevel.edit);
    final async = ref.watch(indentsOutProvider);
    return SupScroll(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l.sup_requests_hint, style: Theme.of(context).textTheme.bodySmall),
            ),
            if (canEdit)
              AppButton(
                key: const ValueKey('sup-req-new'),
                label: l.sup_new_request,
                icon: Icons.add,
                variant: AppButtonVariant.primary,
                onPressed: () => startNewRequest(context, ref),
              ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        SupAsync<List<Indent>>(
          value: async,
          onRetry: () => ref.invalidate(indentsOutProvider),
          builder: (rows) {
            if (rows.isEmpty) {
              return EmptyState(
                key: const ValueKey('sup-req-empty'),
                title: l.sup_requests_empty,
                message: l.sup_requests_empty_hint,
                icon: Icons.local_shipping_outlined,
              );
            }
            return Column(
              children: [
                for (final i in rows)
                  KeyedSubtree(
                    key: ValueKey('sup-req-row-${i.id}'),
                    child: IndentCard(
                      indent: i,
                      counterpart: i.fromOutletName,
                      onTap: () => showIndentDetailDialog(context, i.id),
                      actions: [
                        if (canEdit && i.status == IndentStatus.draft) ...[
                          AppButton(
                            key: ValueKey('sup-req-edit-${i.id}'),
                            label: l.sup_edit,
                            size: AppControlSize.sm,
                            onPressed: () => _edit(context, ref, i),
                          ),
                          AppButton(
                            key: ValueKey('sup-req-submit-${i.id}'),
                            label: l.sup_submit,
                            size: AppControlSize.sm,
                            variant: AppButtonVariant.primary,
                            onPressed: () => _submit(context, ref, i),
                          ),
                        ],
                        if (canEdit && i.status == IndentStatus.dispatched)
                          AppButton(
                            key: ValueKey('sup-req-receive-${i.id}'),
                            label: l.sup_receive,
                            size: AppControlSize.sm,
                            variant: AppButtonVariant.primary,
                            onPressed: () => _receive(context, ref, i),
                          ),
                        if (canEdit &&
                            (i.status == IndentStatus.draft ||
                                i.status == IndentStatus.submitted ||
                                i.status == IndentStatus.accepted))
                          AppButton(
                            key: ValueKey('sup-req-cancel-${i.id}'),
                            label: l.sup_cancel_request,
                            size: AppControlSize.sm,
                            variant: AppButtonVariant.danger,
                            onPressed: () => _cancel(context, ref, i),
                          ),
                        AppButton(
                          key: ValueKey('sup-req-view-${i.id}'),
                          label: l.sup_view,
                          size: AppControlSize.sm,
                          variant: AppButtonVariant.ghost,
                          onPressed: () => showIndentDetailDialog(context, i.id),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
