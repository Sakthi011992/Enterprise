import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/chart_tab.dart';

import 'ledger_test_utils.dart';

Future<MockLedgerRepository> _pump(
  WidgetTester tester, {
  MockLedgerRepository? repo,
  Size size = const Size(1200, 3000),
  bool viewOnly = false,
}) async {
  useLedgerSurface(tester, size);
  final r = repo ?? demoLedger();
  await tester.pumpWidget(ledgerTestApp(
    child: const ChartOfAccountsTab(),
    repo: r,
    session: viewOnly ? ledgerViewSession() : null,
  ));
  await ledgerSettle(tester);
  return r;
}

Finder _row(String code) => find.byKey(ValueKey('coa-row-$code'));

void main() {
  testWidgets('shows the accounts as a tree by type with balances', (tester) async {
    await _pump(tester);

    for (final type in ['ASSET', 'LIABILITY', 'EQUITY', 'INCOME', 'EXPENSE']) {
      expect(find.byKey(ValueKey('coa-section-$type')), findsOneWidget, reason: type);
    }
    expect(find.text('Assets'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('1030 · Bank'), findsOneWidget);
    // 2,25,000 - 25,000 - 10,000 - 62,400 - 4,500.
    expect(ledgerTextOf(tester, 'coa-balance-1030'), '₹1,23,100.00');
    // Oct 40,000 + Nov 1,20,000 food sales.
    expect(ledgerTextOf(tester, 'coa-balance-4100'), '₹1,60,000.00');
    // A group shows the total of what is under it.
    expect(ledgerTextOf(tester, 'coa-balance-4000'), '₹2,30,000.00');
    expect(find.text('Tally: Food Sales'), findsOneWidget);
    // A child sits deeper than its group.
    final group = tester.getTopLeft(find.text('4000 · Income')).dx;
    final child = tester.getTopLeft(find.text('4100 · Food sales')).dx;
    expect(child, greaterThan(group));
  });

  testWidgets('system accounts carry a System badge, others do not', (tester) async {
    await _pump(tester);

    expect(find.descendant(of: _row('1030'), matching: find.text('System')), findsOneWidget);
    expect(find.descendant(of: _row('6200'), matching: find.text('System')), findsNothing);
    expect(find.descendant(of: _row('1000'), matching: find.text('System')), findsNothing);
  });

  testWidgets('groups collapse and expand', (tester) async {
    await _pump(tester);

    expect(_row('1010'), findsOneWidget);
    await tapLedgerKey(tester, 'coa-toggle-1000');
    expect(_row('1010'), findsNothing);
    expect(_row('1000'), findsOneWidget);
    await tapLedgerKey(tester, 'coa-toggle-1000');
    expect(_row('1010'), findsOneWidget);
  });

  testWidgets('adds a sub-account with the next free code and the parent type', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-add-6000');
    expect(find.text('Add sub-account under Operating expenses'), findsOneWidget);
    expect(tester.widget<TextField>(ledgerFieldIn('coa-code')).controller!.text, '6210');
    expect(ledgerTextOf(tester, 'coa-type-fixed'), 'Type: Expenses');

    await typeLedger(tester, 'coa-name', 'Staff uniforms');
    await typeLedger(tester, 'coa-tally', 'Uniforms');
    await tapLedgerKey(tester, 'coa-save');

    final draft = repo.lastAccountDraft!;
    expect(draft.code, '6210');
    expect(draft.name, 'Staff uniforms');
    expect(draft.type, 'EXPENSE');
    expect(draft.parentId, 'a-6000');
    expect(draft.tallyName, 'Uniforms');
    expect(find.text('Added Staff uniforms'), findsOneWidget);
    expect(_row('6210'), findsOneWidget);
  });

  testWidgets('a duplicate code and an empty name are refused before any call', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-add-6000');
    await typeLedger(tester, 'coa-code', '6010');
    await tapLedgerKey(tester, 'coa-save');
    expect(find.text('That account code is already used'), findsOneWidget);
    expect(find.text('Enter a name'), findsOneWidget);

    await typeLedger(tester, 'coa-code', '');
    await tapLedgerKey(tester, 'coa-save');
    expect(find.text('Enter a code without spaces'), findsOneWidget);
    expect(repo.lastAccountDraft, isNull);
  });

  testWidgets('a server code clash is mapped to a message', (tester) async {
    final repo = await _pump(tester);
    await tapLedgerKey(tester, 'coa-add-6000');
    await typeLedger(tester, 'coa-name', 'Staff uniforms');
    repo.failNext = const ApiError(status: 409, code: 'ACCOUNT_CODE_EXISTS', message: 'raw');

    await tapLedgerKey(tester, 'coa-save');

    expect(find.text('That account code is already used'), findsOneWidget);
    expect(find.byKey(const ValueKey('coa-error')), findsOneWidget);
  });

  testWidgets('edits the name of a custom account and may change its type', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-edit-6200');
    expect(find.byKey(const ValueKey('coa-type')), findsOneWidget);
    expect(find.byKey(const ValueKey('coa-system-note')), findsNothing);
    await typeLedger(tester, 'coa-name', 'Staff welfare & training');
    await tapLedgerKey(tester, 'coa-save');

    expect(repo.lastAccountChanges, {'name': 'Staff welfare & training'});
    expect(find.text('Saved Staff welfare & training'), findsOneWidget);
    expect(find.text('6200 · Staff welfare & training'), findsOneWidget);
  });

  testWidgets('a custom account can be deactivated when its balance is zero', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-edit-6200');
    expect(find.byKey(const ValueKey('coa-balance-note')), findsNothing);
    await tapLedgerKey(tester, 'coa-active');
    await tapLedgerKey(tester, 'coa-save');

    expect(repo.lastAccountChanges, {'active': false});
    expect(find.descendant(of: _row('6200'), matching: find.text('Inactive')), findsOneWidget);
  });

  testWidgets('a system account keeps its type, can be renamed and given a Tally name', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-edit-1030');
    expect(find.byKey(const ValueKey('coa-type')), findsNothing);
    expect(ledgerTextOf(tester, 'coa-type-fixed'), 'Type: Assets');
    expect(find.byKey(const ValueKey('coa-system-note')), findsOneWidget);
    // It has a balance, so it can't be switched off either.
    expect(find.byKey(const ValueKey('coa-balance-note')), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const ValueKey('coa-active'))).onChanged, isNull);

    await typeLedger(tester, 'coa-tally', 'HDFC Bank');
    await tapLedgerKey(tester, 'coa-save');

    expect(repo.lastAccountChanges, {'tallyName': 'HDFC Bank'});
    expect(find.text('Tally: HDFC Bank'), findsOneWidget);
  });

  testWidgets('saving without changes closes the dialog and sends nothing', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-edit-6200');
    await tapLedgerKey(tester, 'coa-save');

    expect(repo.lastAccountChanges, isNull);
    expect(find.byKey(const ValueKey('coa-save')), findsNothing);
  });

  testWidgets('server refusals for postings and balances are mapped', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'coa-edit-6200');
    await typeLedger(tester, 'coa-name', 'Welfare');
    repo.failNext = const ApiError(status: 409, code: 'ACCOUNT_HAS_POSTINGS', message: 'raw');
    await tapLedgerKey(tester, 'coa-save');
    expect(find.text('An account with postings can’t change type'), findsOneWidget);

    repo.failNext = const ApiError(status: 409, code: 'SYSTEM_ACCOUNT', message: 'raw');
    await tapLedgerKey(tester, 'coa-save');
    expect(find.text('System accounts keep their type and can’t be deleted'), findsOneWidget);
  });

  testWidgets('view-only users see no add or edit buttons', (tester) async {
    await _pump(tester, viewOnly: true);

    expect(_row('1030'), findsOneWidget);
    expect(find.byKey(const ValueKey('coa-add-6000')), findsNothing);
    expect(find.byKey(const ValueKey('coa-edit-6200')), findsNothing);
  });

  testWidgets('phone width uses two line rows without overflow', (tester) async {
    await _pump(tester, size: const Size(400, 3000));

    expect(_row('1030'), findsOneWidget);
    expect(find.text('₹1,23,100.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
