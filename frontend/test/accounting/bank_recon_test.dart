import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/accounting/data/ledger_models.dart';
import 'package:pos_billing/features/accounting/data/ledger_providers.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/bank_recon_tab.dart';

import 'ledger_test_utils.dart';

Future<MockLedgerRepository> _pump(
  WidgetTester tester, {
  MockLedgerRepository? repo,
  Size size = const Size(1100, 2600),
  bool viewOnly = false,
  BankCsvPicker? picker,
}) async {
  useLedgerSurface(tester, size);
  final r = repo ?? demoLedger();
  await tester.pumpWidget(ledgerTestApp(
    child: const BankReconTab(),
    repo: r,
    session: viewOnly ? ledgerViewSession() : null,
    csvPicker: picker,
  ));
  await ledgerSettle(tester);
  return r;
}

Finder _line(String id) => find.byKey(ValueKey('bank-line-$id'));

void main() {
  testWidgets('lists the unmatched lines first with counts per status', (tester) async {
    await _pump(tester);

    expect(find.text('Unmatched (4)'), findsOneWidget);
    expect(find.text('Matched (1)'), findsOneWidget);
    expect(find.text('Ignored (1)'), findsOneWidget);
    expect(find.text('All (6)'), findsOneWidget);
    for (final id in ['b1', 'b2', 'b3', 'b4']) {
      expect(_line(id), findsOneWidget, reason: id);
    }
    expect(_line('b5'), findsNothing);
    expect(_line('b6'), findsNothing);
    expect(ledgerTextOf(tester, 'bank-amount-b1'), 'Out ₹10,000.00');
    expect(ledgerTextOf(tester, 'bank-amount-b3'), 'In ₹91,610.00');
  });

  testWidgets('shows the best suggestion with its score and the card fee', (tester) async {
    await _pump(tester);

    expect(
      ledgerTextOf(tester, 'bank-suggestion-b1'),
      'Suggested: Vendor payment VP-0019 Sunrise Traders NEFT (100% match)',
    );
    expect(ledgerTextOf(tester, 'bank-suggestion-b2'), 'Suggested: Electricity board Nov (95% match)');
    expect(ledgerTextOf(tester, 'bank-suggestion-b3'), 'Suggested: Day close 20 Nov · EDC card batch (75% match)');
    expect(ledgerTextOf(tester, 'bank-fee-b3'), 'Settlement fee ₹690.00 goes to Bank charges');
    // The unknown line has no suggestion.
    expect(find.byKey(const ValueKey('bank-suggestion-b4')), findsNothing);
  });

  testWidgets('filters by status', (tester) async {
    await _pump(tester);

    await tapLedgerKey(tester, 'bank-filter-matched');
    expect(_line('b5'), findsOneWidget);
    expect(_line('b1'), findsNothing);
    expect(ledgerTextOf(tester, 'bank-matched-b5'), 'Matched to Beer line cleaning');

    await tapLedgerKey(tester, 'bank-filter-ignored');
    expect(_line('b6'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-unmatch-b6')), findsNothing);

    await tapLedgerKey(tester, 'bank-filter-all');
    for (final id in ['b1', 'b2', 'b3', 'b4', 'b5', 'b6']) {
      expect(_line(id), findsOneWidget, reason: id);
    }
  });

  testWidgets('import: picks a CSV, uploads it and reports imported, duplicate and rejected rows', (tester) async {
    const csv = 'Date,Narration,Ref,Withdrawal,Deposit\n'
        '2026-11-24,CHQ DEPOSIT RAJAN,,,5000.00\n'
        '2026-11-16,NEFT SUNRISE TRADERS,NEFT123456,10000.00,0\n'
        'not-a-date,BROKEN,,1,0\n';
    final repo = await _pump(
      tester,
      picker: () async => PickedCsv(name: 'nov.csv', bytes: utf8.encode(csv)),
    );

    await tapLedgerKey(tester, 'bank-import');

    expect(utf8.decode(repo.lastImportBytes!), csv);
    expect(
      find.text('Imported 1 lines, skipped 1 duplicates. Rejected rows: 4: Invalid date or columns.'),
      findsOneWidget,
    );
    expect(find.text('Unmatched (5)'), findsOneWidget);
    expect(find.text('CHQ DEPOSIT RAJAN'), findsOneWidget);
  });

  testWidgets('import: cancelling the picker does nothing', (tester) async {
    final repo = await _pump(tester, picker: () async => null);

    await tapLedgerKey(tester, 'bank-import');

    expect(repo.lastImportBytes, isNull);
    expect(find.byKey(const ValueKey('bank-import-result')), findsNothing);
  });

  testWidgets('import: an unrecognised file shows the server error', (tester) async {
    final repo = demoLedger();
    final r = await _pump(
      tester,
      repo: repo,
      picker: () async => PickedCsv(name: 'x.csv', bytes: utf8.encode('hello')),
    );
    r.failNext = const ApiError(status: 400, code: 'BANK_CSV_UNRECOGNISED', message: 'raw');

    await tapLedgerKey(tester, 'bank-import');

    expect(find.text('That file isn’t a bank statement CSV we recognise'), findsOneWidget);
  });

  testWidgets('match: the best suggestion is preselected and matches exactly', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'bank-match-b1');

    expect(find.byKey(const ValueKey('match-exact')), findsOneWidget);
    expect(ledgerTextOf(tester, 'match-selected-total'), '₹10,000.00');
    expect(ledgerTextOf(tester, 'match-bank-amount'), 'Bank amount: Out ₹10,000.00');
    expect(ledgerButtonEnabled(tester, 'match-confirm'), isTrue);

    await tapLedgerKey(tester, 'match-confirm');

    expect(repo.lastMatch!.id, 'b1');
    expect(repo.lastMatch!.journalLineIds, ['jl-15']);
    expect(find.text('Matched'), findsWidgets);
    expect(find.text('Unmatched (3)'), findsOneWidget);
    expect(_line('b1'), findsNothing);
  });

  testWidgets('match: a selection that does not add up cannot be confirmed', (tester) async {
    await _pump(tester);

    await tapLedgerKey(tester, 'bank-match-b4');
    // Nothing is suggested for the unknown ₹2,340 line.
    expect(find.byKey(const ValueKey('match-empty')), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'match-confirm'), isFalse);

    // The opening balance is a bank debit of ₹2,25,000.
    await tester.tap(find.text('Opening balances'));
    await ledgerSettle(tester);
    expect(ledgerTextOf(tester, 'match-selected-total'), '₹2,25,000.00');
    expect(find.text('Off by ₹2,22,660.00'), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'match-confirm'), isFalse);

    // Unticking leaves nothing selected again.
    await tester.tap(find.text('Opening balances'));
    await ledgerSettle(tester);
    expect(find.byKey(const ValueKey('match-empty')), findsOneWidget);
  });

  testWidgets('match: several ledger lines that add up to the bank amount', (tester) async {
    final repo = demoLedger();
    // Two counter deposits that together are the ₹2,340 on the statement.
    await repo.createJournal(const JournalDraft(date: '2026-11-21', narration: 'Counter deposit A', lines: [
      JournalDraftLine(accountId: 'a-1030', debit: '1000.00'),
      JournalDraftLine(accountId: 'a-4900', credit: '1000.00'),
    ]));
    await repo.createJournal(const JournalDraft(date: '2026-11-21', narration: 'Counter deposit B', lines: [
      JournalDraftLine(accountId: 'a-1030', debit: '1340.00'),
      JournalDraftLine(accountId: 'a-4900', credit: '1340.00'),
    ]));
    await _pump(tester, repo: repo);

    await tapLedgerKey(tester, 'bank-match-b4');
    await tapLedgerKey(tester, 'match-cand-jl-36');
    expect(find.text('Off by ₹1,340.00'), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'match-confirm'), isFalse);

    await tapLedgerKey(tester, 'match-cand-jl-38');
    expect(ledgerTextOf(tester, 'match-selected-total'), '₹2,340.00');
    expect(find.byKey(const ValueKey('match-exact')), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'match-confirm'), isTrue);

    await tapLedgerKey(tester, 'match-confirm');

    expect(repo.lastMatch!.id, 'b4');
    expect(repo.lastMatch!.journalLineIds, unorderedEquals(['jl-36', 'jl-38']));
    expect(find.text('Unmatched (3)'), findsOneWidget);
  });

  testWidgets('match: a card settlement clears the clearing account and shows the fee', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'bank-match-b3');

    expect(find.byKey(const ValueKey('match-fee')), findsOneWidget);
    expect(find.text('Settlement fee ₹690.00 posts to Bank charges'), findsOneWidget);
    expect(ledgerTextOf(tester, 'match-selected-total'), '₹92,300.00');
    expect(ledgerTextOf(tester, 'match-received'), '₹91,610.00');
    expect(ledgerTextOf(tester, 'match-fee-amount'), '₹690.00');
    expect(ledgerButtonEnabled(tester, 'match-confirm'), isTrue);

    await tapLedgerKey(tester, 'match-confirm');

    expect(repo.lastMatch!.journalLineIds, ['jl-21']);
    // The fee is booked to bank charges.
    final charges = await repo.ledger((accountId: 'a-6100', from: null, to: null, partyId: null, page: 1));
    expect(charges.lines.single.debit, '690.00');
    expect(find.text('Unmatched (3)'), findsOneWidget);
  });

  testWidgets('match: a server mismatch is mapped and the dialog stays open', (tester) async {
    final repo = await _pump(tester);
    await tapLedgerKey(tester, 'bank-match-b1');
    repo.failNext = const ApiError(status: 400, code: 'BANK_MATCH_MISMATCH', message: 'raw');

    await tapLedgerKey(tester, 'match-confirm');

    expect(find.text('The selected lines don’t add up to the bank amount'), findsOneWidget);
    expect(find.byKey(const ValueKey('match-confirm')), findsOneWidget);
  });

  testWidgets('unmatch returns a matched line to the unmatched list', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'bank-filter-matched');
    await tapLedgerKey(tester, 'bank-unmatch-b5');

    expect(find.text('Unmatched'), findsWidgets);
    expect(repo.log, contains('unmatchBankLine'));
    expect(find.text('Unmatched (5)'), findsOneWidget);
    expect(find.text('Matched (0)'), findsOneWidget);
    // The beer line cleaning is a candidate again.
    expect(find.text('Unmatched'), findsWidgets);
  });

  testWidgets('ignore moves a line to the ignored list', (tester) async {
    await _pump(tester);

    await tapLedgerKey(tester, 'bank-ignore-b4');

    expect(_line('b4'), findsNothing);
    expect(find.text('Unmatched (3)'), findsOneWidget);
    expect(find.text('Ignored (2)'), findsOneWidget);
    expect(find.text('Ignored'), findsOneWidget);
  });

  testWidgets('create expense from a payment line', (tester) async {
    final repo = await _pump(tester);

    // Only money-out lines can become an expense.
    expect(find.byKey(const ValueKey('bank-expense-b3')), findsNothing);
    await tapLedgerKey(tester, 'bank-expense-b2');
    expect(tester.widget<TextField>(ledgerFieldIn('expense-paid-to')).controller!.text, 'ELECTRICITY BOARD BILL PAYMENT');

    await typeLedger(tester, 'expense-paid-to', 'Electricity board');
    await pickLedgerOption(tester, 'expense-category', 'Utilities');
    await tapLedgerKey(tester, 'expense-save');

    expect(repo.lastCreateExpense, (id: 'b2', category: 'utilities', paidTo: 'Electricity board'));
    expect(find.text('Expense created and matched'), findsOneWidget);
    expect(_line('b2'), findsNothing);
  });

  testWidgets('create expense needs someone to pay', (tester) async {
    final repo = await _pump(tester);

    await tapLedgerKey(tester, 'bank-expense-b1');
    await typeLedger(tester, 'expense-paid-to', '  ');
    await tapLedgerKey(tester, 'expense-save');

    expect(find.text('Enter who was paid'), findsOneWidget);
    expect(repo.lastCreateExpense, isNull);
  });

  testWidgets('view-only users see the lines but no import or actions', (tester) async {
    await _pump(tester, viewOnly: true);

    expect(_line('b1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-import')), findsNothing);
    expect(find.byKey(const ValueKey('bank-match-b1')), findsNothing);
    expect(find.byKey(const ValueKey('bank-ignore-b1')), findsNothing);
  });

  testWidgets('phone width lays out without overflow', (tester) async {
    await _pump(tester, size: const Size(400, 2600));

    expect(_line('b3'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-match-b3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty statement list invites an import', (tester) async {
    await _pump(tester);
    for (final id in ['b1', 'b2', 'b3', 'b4']) {
      await tapLedgerKey(tester, 'bank-ignore-$id');
    }

    expect(find.byKey(const ValueKey('bank-empty')), findsOneWidget);
    expect(find.text('No lines here'), findsOneWidget);
  });
}
