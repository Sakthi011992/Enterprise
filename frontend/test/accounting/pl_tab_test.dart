import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/accounting/data/ledger_models.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/pl_tab.dart';

import 'ledger_test_utils.dart';

/// A trial balance that does not balance, to see the warning.
class _SkewedLedger extends MockLedgerRepository {
  @override
  Future<TrialBalance> trialBalance({required String asOf}) async => const TrialBalance(
        asOf: '2026-11-25',
        rows: [
          TrialBalanceRow(code: '1010', name: 'Cash in drawer', type: 'ASSET', debit: '100.00'),
          TrialBalanceRow(code: '4100', name: 'Food sales', type: 'INCOME', credit: '90.00'),
        ],
        totalDebit: '100.00',
        totalCredit: '90.00',
      );
}

/// Fails the first profit and loss call.
class _FlakyPl extends MockLedgerRepository {
  bool _failed = false;

  @override
  Future<PlReport> profitLoss({required String from, required String to}) async {
    if (!_failed) {
      _failed = true;
      throw const ApiError(status: 0, message: 'offline');
    }
    return super.profitLoss(from: from, to: to);
  }
}

Future<MockLedgerRepository> _pump(
  WidgetTester tester, {
  MockLedgerRepository? repo,
  Size size = const Size(1200, 2400),
}) async {
  useLedgerSurface(tester, size);
  final r = repo ?? demoLedger();
  await tester.pumpWidget(ledgerTestApp(child: const ProfitLossTab(), repo: r));
  await ledgerSettle(tester);
  return r;
}

void main() {
  testWidgets('this month lays out income, cost of goods, gross profit with margin, expenses and net profit', (tester) async {
    final repo = await _pump(tester);

    expect(repo.lastPlFrom, '2026-11-01');
    expect(repo.lastPlTo, '2026-11-30');
    expect(ledgerTextOf(tester, 'pl-period'), '1 Nov 2026 to 30 Nov 2026');
    expect(ledgerTextOf(tester, 'pl-compare-period'), 'Compared with 2 Oct 2026 to 31 Oct 2026');

    // Income by account, then the total.
    expect(find.byKey(const ValueKey('pl-row-4100')), findsOneWidget);
    expect(find.byKey(const ValueKey('pl-row-4200')), findsOneWidget);
    expect(find.byKey(const ValueKey('pl-row-4300')), findsOneWidget);
    expect(find.text('Food sales'), findsOneWidget);
    expect(ledgerTextOf(tester, 'pl-total-income'), '₹1,80,000.00');
    expect(ledgerTextOf(tester, 'pl-total-cogs'), '₹54,000.00');
    expect(ledgerTextOf(tester, 'pl-gross-profit'), '₹1,26,000.00');
    expect(ledgerTextOf(tester, 'pl-margin'), 'Gross margin 70.0%');
    expect(ledgerTextOf(tester, 'pl-margin-previous'), 'Previous 60.0%');
    // Expenses by category.
    expect(find.byKey(const ValueKey('pl-row-6010')), findsOneWidget);
    expect(find.text('Utilities'), findsOneWidget);
    expect(find.text('Repairs & maintenance'), findsOneWidget);
    expect(ledgerTextOf(tester, 'pl-total-expenses'), '₹69,030.00');
    expect(ledgerTextOf(tester, 'pl-net-profit'), '₹56,970.00');
  });

  testWidgets('the comparison column shows the previous period, including rows only it has', (tester) async {
    await _pump(tester);

    expect(find.text('This period'), findsOneWidget);
    expect(find.text('Previous period'), findsOneWidget);
    // October income was 50,000 in total; rent (October only) appears with a
    // zero this period.
    expect(
      find.descendant(of: find.byKey(const ValueKey('pl-total-income-row')), matching: find.text('₹50,000.00')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('pl-row-6020')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('pl-row-6020')), matching: find.text('₹25,000.00')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('pl-row-6020')), matching: find.text('₹0.00')), findsOneWidget);
  });

  testWidgets('presets: last month, financial year to date', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'pl-preset-lastMonth');
    expect(repo.lastPlFrom, '2026-10-01');
    expect(repo.lastPlTo, '2026-10-31');
    expect(ledgerTextOf(tester, 'pl-total-income'), '₹50,000.00');
    expect(ledgerTextOf(tester, 'pl-gross-profit'), '₹30,000.00');
    expect(ledgerTextOf(tester, 'pl-margin'), 'Gross margin 60.0%');

    await tapLedgerKey(tester, 'pl-preset-fyToDate');
    expect(repo.lastPlFrom, '2026-04-01');
    expect(repo.lastPlTo, '2026-11-25');
    // 50,000 in October plus 1,80,000 in November.
    expect(ledgerTextOf(tester, 'pl-total-income'), '₹2,30,000.00');

    await tapLedgerKey(tester, 'pl-preset-thisMonth');
    expect(repo.lastPlFrom, '2026-11-01');
    expect(ledgerTextOf(tester, 'pl-total-income'), '₹1,80,000.00');
  });

  testWidgets('custom period reads both dates and refuses a wrong range', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'pl-preset-custom');
    await typeLedger(tester, 'pl-from', '2026-11-19');
    await typeLedger(tester, 'pl-to', '2026-11-18');
    await tapLedgerKey(tester, 'pl-apply');
    expect(find.text('The start date is after the end date'), findsOneWidget);
    expect(repo.lastPlFrom, '2026-11-01');

    await typeLedger(tester, 'pl-to', '2026-11-20');
    await tapLedgerKey(tester, 'pl-apply');
    expect(repo.lastPlFrom, '2026-11-19');
    expect(repo.lastPlTo, '2026-11-20');
    // Repairs 4,500 on the 19th, ice supplier 1,800 and cash short 330 on the 20th.
    expect(ledgerTextOf(tester, 'pl-total-expenses'), '₹6,630.00');
  });

  testWidgets('trial balance: debits equal credits', (tester) async {
    await _pump(tester);

    await tapLedgerKey(tester, 'pl-view-trial');

    expect(find.text('Debits equal credits'), findsOneWidget);
    expect(find.byKey(const ValueKey('tb-unbalanced')), findsNothing);
    final debit = ledgerTextOf(tester, 'tb-total-debit');
    expect(debit, ledgerTextOf(tester, 'tb-total-credit'));
    expect(debit, isNotEmpty);
    expect(find.byKey(const ValueKey('tb-row-1030')), findsOneWidget);
    expect(find.text('Trial balance as of 25 Nov 2026'), findsOneWidget);
  });

  testWidgets('trial balance for an earlier date leaves out later postings and still balances', (tester) async {
    await _pump(tester);
    await tapLedgerKey(tester, 'pl-view-trial');

    expect(find.byKey(const ValueKey('tb-row-6110')), findsOneWidget);
    await typeLedger(tester, 'tb-asof', '2026-10-31');
    await tapLedgerKey(tester, 'tb-apply');

    expect(find.byKey(const ValueKey('tb-row-6110')), findsNothing);
    expect(find.byKey(const ValueKey('tb-balanced')), findsOneWidget);
    expect(find.text('Trial balance as of 31 Oct 2026'), findsOneWidget);

    await typeLedger(tester, 'tb-asof', 'tomorrow');
    await tapLedgerKey(tester, 'tb-apply');
    expect(find.text('Enter a date as YYYY-MM-DD'), findsOneWidget);
  });

  testWidgets('a trial balance that does not balance is flagged with the difference', (tester) async {
    await _pump(tester, repo: _SkewedLedger());

    await tapLedgerKey(tester, 'pl-view-trial');

    expect(find.byKey(const ValueKey('tb-balanced')), findsNothing);
    expect(find.text('Out of balance by ₹10.00'), findsOneWidget);
  });

  testWidgets('switching back to profit and loss keeps the chosen period', (tester) async {
    final repo = await _pump(tester);
    await tapLedgerKey(tester, 'pl-preset-lastMonth');
    await tapLedgerKey(tester, 'pl-view-trial');
    await tapLedgerKey(tester, 'pl-view-pl');

    expect(repo.lastPlFrom, '2026-10-01');
    expect(ledgerTextOf(tester, 'pl-total-income'), '₹50,000.00');
  });

  testWidgets('phone width lays out without overflow', (tester) async {
    await _pump(tester, size: const Size(400, 2400));

    expect(ledgerTextOf(tester, 'pl-net-profit'), '₹56,970.00');
    expect(tester.takeException(), isNull);
    await tapLedgerKey(tester, 'pl-view-trial');
    expect(find.byKey(const ValueKey('tb-balanced')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failing report shows a retry that works', (tester) async {
    await _pump(tester, repo: _FlakyPl());

    expect(find.text('Couldn’t reach the server. Check your connection.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await ledgerSettle(tester);
    expect(ledgerTextOf(tester, 'pl-net-profit'), '₹56,970.00');
  });
}
