import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';
import 'payables_dialogs.dart';

/// Payables tab: vendor bills with status, due date and an ageing summary;
/// bill detail with GST edit, and the Pay bills dialog.
class PayablesTab extends ConsumerStatefulWidget {
  const PayablesTab({super.key});

  @override
  ConsumerState<PayablesTab> createState() => _PayablesTabState();
}

class _PayablesTabState extends ConsumerState<PayablesTab> {
  /// Empty is all statuses.
  String _status = '';

  void _reload() => ref.invalidate(billsProvider);

  Future<void> _open(AccBill b, List<AccBill> all) async {
    final result = await showBillDetailDialog(context, b.id);
    if (!mounted) return;
    if (result == BillDialogResult.changed) _reload();
    if (result == BillDialogResult.pay) await _pay(all, billId: b.id);
  }

  Future<void> _pay(List<AccBill> all, {String? billId}) async {
    final paid = await showPayBillsDialog(context, bills: all, billId: billId);
    if (paid && mounted) {
      _reload();
      showAppToast(context, context.accL10n.acc_pay_done);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final list = ref.watch(billsProvider(_status));
    final now = ref.watch(accountingClockProvider)();
    final canPay = can(ref, Perm.accountingPayables, AccessLevel.edit);

    return SingleChildScrollView(
      padding: EdgeInsets.all(t.spacing.md),
      child: list.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => ErrorState(message: accErrorMessage(l, e), onRetry: _reload),
        data: (data) {
          final payable = data.data.any((b) => !b.isSettled && b.outstanding > 0);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                key: const ValueKey('acc-ageing-card'),
                title: l.acc_ap_ageing_title,
                actions: [
                  Text(
                    l.acc_ap_outstanding(accRupees(data.ageing.total)),
                    key: const ValueKey('acc-ap-outstanding'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
                child: AccAgeingStrip(ageing: data.ageing, keyPrefix: 'acc-ap-age'),
              ),
              SizedBox(height: t.spacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: t.spacing.md,
                      runSpacing: t.spacing.sm,
                      children: [
                        Text(l.acc_ap_bills_title, style: Theme.of(context).textTheme.titleMedium),
                        Wrap(
                          spacing: t.spacing.sm,
                          runSpacing: t.spacing.sm,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            SizedBox(
                              width: 220,
                              child: AppSelect<String>(
                                key: const ValueKey('acc-bill-status'),
                                label: l.acc_ap_status,
                                value: _status,
                                items: [
                                  AppSelectItem('', l.acc_ap_status_all),
                                  AppSelectItem(BillStatuses.open, l.acc_bill_open),
                                  AppSelectItem(BillStatuses.partlyPaid, l.acc_bill_partly),
                                  AppSelectItem(BillStatuses.paid, l.acc_bill_paid),
                                ],
                                onChanged: (v) => setState(() => _status = v ?? ''),
                              ),
                            ),
                            if (canPay)
                              AppButton(
                                key: const ValueKey('acc-pay-bills'),
                                label: l.acc_ap_pay_bills,
                                variant: AppButtonVariant.primary,
                                onPressed: payable ? () => _pay(data.data) : null,
                              ),
                          ],
                        ),
                      ],
                    ),
                    SizedBox(height: t.spacing.md),
                    if (data.data.isEmpty)
                      EmptyState(
                        key: const ValueKey('acc-ap-empty'),
                        title: l.acc_ap_empty_title,
                        message: l.acc_ap_empty_body,
                        icon: Icons.request_quote_outlined,
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) => constraints.maxWidth >= accTableMinWidth
                            ? _table(data.data, now)
                            : _cards(data.data, now),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// "Due in 15 days", "3 days overdue" or "Due today"; empty once settled.
  String _dueNote(AccBill b, DateTime now) {
    final l = context.accL10n;
    if (b.isSettled) return '';
    final days = daysPastDue(b.dueDate, now);
    if (days == 0) return l.acc_bill_due_today;
    return days < 0 ? l.acc_bill_due_in(-days) : l.acc_bill_overdue(days);
  }

  Widget _statusBadge(AccBill b) {
    final l = context.accL10n;
    return KeyedSubtree(
      key: ValueKey('acc-bill-status-${b.id}'),
      child: StatusBadge(label: accBillStatusLabel(l, b.status), tone: accBillStatusTone(b.status)),
    );
  }

  Widget _table(List<AccBill> rows, DateTime now) {
    final l = context.accL10n;
    final t = context.tokens;
    return AppDataTable<AccBill>(
      key: const ValueKey('acc-bill-table'),
      rows: rows,
      onRowTap: (b) => _open(b, rows),
      columns: [
        AppColumn(label: l.acc_bill_col_number, width: 120, cell: (b) => Text(b.number)),
        AppColumn(label: l.acc_bill_col_vendor, cell: (b) => Text(b.vendorName)),
        AppColumn(label: l.acc_bill_col_date, width: 90, cell: (b) => Text(accDate(b.billDate))),
        AppColumn(
          label: l.acc_bill_col_due,
          width: 150,
          cell: (b) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(accDate(b.dueDate)),
              Text(
                _dueNote(b, now),
                style: TextStyle(
                  fontSize: 12,
                  color: !b.isSettled && daysPastDue(b.dueDate, now) > 0
                      ? t.color.content.danger
                      : t.color.content.secondary,
                ),
              ),
            ],
          ),
        ),
        AppColumn(label: l.acc_bill_col_total, width: 120, numeric: true, cell: (b) => Text(accWire(b.total))),
        AppColumn(
          label: l.acc_bill_col_outstanding,
          width: 120,
          numeric: true,
          cell: (b) => Text(accRupees(b.outstanding), key: ValueKey('acc-bill-out-${b.id}')),
        ),
        AppColumn(label: l.acc_bill_col_status, width: 120, cell: _statusBadge),
        AppColumn(
          label: l.acc_bill_col_actions,
          width: 100,
          cell: (b) => AppButton(
            key: ValueKey('acc-bill-open-${b.id}'),
            label: l.acc_bill_view,
            size: AppControlSize.sm,
            onPressed: () => _open(b, rows),
          ),
        ),
      ],
    );
  }

  Widget _cards(List<AccBill> rows, DateTime now) {
    final l = context.accL10n;
    final t = context.tokens;
    return Column(
      children: [
        for (final b in rows)
          Container(
            key: ValueKey('acc-bill-card-${b.id}'),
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
                    Expanded(
                      child: Text('${b.number} · ${b.vendorName}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Text(accRupees(b.outstanding), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(
                  [
                    l.acc_bill_card_due(accDate(b.dueDate)),
                    _dueNote(b, now),
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: TextStyle(color: t.color.content.secondary, fontSize: 13),
                ),
                SizedBox(height: t.spacing.sm),
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusBadge(b),
                    AppButton(
                      key: ValueKey('acc-bill-open-${b.id}'),
                      label: l.acc_bill_view,
                      size: AppControlSize.sm,
                      onPressed: () => _open(b, rows),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
