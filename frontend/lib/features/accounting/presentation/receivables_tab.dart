import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';
import 'receivables_dialogs.dart';

/// Receivables & house accounts: customers who may charge a bill to their
/// account, with limit, balance and ageing; statement, settlement, and
/// enabling or limiting an account.
class ReceivablesTab extends ConsumerStatefulWidget {
  const ReceivablesTab({super.key});

  @override
  ConsumerState<ReceivablesTab> createState() => _ReceivablesTabState();
}

class _ReceivablesTabState extends ConsumerState<ReceivablesTab> {
  void _reload() => ref.invalidate(houseAccountsProvider);

  Future<void> _settle(HouseAccount a) async {
    final done = await showSettlementDialog(context, a);
    if (done && mounted) {
      _reload();
      showAppToast(context, context.accL10n.acc_settle_done);
    }
  }

  Future<void> _limit(HouseAccount a) async {
    final done = await showHouseLimitDialog(context, customerId: a.customerId, name: a.name, account: a);
    if (done && mounted) {
      _reload();
      showAppToast(context, context.accL10n.acc_limit_saved);
    }
  }

  Future<void> _add() async {
    final customer = await showCustomerPickerDialog(context);
    if (customer == null || !mounted) return;
    final done = await showHouseLimitDialog(context, customerId: customer.id, name: customer.name);
    if (done && mounted) {
      _reload();
      showAppToast(context, context.accL10n.acc_limit_saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final list = ref.watch(houseAccountsProvider);
    final canEdit = can(ref, Perm.accountingReceivables, AccessLevel.edit);

    return SingleChildScrollView(
      padding: EdgeInsets.all(t.spacing.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: t.spacing.md,
              runSpacing: t.spacing.sm,
              children: [
                Text(l.acc_ar_title, style: Theme.of(context).textTheme.titleMedium),
                if (canEdit)
                  AppButton(
                    key: const ValueKey('acc-ar-add'),
                    label: l.acc_ar_add,
                    icon: Icons.add,
                    onPressed: _add,
                  ),
              ],
            ),
            SizedBox(height: t.spacing.md),
            list.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => ErrorState(message: accErrorMessage(l, e), onRetry: _reload),
              data: (rows) {
                if (rows.isEmpty) {
                  return EmptyState(
                    key: const ValueKey('acc-ar-empty'),
                    title: l.acc_ar_empty_title,
                    message: l.acc_ar_empty_body,
                    icon: Icons.account_balance_wallet_outlined,
                  );
                }
                final total = rows.fold<double>(0, (a, r) => a + r.balanceValue);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        l.acc_ar_total(accRupees(total)),
                        key: const ValueKey('acc-ar-total'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    SizedBox(height: t.spacing.sm),
                    LayoutBuilder(
                      builder: (context, constraints) => constraints.maxWidth >= accTableMinWidth
                          ? _table(rows, canEdit)
                          : _cards(rows, canEdit),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// "Current ₹15,500 · 31–60 ₹26,000": the buckets that hold something.
  String _ageingText(BillAgeing a) {
    final l = context.accL10n;
    final parts = <String>[
      if (moneyNum(a.current) > 0) '${l.acc_age_current} ${accWire(a.current)}',
      if (moneyNum(a.d1to30) > 0) '${l.acc_age_1_30} ${accWire(a.d1to30)}',
      if (moneyNum(a.d31to60) > 0) '${l.acc_age_31_60} ${accWire(a.d31to60)}',
      if (moneyNum(a.d61to90) > 0) '${l.acc_age_61_90} ${accWire(a.d61to90)}',
      if (moneyNum(a.d90plus) > 0) '${l.acc_age_90_plus} ${accWire(a.d90plus)}',
    ];
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  Widget _statusBadge(HouseAccount a) {
    final l = context.accL10n;
    final StatusBadge badge;
    if (!a.enabled) {
      badge = StatusBadge(label: l.acc_ar_disabled, tone: StatusTone.neutral);
    } else if (a.overLimit) {
      badge = StatusBadge(label: l.acc_ar_over_limit, tone: StatusTone.danger);
    } else {
      badge = StatusBadge(label: l.acc_ar_active, tone: StatusTone.success);
    }
    return KeyedSubtree(key: ValueKey('acc-ar-status-${a.customerId}'), child: badge);
  }

  String _headroomText(HouseAccount a) {
    final l = context.accL10n;
    final h = a.headroom;
    if (h == null) return l.acc_ar_no_limit;
    return h < 0 ? l.acc_ar_over_by(accRupees(-h)) : l.acc_ar_available(accRupees(h));
  }

  Widget _actions(HouseAccount a, bool canEdit) {
    final l = context.accL10n;
    final t = context.tokens;
    return Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      children: [
        AppButton(
          key: ValueKey('acc-ar-statement-${a.customerId}'),
          label: l.acc_ar_statement,
          size: AppControlSize.sm,
          onPressed: () => showStatementDialog(context, a),
        ),
        if (canEdit && a.balanceValue > 0)
          AppButton(
            key: ValueKey('acc-ar-settle-${a.customerId}'),
            label: l.acc_ar_settle,
            size: AppControlSize.sm,
            variant: AppButtonVariant.primary,
            onPressed: () => _settle(a),
          ),
        if (canEdit)
          AppButton(
            key: ValueKey('acc-ar-limit-${a.customerId}'),
            label: l.acc_ar_limit,
            size: AppControlSize.sm,
            onPressed: () => _limit(a),
          ),
      ],
    );
  }

  Widget _table(List<HouseAccount> rows, bool canEdit) {
    final l = context.accL10n;
    final t = context.tokens;
    return AppDataTable<HouseAccount>(
      key: const ValueKey('acc-ar-table'),
      rows: rows,
      columns: [
        AppColumn(label: l.acc_ar_col_customer, cell: (a) => Text(a.name)),
        AppColumn(
          label: l.acc_ar_col_limit,
          width: 110,
          numeric: true,
          cell: (a) => Text(a.creditLimit == null ? '—' : accWire(a.creditLimit)),
        ),
        AppColumn(
          label: l.acc_ar_col_balance,
          width: 150,
          numeric: true,
          cell: (a) => Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(accWire(a.balance), key: ValueKey('acc-ar-balance-${a.customerId}')),
              Text(_headroomText(a), style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
            ],
          ),
        ),
        AppColumn(label: l.acc_ar_col_oldest, width: 100, cell: (a) => Text(accDate(a.oldestUnpaid))),
        AppColumn(label: l.acc_ar_col_ageing, width: 200, cell: (a) => Text(_ageingText(a.ageing))),
        AppColumn(label: l.acc_ar_col_status, width: 110, cell: _statusBadge),
        AppColumn(label: l.acc_ar_col_actions, width: 250, cell: (a) => _actions(a, canEdit)),
      ],
    );
  }

  Widget _cards(List<HouseAccount> rows, bool canEdit) {
    final l = context.accL10n;
    final t = context.tokens;
    return Column(
      children: [
        for (final a in rows)
          Container(
            key: ValueKey('acc-ar-card-${a.customerId}'),
            margin: EdgeInsets.only(bottom: t.spacing.sm),
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text(accWire(a.balance), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(
                  l.acc_ar_card_limit(a.creditLimit == null ? '—' : accWire(a.creditLimit), _headroomText(a)),
                  style: TextStyle(color: t.color.content.secondary, fontSize: 13),
                ),
                SizedBox(height: t.spacing.xs),
                Text(_ageingText(a.ageing), style: TextStyle(color: t.color.content.secondary, fontSize: 13)),
                SizedBox(height: t.spacing.sm),
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusBadge(a),
                    _actions(a, canEdit),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
