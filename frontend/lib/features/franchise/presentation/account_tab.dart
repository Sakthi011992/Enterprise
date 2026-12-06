import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../supply/data/outlet_directory.dart';
import '../../supply/data/supply_models.dart';
import '../../supply/domain/supply_rules.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_models.dart';
import '../data/franchise_providers.dart';
import 'receipt_dialog.dart';

/// Franchise > Statement of account: supply invoices, royalty statements and
/// receipts of one franchise outlet, with a running balance.
class AccountTab extends ConsumerStatefulWidget {
  const AccountTab({super.key});

  @override
  ConsumerState<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends ConsumerState<AccountTab> {
  String? _outletId;

  String _kind(FrAccountRow r) {
    final l = context.supL10n;
    return switch (r.kind) {
      FrKind.supply => l.sup_fr_kind_supply,
      FrKind.statement => l.sup_fr_kind_statement,
      FrKind.receipt => l.sup_fr_kind_receipt,
      _ => r.kind,
    };
  }

  Future<void> _receipt(String outletId, String? balance) async {
    final l = context.supL10n;
    final due = num.tryParse(balance ?? '') ?? 0;
    final saved = await showRecordReceiptDialog(
      context,
      outletId: outletId,
      due: due > 0 ? due : null,
      subtitle: l.sup_fr_receipt_on_account,
    );
    if (saved == true && mounted) {
      refreshFranchise(ref);
      showAppToast(context, l.sup_fr_toast_receipt);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final franchiseSession = ref.watch(currentSupOutletProvider).valueOrNull?.isFranchise ?? false;
    final canEdit = can(ref, Perm.franchiseManage, AccessLevel.edit) && !franchiseSession;
    final outlets = ref.watch(frOutletsProvider).valueOrNull ?? const <SupOutlet>[];
    final outletId = _outletId != null && outlets.any((o) => o.id == _outletId)
        ? _outletId
        : (outlets.isEmpty ? null : outlets.first.id);
    final async = outletId == null ? null : ref.watch(frAccountProvider(outletId));
    return SupScroll(
      children: [
        Text(l.sup_fr_account_hint, style: Theme.of(context).textTheme.bodySmall),
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.md,
          runSpacing: t.spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            if (!franchiseSession && outlets.isNotEmpty)
              SizedBox(
                width: 260,
                child: AppSelect<String>(
                  key: const ValueKey('fr-acct-outlet'),
                  label: l.sup_fr_outlet,
                  value: outletId,
                  items: [for (final o in outlets) AppSelectItem(o.id, o.name)],
                  onChanged: (v) => setState(() => _outletId = v),
                ),
              ),
            if (canEdit && outletId != null)
              AppButton(
                key: const ValueKey('fr-acct-receipt'),
                label: l.sup_fr_record_receipt,
                icon: Icons.payments_outlined,
                onPressed: () => _receipt(outletId, async?.valueOrNull?.balance),
              ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        if (async == null)
          EmptyState(
            key: const ValueKey('fr-acct-no-outlet'),
            title: l.sup_fr_no_outlets,
            message: l.sup_fr_no_outlets_hint,
            icon: Icons.storefront_outlined,
          )
        else
          SupAsync<FrAccount>(
            value: async,
            onRetry: () => ref.invalidate(frAccountProvider(outletId!)),
            builder: (a) {
              if (a.rows.isEmpty) {
                return EmptyState(
                  key: const ValueKey('fr-acct-empty'),
                  title: l.sup_fr_account_empty,
                  icon: Icons.receipt_long_outlined,
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < a.rows.length; i++) _Row(index: i, row: a.rows[i], kind: _kind(a.rows[i])),
                  SizedBox(height: t.spacing.sm),
                  SupCard(
                    child: SupKeyValue(
                      label: l.sup_fr_balance,
                      value: supMoney(a.balance),
                      strong: true,
                      valueKey: const ValueKey('fr-acct-balance'),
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

class _Row extends StatelessWidget {
  const _Row({required this.index, required this.row, required this.kind});

  final int index;
  final FrAccountRow row;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final muted = TextStyle(color: t.color.content.secondary);
    final debit = (num.tryParse(row.debit) ?? 0) > 0;
    final amount = debit ? row.debit : row.credit;
    return Padding(
      key: ValueKey('fr-acct-row-$index'),
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: SupCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(row.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  debit ? supMoney(amount) : '−${supMoney(amount)}',
                  key: ValueKey('fr-acct-amount-$index'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.md,
              runSpacing: t.spacing.xs,
              children: [
                Text(kind, style: muted),
                Text(supShortDate(row.date), style: muted),
                Text(l.sup_fr_row_balance(supMoney(row.balance)),
                    key: ValueKey('fr-acct-balance-$index'), style: muted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
