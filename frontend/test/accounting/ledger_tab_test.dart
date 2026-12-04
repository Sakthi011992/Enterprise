import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/ledger_tab.dart';

import 'ledger_test_utils.dart';

Future<MockLedgerRepository> _pump(
  WidgetTester tester, {
  MockLedgerRepository? repo,
  Size size = const Size(1300, 1800),
  bool viewOnly = false,
}) async {
  useLedgerSurface(tester, size);
  final r = repo ?? demoLedger();
  await tester.pumpWidget(ledgerTestApp(
    child: const LedgerTab(),
    repo: r,
    session: viewOnly ? ledgerViewSession() : null,
  ));
  await ledgerSettle(tester);
  return r;
}

/// Picks an account and a range from the filters.
Future<void> _show(WidgetTester tester, String account, {String? from, String? to, String? party}) async {
  await pickLedgerOption(tester, 'ledger-account', account);
  if (from != null) await typeLedger(tester, 'ledger-from', from);
  if (to != null) await typeLedger(tester, 'ledger-to', to);
  if (party != null) await typeLedger(tester, 'ledger-party', party);
  await tapLedgerKey(tester, 'ledger-apply');
}

void main() {
  testWidgets('starts on the cash account for the financial year to date', (tester) async {
    final repo = await _pump(tester);

    expect(repo.lastLedgerQuery!.accountId, 'a-1010');
    expect(repo.lastLedgerQuery!.from, '2026-04-01');
    expect(repo.lastLedgerQuery!.to, '2026-11-25');
    expect(find.text('Day close 31 Oct'), findsOneWidget);
    expect(find.text('Ice supplier'), findsOneWidget);
  });

  testWidgets('shows the running balance and the opening and closing balance of the bank account', (tester) async {
    await _pump(tester);

    await _show(tester, '1030 · Bank', from: '2026-11-01', to: '2026-11-30');

    // Oct: +2,25,000 opening, -25,000 rent = 2,00,000 before November.
    expect(ledgerTextOf(tester, 'ledger-opening'), '₹2,00,000.00');
    expect(find.text('₹1,90,000.00'), findsOneWidget);
    expect(find.text('₹1,27,600.00'), findsOneWidget);
    expect(find.text('₹1,23,100.00'), findsWidgets);
    expect(ledgerTextOf(tester, 'ledger-closing'), '₹1,23,100.00');
    // Credits show in the credit column, not the debit one.
    expect(find.text('Vendor payment VP-0019 Sunrise Traders NEFT'), findsOneWidget);
    expect(find.text('Electricity board Nov'), findsOneWidget);
    // Oct lines are outside the range.
    expect(find.text('Rent October'), findsNothing);
  });

  testWidgets('a liability account runs on the credit side and the party filter narrows it', (tester) async {
    final repo = await _pump(tester);

    await _show(tester, '2010 · Accounts payable', from: '2026-11-01', to: '2026-11-30');
    expect(find.text('₹13,924.00'), findsWidgets);
    expect(find.text('₹3,924.00'), findsWidgets);

    await _show(tester, '2010 · Accounts payable', party: 'v-nobody');
    expect(repo.lastLedgerQuery!.partyId, 'v-nobody');
    expect(find.text('No postings in this period'), findsOneWidget);

    await typeLedger(tester, 'ledger-party', 'v-sunrise');
    await tapLedgerKey(tester, 'ledger-apply');
    expect(repo.lastLedgerQuery!.partyId, 'v-sunrise');
    expect(find.text('Sunrise Traders'), findsWidgets);
  });

  testWidgets('a wrong date range is refused without loading', (tester) async {
    final repo = await _pump(tester);
    final before = repo.log.where((e) => e == 'ledger').length;

    await typeLedger(tester, 'ledger-from', '2026-12-01');
    await typeLedger(tester, 'ledger-to', '2026-11-01');
    await tapLedgerKey(tester, 'ledger-apply');
    expect(find.text('The start date is after the end date'), findsOneWidget);

    await typeLedger(tester, 'ledger-from', 'soon');
    await tapLedgerKey(tester, 'ledger-apply');
    expect(find.text('Enter a date as YYYY-MM-DD'), findsOneWidget);
    expect(repo.log.where((e) => e == 'ledger').length, before);
  });

  testWidgets('pages through a long ledger', (tester) async {
    final repo = await _pump(tester, repo: demoLedger(pageSize: 2));

    await _show(tester, '1030 · Bank', from: '2026-10-01', to: '2026-11-30');
    // Five bank lines: three pages of two.
    expect(find.text('Page 1 of 3'), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'ledger-prev'), isFalse);
    await tapLedgerKey(tester, 'ledger-next');
    expect(find.text('Page 2 of 3'), findsOneWidget);
    expect(repo.lastLedgerQuery!.page, 2);
    await tapLedgerKey(tester, 'ledger-next');
    expect(find.text('Page 3 of 3'), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'ledger-next'), isFalse);
    await tapLedgerKey(tester, 'ledger-prev');
    expect(find.text('Page 2 of 3'), findsOneWidget);
  });

  testWidgets('opens the journal detail sheet and reverses a journal with a reason', (tester) async {
    final repo = await _pump(tester);

    await tester.tap(find.text('Day close 31 Oct'));
    await ledgerSettle(tester);
    expect(ledgerTextOf(tester, 'jr-number'), 'JV-000003');
    expect(find.text('1010 · Cash in drawer'), findsWidgets);
    expect(find.text('4100 · Food sales'), findsOneWidget);
    expect(ledgerTextOf(tester, 'jr-total-debit'), '50,000.00');
    expect(ledgerTextOf(tester, 'jr-total-credit'), '50,000.00');

    await tapLedgerKey(tester, 'jr-reverse');
    // Too short a reason is refused.
    await typeLedger(tester, 'jr-reason', 'ab');
    await tapLedgerKey(tester, 'jr-reverse-confirm');
    expect(find.text('Enter a reason (at least 3 characters)'), findsOneWidget);
    expect(repo.lastReverseReason, isNull);

    await typeLedger(tester, 'jr-reason', 'Posted twice');
    await tapLedgerKey(tester, 'jr-reverse-confirm');

    expect(repo.lastReverseReason, 'Posted twice');
    expect(find.text('JV-000003 reversed'), findsOneWidget);
    expect(find.byKey(const ValueKey('jr-number')), findsNothing);
    // The reversal is in the ledger now.
    expect(find.text('Reversal of JV-000003: Posted twice'), findsOneWidget);
  });

  testWidgets('a reversal journal shows what it reverses and offers no second reversal', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Day close 31 Oct'));
    await ledgerSettle(tester);
    await tapLedgerKey(tester, 'jr-reverse');
    await typeLedger(tester, 'jr-reason', 'Posted twice');
    await tapLedgerKey(tester, 'jr-reverse-confirm');

    await tester.tap(find.text('Reversal of JV-000003: Posted twice'));
    await ledgerSettle(tester);

    expect(find.byKey(const ValueKey('jr-reversal-of')), findsOneWidget);
    expect(find.text('Reversal of JV-000003'), findsOneWidget);
    expect(find.byKey(const ValueKey('jr-reverse')), findsNothing);
  });

  testWidgets('reversing a journal on a locked day shows the DAY_LOCKED message', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Day close 20 Nov · EDC card batch'));
    await ledgerSettle(tester);
    await tapLedgerKey(tester, 'jr-reverse');
    await typeLedger(tester, 'jr-reason', 'Wrong day');
    await tapLedgerKey(tester, 'jr-reverse-confirm');

    expect(find.text('That day is locked, so it can’t be changed'), findsOneWidget);
    // The dialog stays open so the user can cancel.
    expect(find.byKey(const ValueKey('jr-reason')), findsOneWidget);
  });

  testWidgets('manual journal: totals, balanced check, add and remove lines', (tester) async {
    await _pump(tester);
    await tapLedgerKey(tester, 'ledger-new-journal');

    expect(find.byKey(const ValueKey('mj-account-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('mj-account-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mj-account-2')), findsNothing);
    // Two lines is the minimum.
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('mj-remove-0'))).onPressed, isNull);
    expect(ledgerButtonEnabled(tester, 'mj-post'), isFalse);

    await tapLedgerKey(tester, 'mj-add-line');
    expect(find.byKey(const ValueKey('mj-account-2')), findsOneWidget);
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('mj-remove-2'))).onPressed, isNotNull);
    await tapLedgerKey(tester, 'mj-remove-2');
    expect(find.byKey(const ValueKey('mj-account-2')), findsNothing);

    await typeLedger(tester, 'mj-narration', 'Owner top-up');
    await pickLedgerOption(tester, 'mj-account-0', '1030 · Bank');
    await pickLedgerOption(tester, 'mj-account-1', '4900 · Other sales');
    await typeLedger(tester, 'mj-debit-0', '1000');
    await typeLedger(tester, 'mj-credit-1', '900');

    expect(ledgerTextOf(tester, 'mj-total-debit'), 'Total debit ₹1,000.00');
    expect(ledgerTextOf(tester, 'mj-total-credit'), 'Total credit ₹900.00');
    expect(find.text('Out by ₹100.00'), findsOneWidget);
    expect(ledgerButtonEnabled(tester, 'mj-post'), isFalse);

    await typeLedger(tester, 'mj-credit-1', '1000');
    expect(find.text('Balanced'), findsOneWidget);
    expect(find.text('Out by ₹100.00'), findsNothing);
    expect(ledgerButtonEnabled(tester, 'mj-post'), isTrue);
  });

  testWidgets('typing a debit clears the credit on the same line', (tester) async {
    await _pump(tester);
    await tapLedgerKey(tester, 'ledger-new-journal');

    await typeLedger(tester, 'mj-credit-0', '50');
    await typeLedger(tester, 'mj-debit-0', '20');

    expect(tester.widget<TextField>(ledgerFieldIn('mj-credit-0')).controller!.text, '');
    expect(ledgerTextOf(tester, 'mj-total-debit'), 'Total debit ₹20.00');
    expect(ledgerTextOf(tester, 'mj-total-credit'), 'Total credit ₹0.00');
  });

  testWidgets('posting a manual journal sends the wire format and refreshes the ledger', (tester) async {
    final repo = await _pump(tester);
    await tapLedgerKey(tester, 'ledger-new-journal');

    await typeLedger(tester, 'mj-narration', 'Owner top-up');
    await pickLedgerOption(tester, 'mj-account-0', '1010 · Cash in drawer');
    await pickLedgerOption(tester, 'mj-account-1', '4900 · Other sales');
    await typeLedger(tester, 'mj-debit-0', '1,250.50');
    await typeLedger(tester, 'mj-credit-1', '1250.5');
    await tapLedgerKey(tester, 'mj-post');

    final draft = repo.lastJournalDraft!;
    expect(draft.date, '2026-11-25');
    expect(draft.narration, 'Owner top-up');
    expect(draft.lines[0].accountId, 'a-1010');
    expect(draft.lines[0].debit, '1250.50');
    expect(draft.lines[0].credit, isNull);
    expect(draft.lines[1].accountId, 'a-4900');
    expect(draft.lines[1].credit, '1250.50');
    expect(find.text('Journal JV-000012 posted'), findsOneWidget);
    // The cash ledger shows the new journal (dated today, inside the range).
    expect(find.text('Owner top-up'), findsOneWidget);
    expect(find.byKey(const ValueKey('mj-post')), findsNothing);
  });

  testWidgets('manual journal on a locked day shows DAY_LOCKED and stays open', (tester) async {
    await _pump(tester);
    await tapLedgerKey(tester, 'ledger-new-journal');

    await typeLedger(tester, 'mj-date', '2026-11-20');
    await typeLedger(tester, 'mj-narration', 'Late entry');
    await pickLedgerOption(tester, 'mj-account-0', '1010 · Cash in drawer');
    await pickLedgerOption(tester, 'mj-account-1', '4900 · Other sales');
    await typeLedger(tester, 'mj-debit-0', '10');
    await typeLedger(tester, 'mj-credit-1', '10');
    await tapLedgerKey(tester, 'mj-post');

    expect(find.text('That day is locked, so it can’t be changed'), findsOneWidget);
    expect(find.byKey(const ValueKey('mj-post')), findsOneWidget);
  });

  testWidgets('a server JOURNAL_UNBALANCED answer is mapped to a message', (tester) async {
    final repo = await _pump(tester);
    await tapLedgerKey(tester, 'ledger-new-journal');
    await typeLedger(tester, 'mj-narration', 'x');
    await pickLedgerOption(tester, 'mj-account-0', '1010 · Cash in drawer');
    await pickLedgerOption(tester, 'mj-account-1', '4900 · Other sales');
    await typeLedger(tester, 'mj-debit-0', '10');
    await typeLedger(tester, 'mj-credit-1', '10');
    repo.failNext = const ApiError(status: 400, code: 'JOURNAL_UNBALANCED', message: 'raw');

    await tapLedgerKey(tester, 'mj-post');

    expect(find.text('Debits and credits must be equal'), findsOneWidget);
  });

  testWidgets('a bad date in the journal form blocks posting', (tester) async {
    await _pump(tester);
    await tapLedgerKey(tester, 'ledger-new-journal');
    await typeLedger(tester, 'mj-date', '20/11/2026');
    await typeLedger(tester, 'mj-narration', 'x');
    await pickLedgerOption(tester, 'mj-account-0', '1010 · Cash in drawer');
    await pickLedgerOption(tester, 'mj-account-1', '4900 · Other sales');
    await typeLedger(tester, 'mj-debit-0', '10');
    await typeLedger(tester, 'mj-credit-1', '10');

    expect(find.text('Enter a date as YYYY-MM-DD'), findsWidgets);
    expect(ledgerButtonEnabled(tester, 'mj-post'), isFalse);
  });

  testWidgets('view-only users can read and open journals but not post or reverse', (tester) async {
    await _pump(tester, viewOnly: true);

    expect(find.byKey(const ValueKey('ledger-new-journal')), findsNothing);
    await tester.tap(find.text('Day close 31 Oct'));
    await ledgerSettle(tester);
    expect(ledgerTextOf(tester, 'jr-number'), 'JV-000003');
    expect(find.byKey(const ValueKey('jr-reverse')), findsNothing);
    expect(find.byKey(const ValueKey('jr-close')), findsOneWidget);
  });

  testWidgets('phone width shows cards with the running balance', (tester) async {
    await _pump(tester, size: const Size(400, 1800));

    await _show(tester, '1030 · Bank', from: '2026-11-01', to: '2026-11-30');

    expect(find.text('Balance ₹1,90,000.00'), findsOneWidget);
    expect(find.text('Balance ₹1,23,100.00'), findsOneWidget);
    expect(find.text('Credit ₹10,000.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failing load shows a retry that works', (tester) async {
    final repo = demoLedger();
    repo.failNext = const ApiError(status: 0, message: 'offline');
    await _pump(tester, repo: repo);

    expect(find.text('Couldn’t reach the server. Check your connection.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await ledgerSettle(tester);
    expect(find.text('Day close 31 Oct'), findsOneWidget);
  });
}
