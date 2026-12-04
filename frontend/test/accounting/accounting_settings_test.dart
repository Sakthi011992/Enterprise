import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/accounting_settings_screen.dart';
import 'package:pos_billing/features/tax/data/tax_repository.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'ledger_test_utils.dart';

final _classes = [
  const TaxClass(id: 'tc-food', code: 'FOOD', name: 'Food', rate: 5),
  const TaxClass(id: 'tc-liquor', code: 'LIQ', name: 'Liquor', rate: 18, isLiquor: true),
  const TaxClass(id: 'tc-bev', code: 'BEV', name: 'Beverages', rate: 12),
];

Future<MockLedgerRepository> _pump(WidgetTester tester, {Session? session}) async {
  useLedgerSurface(tester, const Size(1200, 3600));
  final repo = demoLedger();
  await tester.pumpWidget(ledgerTestApp(
    repo: repo,
    session: session,
    overrides: [taxClassesProvider.overrideWith((ref) async => _classes)],
    child: const AccountingSettingsScreen(),
  ));
  await ledgerSettle(tester);
  return repo;
}

void main() {
  testWidgets('shows every field of the accounting config', (tester) async {
    await _pump(tester);

    for (final k in [
      'aset-tax-tc-food',
      'aset-tax-tc-liquor',
      'aset-tax-tc-bev',
      'aset-cat-0',
      'aset-cat-3',
      'aset-fy',
      'aset-terms',
      'aset-tolerance',
      'aset-lock-pin',
      'aset-tally-company',
      'aset-tally-sales',
      'aset-tally-purchase',
    ]) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    expect(tester.widget<TextField>(ledgerFieldIn('aset-terms')).controller!.text, '30');
    expect(tester.widget<TextField>(ledgerFieldIn('aset-tally-company')).controller!.text, 'Pegs & Bottles');
    expect(tester.widget<TextField>(ledgerFieldIn('aset-cat-name-0')).controller!.text, 'Utilities');
  });

  testWidgets('maps tax classes to revenue accounts and saves', (tester) async {
    final repo = await _pump(tester);

    await pickLedgerOption(tester, 'aset-tax-tc-food', '4100 · Food sales');
    await pickLedgerOption(tester, 'aset-tax-tc-liquor', '4200 · Liquor sales');
    await tapLedgerKey(tester, 'aset-save');

    expect(repo.lastSavedConfig!.revenueAccountByTaxClass, {'tc-food': 'a-4100', 'tc-liquor': 'a-4200'});
    expect(find.text('Accounting settings saved'), findsOneWidget);
  });

  testWidgets('adds and removes expense categories', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'aset-cat-remove-1');
    await tapLedgerKey(tester, 'aset-cat-add');
    await typeLedger(tester, 'aset-cat-name-3', 'Staff welfare');
    await pickLedgerOption(tester, 'aset-cat-account-3', '6200 · Staff welfare');
    await tapLedgerKey(tester, 'aset-save');

    final cats = repo.lastSavedConfig!.expenseCategories;
    expect(cats.map((c) => c.key), ['utilities', 'repairs', 'petty_cash', 'staff_welfare']);
    expect(cats.last.accountId, 'a-6200');
  });

  testWidgets('refuses a blank or duplicate category name', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'aset-cat-add');
    await tapLedgerKey(tester, 'aset-save');
    expect(find.text('Enter a category name'), findsOneWidget);
    await typeLedger(tester, 'aset-cat-name-4', 'utilities');
    await tapLedgerKey(tester, 'aset-save');
    expect(find.text('Two categories can’t share a name'), findsOneWidget);
    expect(repo.lastSavedConfig, isNull);
  });

  testWidgets('validates terms, tolerance and Tally voucher types', (tester) async {
    final repo = await _pump(tester);

    await typeLedger(tester, 'aset-terms', '400');
    await typeLedger(tester, 'aset-tolerance', '-5');
    await typeLedger(tester, 'aset-tally-sales', '');
    await tapLedgerKey(tester, 'aset-save');

    expect(find.text('Enter a number from 0 to 365'), findsOneWidget);
    expect(find.text('Enter an amount of 0 or more'), findsOneWidget);
    expect(find.text('This is required'), findsOneWidget);
    expect(repo.lastSavedConfig, isNull);
  });

  testWidgets('saves terms, tolerance, PIN switch, year start and Tally names', (tester) async {
    final repo = await _pump(tester);

    await typeLedger(tester, 'aset-terms', '15');
    await typeLedger(tester, 'aset-tolerance', '50');
    await tapLedgerKey(tester, 'aset-lock-pin');
    await pickLedgerOption(tester, 'aset-fy', 'January');
    await typeLedger(tester, 'aset-tally-company', 'Demo Co');
    await tapLedgerKey(tester, 'aset-save');

    final c = repo.lastSavedConfig!;
    expect(c.defaultPaymentTermsDays, 15);
    expect(c.cashDifferenceTolerance, '50');
    expect(c.lockRequiresPin, isFalse);
    expect(c.financialYearStartMonth, 1);
    expect(c.tallyCompanyName, 'Demo Co');
    expect(c.toJson()['cardFeeAccountKey'], 'BANK_CHARGES');
  });

  testWidgets('shows the server message when the config is refused', (tester) async {
    final repo = await _pump(tester);
    repo.failNext = const ApiError(status: 400, code: 'ACCOUNTING_CONFIG_INVALID', message: 'Category accounts must be expense accounts');

    await tapLedgerKey(tester, 'aset-save');

    expect(find.text('Category accounts must be expense accounts'), findsOneWidget);
  });

  testWidgets('view-only users cannot save', (tester) async {
    await _pump(tester, session: ledgerViewSession());
    expect(ledgerButtonEnabled(tester, 'aset-save'), isFalse);
    expect(tester.widget<Switch>(find.byKey(const ValueKey('aset-lock-pin'))).onChanged, isNull);
  });

  testWidgets('without accounting.ledger the screen says so', (tester) async {
    await _pump(tester, session: testSession(permissions: {Perm.accountingView: grant(AccessLevel.view)}));
    expect(find.text('You can’t see accounting settings'), findsOneWidget);
  });

  testWidgets('cancel restores the saved values', (tester) async {
    await _pump(tester);
    await typeLedger(tester, 'aset-terms', '99');
    await tapLedgerKey(tester, 'aset-cancel');
    expect(tester.widget<TextField>(ledgerFieldIn('aset-terms')).controller!.text, '30');
  });
}
