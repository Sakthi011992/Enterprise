import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/accounting_providers.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';
import 'day_close_tab.dart';
import 'expense_dialog.dart';
import 'expenses_tab.dart';
import 'payables_tab.dart';
import 'receivables_tab.dart';
import 'bank_recon_tab.dart';
import 'book_selector.dart';
import 'chart_tab.dart';
import 'export_dialog.dart';
import 'ledger_tab.dart';
import 'pl_tab.dart';
import 'x_report_dialog.dart';

/// The tabs of `/accounting`, in the board's order.
enum AccountingTab { dayClose, expenses, ledger, payables, receivables, bank, chart, pnl }

/// `/accounting`: Accounting & day close (board `Accounting`). The header
/// holds Export, X-report and Record expense; the tabs follow the board.
class AccountingScreen extends ConsumerStatefulWidget {
  const AccountingScreen({super.key, this.initialTab});

  /// Tab to open first (`/accounting?tab=payables`). Falls back to the first
  /// tab the user may see.
  final AccountingTab? initialTab;

  /// Reads `?tab=day-close|expenses|ledger|payables|receivables|bank|chart|pl`.
  static AccountingTab? tabFromQuery(String? value) => switch (value) {
        'day-close' => AccountingTab.dayClose,
        'expenses' => AccountingTab.expenses,
        'ledger' => AccountingTab.ledger,
        'payables' => AccountingTab.payables,
        'receivables' => AccountingTab.receivables,
        'bank' => AccountingTab.bank,
        'chart' => AccountingTab.chart,
        'pl' => AccountingTab.pnl,
        _ => null,
      };

  @override
  ConsumerState<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends ConsumerState<AccountingScreen> {
  AccountingTab? _picked;

  String _label(AccountingTab tab) {
    final l = context.accL10n;
    return switch (tab) {
      AccountingTab.dayClose => l.acc_tab_day_close,
      AccountingTab.expenses => l.acc_tab_expenses,
      AccountingTab.ledger => l.acc_tab_ledger,
      AccountingTab.payables => l.acc_tab_payables,
      AccountingTab.receivables => l.acc_tab_receivables,
      AccountingTab.bank => l.acc_tab_bank,
      AccountingTab.chart => l.acc_tab_chart,
      AccountingTab.pnl => l.acc_tab_pnl,
    };
  }

  /// Tabs this user may open. Day close follows `reports.view`, the sub-ledger
  /// tabs their own keys, and the books (ledger, bank, chart, P&L) `accounting.ledger`.
  List<AccountingTab> _allowed() {
    final z = can(ref, Perm.reportsView, AccessLevel.view);
    final exp = can(ref, Perm.accountingExpenses, AccessLevel.view);
    final pay = can(ref, Perm.accountingPayables, AccessLevel.view);
    final rec = can(ref, Perm.accountingReceivables, AccessLevel.view);
    final books = can(ref, Perm.accountingLedger, AccessLevel.view);
    return [
      if (z) AccountingTab.dayClose,
      if (exp) AccountingTab.expenses,
      if (books) AccountingTab.ledger,
      if (pay) AccountingTab.payables,
      if (rec) AccountingTab.receivables,
      if (books) AccountingTab.bank,
      if (books) AccountingTab.chart,
      if (books) AccountingTab.pnl,
    ];
  }

  Future<void> _recordExpense() async {
    final saved = await showExpenseDialog(context);
    if (saved && mounted) {
      ref.invalidate(expensesProvider);
      ref.invalidate(zPreviewProvider);
      showAppToast(context, context.accL10n.acc_exp_saved);
    }
  }

  Future<void> _export() => showAccountingExportDialog(context);

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final allowed = _allowed();
    final canExport = can(ref, Perm.accountingLedger, AccessLevel.edit);
    final canXReport = can(ref, Perm.reportsView, AccessLevel.view);
    final canRecord = can(ref, Perm.accountingExpenses, AccessLevel.limited);
    if (allowed.isEmpty) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.acc_no_access)));
    }
    final wanted = _picked ?? widget.initialTab;
    final tab = wanted != null && allowed.contains(wanted) ? wanted : allowed.first;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l.acc_title,
              breadcrumb: l.acc_breadcrumb,
              actions: [
                if (canExport)
                  AppButton(
                    key: const ValueKey('acc-export'),
                    label: l.acc_export,
                    onPressed: _export,
                  ),
                if (canXReport)
                  AppButton(
                    key: const ValueKey('acc-xreport'),
                    label: l.acc_xreport,
                    onPressed: () => showXReportDialog(context),
                  ),
                if (canRecord)
                  AppButton(
                    key: const ValueKey('acc-record-expense'),
                    label: l.acc_record_expense,
                    variant: AppButtonVariant.primary,
                    onPressed: _recordExpense,
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: AccTabBar<AccountingTab>(
                tabs: [for (final x in allowed) (x, _label(x))],
                selected: tab,
                onSelect: (x) => setState(() => _picked = x),
              ),
            ),
            // phase 9 M-F: the Book dropdown above the report tabs.
            if (tab == AccountingTab.ledger ||
                tab == AccountingTab.payables ||
                tab == AccountingTab.receivables ||
                tab == AccountingTab.pnl)
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
                child: const Align(alignment: Alignment.centerLeft, child: BookSelector()),
              ),
            Expanded(
              child: switch (tab) {
                AccountingTab.dayClose => const DayCloseTab(),
                AccountingTab.expenses => const ExpensesTab(),
                AccountingTab.payables => const PayablesTab(),
                AccountingTab.receivables => const ReceivablesTab(),
                AccountingTab.ledger => const KeyedSubtree(key: ValueKey('acc-tab-ledger'), child: LedgerTab()),
                AccountingTab.bank => const KeyedSubtree(key: ValueKey('acc-tab-bank'), child: BankReconTab()),
                AccountingTab.chart => const KeyedSubtree(key: ValueKey('acc-tab-chart'), child: ChartOfAccountsTab()),
                AccountingTab.pnl => const KeyedSubtree(key: ValueKey('acc-tab-pl'), child: ProfitLossTab()),
              },
            ),
          ],
        ),
      ),
    );
  }
}
