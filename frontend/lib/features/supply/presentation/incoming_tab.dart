import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../data/supply_repository.dart';
import '../domain/supply_rules.dart';
import 'indent_card.dart';
import 'indent_detail_dialog.dart';
import 'supplier_dialogs.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

enum _Filter { action, onTheWay, done, all }

/// Runs [action] on the supplier's side of [i]: loads its lines, opens the
/// dialog and refreshes after. Shared by the Incoming tab and the board.
Future<void> supplierAction(
  BuildContext context,
  WidgetRef ref,
  Indent i,
  Future<Indent?> Function(BuildContext, Indent) open,
  String Function(String number) toast,
) async {
  final l = context.supL10n;
  try {
    final detail = await ref.read(supplyRepositoryProvider).indent(i.id);
    if (!context.mounted) return;
    final done = await open(context, detail);
    if (done == null || !context.mounted) return;
    refreshSupply(ref);
    showAppToast(context, toast(done.number));
  } catch (e) {
    if (context.mounted) showAppToast(context, supErrorMessage(l, e));
  }
}

/// Supplier actions of one indent (Accept, Reject, Dispatch), as buttons.
List<Widget> supplierActions(BuildContext context, WidgetRef ref, Indent i, {required bool canEdit, String keyPrefix = 'sup-in'}) {
  final l = context.supL10n;
  if (!canEdit) return const [];
  return [
    if (i.status == IndentStatus.submitted) ...[
      AppButton(
        key: ValueKey('$keyPrefix-accept-${i.id}'),
        label: l.sup_accept,
        size: AppControlSize.sm,
        variant: AppButtonVariant.primary,
        onPressed: () => supplierAction(context, ref, i, showAcceptDialog, l.sup_toast_accepted),
      ),
      AppButton(
        key: ValueKey('$keyPrefix-reject-${i.id}'),
        label: l.sup_reject,
        size: AppControlSize.sm,
        variant: AppButtonVariant.danger,
        onPressed: () => supplierAction(context, ref, i, showRejectDialog, l.sup_toast_rejected),
      ),
    ],
    if (i.status == IndentStatus.accepted)
      AppButton(
        key: ValueKey('$keyPrefix-dispatch-${i.id}'),
        label: l.sup_dispatch,
        size: AppControlSize.sm,
        variant: AppButtonVariant.primary,
        onPressed: () => supplierAction(context, ref, i, showDispatchDialog, l.sup_toast_dispatched),
      ),
  ];
}

/// Supply > Incoming: what other outlets asked this one for.
class IncomingTab extends ConsumerStatefulWidget {
  const IncomingTab({super.key});

  @override
  ConsumerState<IncomingTab> createState() => _IncomingTabState();
}

class _IncomingTabState extends ConsumerState<IncomingTab> {
  _Filter _filter = _Filter.action;

  String _label(_Filter f) {
    final l = context.supL10n;
    return switch (f) {
      _Filter.action => l.sup_filter_action,
      _Filter.onTheWay => l.sup_filter_on_the_way,
      _Filter.done => l.sup_filter_done,
      _Filter.all => l.sup_filter_all,
    };
  }

  bool _matches(Indent i) => switch (_filter) {
        _Filter.action => indentNeedsSupplier(i.status),
        _Filter.onTheWay => i.status == IndentStatus.dispatched,
        _Filter.done => indentIsClosed(i.status),
        _Filter.all => i.status != IndentStatus.draft,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.supplyDispatch, AccessLevel.edit);
    final async = ref.watch(indentsInProvider);
    return SupScroll(
      children: [
        Text(l.sup_incoming_hint, style: Theme.of(context).textTheme.bodySmall),
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final f in _Filter.values)
              PosChoiceChip(
                key: ValueKey('sup-in-filter-${f.name}'),
                label: _label(f),
                selected: _filter == f,
                onTap: () => setState(() => _filter = f),
              ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        SupAsync<List<Indent>>(
          value: async,
          onRetry: () => ref.invalidate(indentsInProvider),
          builder: (all) {
            final rows = [for (final i in all) if (_matches(i)) i];
            if (rows.isEmpty) {
              return EmptyState(
                key: const ValueKey('sup-in-empty'),
                title: l.sup_incoming_empty,
                message: l.sup_incoming_empty_hint,
                icon: Icons.inbox_outlined,
              );
            }
            return Column(
              children: [
                for (final i in rows)
                  KeyedSubtree(
                    key: ValueKey('sup-in-row-${i.id}'),
                    child: IndentCard(
                      indent: i,
                      counterpart: i.toOutletName,
                      onTap: () => showIndentDetailDialog(context, i.id),
                      actions: [
                        ...supplierActions(context, ref, i, canEdit: canEdit),
                        AppButton(
                          key: ValueKey('sup-in-view-${i.id}'),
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
