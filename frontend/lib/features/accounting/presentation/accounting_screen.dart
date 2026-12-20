import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/accounting_providers.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';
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
import 'gst_tab.dart';

/// The tabs of `/accounting`. Day close has its own page (`/reports/day-close`).
enum AccountingTab { expenses, payables, receivables, gst, pnl, ledger, bank, chart }

/// The two halves of `/accounting`: everyday money in and out, and the books.
enum AccountingGroup { daily, books }

extension AccountingTabGroup on AccountingTab {
  AccountingGroup get group => switch (this) {
        AccountingTab.expenses || AccountingTab.payables || AccountingTab.receivables => AccountingGroup.daily,
        _ => AccountingGroup.books,
      };
}

/// `/accounting` (board `4. Accounting`): a Daily / Books switch, then the
/// tabs of that half. The header holds Export for CA and Record expense.
class AccountingScreen extends ConsumerStatefulWidget {
  const AccountingScreen({super.key, this.initialTab});

  /// Tab to open first (`/accounting?tab=payables`). Falls back to the first
  /// tab the user may see.
  final AccountingTab? initialTab;

  /// Reads `?tab=expenses|payables|receivables|gst|pl|ledger|bank|chart`.
  static AccountingTab? tabFromQuery(String? value) => switch (value) {
        'expenses' => AccountingTab.expenses,
        'payables' => AccountingTab.payables,
        'receivables' => AccountingTab.receivables,
        'gst' => AccountingTab.gst,
        'pl' => AccountingTab.pnl,
        'ledger' => AccountingTab.ledger,
        'bank' => AccountingTab.bank,
        'chart' => AccountingTab.chart,
        _ => null,
      };

  @override
  ConsumerState<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends ConsumerState<AccountingScreen> {
  AccountingTab? _picked;

  /// The tab last opened in each half, so switching back returns to it.
  final Map<AccountingGroup, AccountingTab> _lastIn = {};

  String _label(AccountingTab tab) {
    final l = context.accL10n;
    return switch (tab) {
      AccountingTab.expenses => l.acc_tab_expenses,
      AccountingTab.payables => l.acc_tab_payables,
      AccountingTab.receivables => l.acc_tab_receivables,
      AccountingTab.gst => 'GST',
      AccountingTab.pnl => 'Profit & loss',
      AccountingTab.ledger => l.acc_tab_ledger,
      AccountingTab.bank => 'Bank',
      AccountingTab.chart => l.acc_tab_chart,
    };
  }

  /// Tabs this user may open: the sub-ledger tabs follow their own keys, and
  /// the books (GST, P&L, ledger, bank, chart) `accounting.ledger`.
  List<AccountingTab> _allowed() {
    final exp = can(ref, Perm.accountingExpenses, AccessLevel.view);
    final pay = can(ref, Perm.accountingPayables, AccessLevel.view);
    final rec = can(ref, Perm.accountingReceivables, AccessLevel.view);
    final books = can(ref, Perm.accountingLedger, AccessLevel.view);
    return [
      if (exp) AccountingTab.expenses,
      if (pay) AccountingTab.payables,
      if (rec) AccountingTab.receivables,
      if (books) ...[AccountingTab.gst, AccountingTab.pnl, AccountingTab.ledger, AccountingTab.bank, AccountingTab.chart],
    ];
  }

  void _open(AccountingTab tab) => setState(() {
        _picked = tab;
        _lastIn[tab.group] = tab;
      });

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
    final canRecord = can(ref, Perm.accountingExpenses, AccessLevel.limited);
    if (allowed.isEmpty) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.acc_no_access)));
    }
    final wanted = _picked ?? widget.initialTab;
    final tab = wanted != null && allowed.contains(wanted) ? wanted : allowed.first;
    final groups = {for (final x in allowed) x.group}.toList()..sort((a, b) => a.index.compareTo(b.index));
    final inGroup = [for (final x in allowed) if (x.group == tab.group) x];

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Accounting',
              breadcrumb: l.acc_breadcrumb,
              actions: [
                if (canExport)
                  AppButton(
                    key: const ValueKey('acc-export'),
                    label: 'Export for CA',
                    icon: Icons.download_outlined,
                    onPressed: _export,
                  ),
                if (canRecord)
                  AppButton(
                    key: const ValueKey('acc-record-expense'),
                    label: l.acc_record_expense,
                    icon: Icons.add,
                    variant: AppButtonVariant.primary,
                    onPressed: _recordExpense,
                  ),
              ],
            ),
            if (groups.length > 1)
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AppSegmentedBar(
                    maxWidth: BackOfficeTokens.groupBarWidth,
                    segments: [
                      for (final g in groups)
                        AppSegment(
                          key: ValueKey('acc-group-${g.name}'),
                          label: g == AccountingGroup.daily ? 'Daily' : 'Books',
                          selected: g == tab.group,
                          onTap: () => _open(_lastIn[g] ?? allowed.firstWhere((x) => x.group == g)),
                        ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: AccTabBar<AccountingTab>(
                tabs: [for (final x in inGroup) (x, _label(x))],
                selected: tab,
                onSelect: _open,
              ),
            ),
            // phase 9 M-F: the Book dropdown above the report tabs.
            if (tab == AccountingTab.ledger || tab == AccountingTab.pnl)
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
                child: const Align(alignment: Alignment.centerLeft, child: BookSelector()),
              ),
            Expanded(
              child: switch (tab) {
                AccountingTab.expenses => const ExpensesTab(),
                AccountingTab.payables => const PayablesTab(),
                AccountingTab.receivables => const ReceivablesTab(),
                AccountingTab.gst => const KeyedSubtree(key: ValueKey('acc-tab-gst'), child: GstTab()),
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
