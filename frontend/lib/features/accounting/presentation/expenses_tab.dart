import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../data/accounting_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';
import 'expense_dialog.dart';

/// Expenses tab: the week's expenses with category chips, receipt status and
/// edit / delete. The header's Record expense button opens the same dialog.
class ExpensesTab extends StatelessWidget {
  const ExpensesTab({super.key});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.all(context.tokens.spacing.md),
        child: const ExpensesPanel(),
      );
}

enum ExpenseRange { thisWeek, lastWeek, thisMonth }

/// The expenses card. [embedded] is the copy under the Z table on the Day
/// close tab, titled "Expenses this week".
class ExpensesPanel extends ConsumerStatefulWidget {
  const ExpensesPanel({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ExpensesPanel> createState() => _ExpensesPanelState();
}

class _ExpensesPanelState extends ConsumerState<ExpensesPanel> {
  ExpenseRange _range = ExpenseRange.thisWeek;
  String _category = '';
  String _search = '';
  String? _error;

  ExpenseQuery _query(DateTime now) {
    final (from, to) = switch (_range) {
      ExpenseRange.thisWeek => weekRange(now),
      ExpenseRange.lastWeek => weekRange(now, weeksBack: 1),
      ExpenseRange.thisMonth => monthRange(now),
    };
    return ExpenseQuery(from: from, to: to, category: _category);
  }

  void _reload() {
    ref.invalidate(expensesProvider);
    ref.invalidate(zPreviewProvider);
  }

  Future<void> _edit(AccExpense e) async {
    final saved = await showExpenseDialog(context, existing: e);
    if (saved && mounted) {
      _reload();
      showAppToast(context, context.accL10n.acc_exp_saved);
    }
  }

  Future<void> _delete(AccExpense e) async {
    final l = context.accL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.acc_exp_delete_title,
      message: l.acc_exp_delete_body(e.paidTo, accWire(e.amount)),
      confirmLabel: l.acc_exp_delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(accountingRepositoryProvider).deleteExpense(e.id);
      if (!mounted) return;
      setState(() => _error = null);
      _reload();
      showAppToast(context, l.acc_exp_deleted);
    } catch (err) {
      if (mounted) setState(() => _error = accErrorMessage(l, err));
    }
  }

  /// Edit and delete: full access, or a cashier's own-looking drawer expense from today.
  bool _canChange(AccExpense e, DateTime now, {required bool full, required bool limited}) {
    if (full) return true;
    if (!limited) return false;
    return e.paidFrom == PaidFrom.cashDrawer && e.date == dateToWire(now);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final now = ref.watch(accountingClockProvider)();
    final query = _query(now);
    final page = ref.watch(expensesProvider(query));
    final basics = ref.watch(accountingBasicsProvider).valueOrNull ?? const AccountingBasics();
    final full = can(ref, Perm.accountingExpenses, AccessLevel.edit);
    final limited = can(ref, Perm.accountingExpenses, AccessLevel.limited);

    return AppCard(
      key: const ValueKey('acc-expenses-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: t.spacing.md,
            runSpacing: t.spacing.sm,
            children: [
              Text(
                widget.embedded ? l.acc_exp_week_title : l.acc_exp_list_title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(
                    width: 200,
                    child: AppTextField(
                      key: const ValueKey('acc-exp-search'),
                      label: l.acc_exp_search,
                      onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: AppSelect<ExpenseRange>(
                      key: const ValueKey('acc-exp-range'),
                      label: l.acc_exp_range,
                      value: _range,
                      items: [
                        AppSelectItem(ExpenseRange.thisWeek, l.acc_exp_range_week),
                        AppSelectItem(ExpenseRange.lastWeek, l.acc_exp_range_last_week),
                        AppSelectItem(ExpenseRange.thisMonth, l.acc_exp_range_month),
                      ],
                      onChanged: (v) => setState(() => _range = v ?? _range),
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              PosChoiceChip(
                key: const ValueKey('acc-exp-cat-all'),
                label: l.acc_exp_all_categories,
                selected: _category.isEmpty,
                minHeight: 40,
                onTap: () => setState(() => _category = ''),
              ),
              for (final c in basics.categories)
                PosChoiceChip(
                  key: ValueKey('acc-exp-cat-${c.key}'),
                  label: c.name,
                  selected: _category == c.key,
                  minHeight: 40,
                  onTap: () => setState(() => _category = _category == c.key ? '' : c.key),
                ),
            ],
          ),
          if (_error != null) AccErrorLine(_error),
          SizedBox(height: t.spacing.md),
          page.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => ErrorState(message: accErrorMessage(l, e), onRetry: _reload),
            data: (data) {
              final rows = [
                for (final e in data.data)
                  if (_search.isEmpty ||
                      e.paidTo.toLowerCase().contains(_search) ||
                      basics.categoryName(e.category).toLowerCase().contains(_search))
                    e,
              ];
              if (rows.isEmpty) {
                return EmptyState(
                  key: const ValueKey('acc-exp-empty'),
                  title: l.acc_exp_empty_title,
                  message: l.acc_exp_empty_body,
                  icon: Icons.receipt_long_outlined,
                );
              }
              final total = rows.fold<double>(0, (a, e) => a + moneyNum(e.amount));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) => constraints.maxWidth >= accTableMinWidth
                        ? _table(rows, basics, now, full: full, limited: limited)
                        : _cards(rows, basics, now, full: full, limited: limited),
                  ),
                  SizedBox(height: t.spacing.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      l.acc_exp_total(accRupees(total)),
                      key: const ValueKey('acc-exp-total'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _receiptBadge(AccExpense e) {
    final l = context.accL10n;
    return KeyedSubtree(
      key: ValueKey('acc-exp-receipt-${e.id}'),
      child: e.hasReceipt
          ? StatusBadge(label: l.acc_exp_attached, tone: StatusTone.success)
          : StatusBadge(label: l.acc_exp_missing, tone: StatusTone.danger),
    );
  }

  Widget _actions(AccExpense e, DateTime now, {required bool full, required bool limited}) {
    final l = context.accL10n;
    final t = context.tokens;
    if (!_canChange(e, now, full: full, limited: limited)) return const SizedBox.shrink();
    return Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      children: [
        AppButton(
          key: ValueKey('acc-exp-edit-${e.id}'),
          label: l.acc_edit,
          size: AppControlSize.sm,
          onPressed: () => _edit(e),
        ),
        AppButton(
          key: ValueKey('acc-exp-delete-${e.id}'),
          label: l.acc_exp_delete,
          size: AppControlSize.sm,
          variant: AppButtonVariant.danger,
          onPressed: () => _delete(e),
        ),
      ],
    );
  }

  Widget _table(List<AccExpense> rows, AccountingBasics basics, DateTime now,
      {required bool full, required bool limited}) {
    final l = context.accL10n;
    return AppDataTable<AccExpense>(
      key: const ValueKey('acc-exp-table'),
      rows: rows,
      columns: [
        AppColumn(label: l.acc_exp_col_date, width: 90, cell: (e) => Text(accDate(e.date))),
        AppColumn(label: l.acc_exp_col_category, width: 170, cell: (e) => Text(basics.categoryName(e.category))),
        AppColumn(label: l.acc_exp_col_paid_to, cell: (e) => Text(e.paidTo)),
        AppColumn(label: l.acc_exp_col_amount, width: 120, numeric: true, cell: (e) => Text(accWire(e.amount))),
        AppColumn(label: l.acc_exp_col_paid_from, width: 130, cell: (e) => Text(accPaidFromLabel(l, e.paidFrom))),
        AppColumn(label: l.acc_exp_col_receipt, width: 130, cell: _receiptBadge),
        AppColumn(
          label: l.acc_exp_col_actions,
          width: 190,
          cell: (e) => _actions(e, now, full: full, limited: limited),
        ),
      ],
    );
  }

  Widget _cards(List<AccExpense> rows, AccountingBasics basics, DateTime now,
      {required bool full, required bool limited}) {
    final l = context.accL10n;
    final t = context.tokens;
    return Column(
      children: [
        for (final e in rows)
          Container(
            key: ValueKey('acc-exp-card-${e.id}'),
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
                      child: Text(e.paidTo, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Text(accWire(e.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(
                  '${accDate(e.date)} · ${basics.categoryName(e.category)} · ${accPaidFromLabel(l, e.paidFrom)}',
                  style: TextStyle(color: t.color.content.secondary, fontSize: 13),
                ),
                SizedBox(height: t.spacing.sm),
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _receiptBadge(e),
                    _actions(e, now, full: full, limited: limited),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
