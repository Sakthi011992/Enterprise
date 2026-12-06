import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/franchise/data/franchise_models.dart';
import 'package:pos_billing/features/franchise/data/franchise_providers.dart';
import 'package:pos_billing/features/franchise/data/mock_franchise_repository.dart';
import 'package:pos_billing/features/franchise/presentation/franchise_screen.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';

import '../supply/supply_test_helpers.dart';

const _wide = Size(1200, 1600);

Future<void> _open(
  WidgetTester tester,
  MockFranchiseRepository franchise, {
  FranchiseTab tab = FranchiseTab.statements,
  List<FrFile>? saved,
  MockSupplyRepository? supply,
  Session? session,
}) async {
  useSurface(tester, _wide);
  await tester.pumpWidget(supTestApp(
    supply: supply ?? MockSupplyRepository(now: supNow, currentOutletId: mockCkId),
    franchise: franchise,
    session: session ?? ckSession(),
    saved: saved,
    child: FranchiseScreen(initialTab: tab),
  ));
  await tester.pumpAndSettle();
}

/// Creates and issues the November statement through the repository.
Future<FrStatement> _issued(MockFranchiseRepository repo) async {
  final d = await repo.create(outletId: mockPolId, month: '2026-11');
  repo.lockAllDays();
  return repo.issue(d.id);
}

void main() {
  group('new statement', () {
    testWidgets('the preview warns about unlocked days and shows the royalty maths', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      await _open(tester, repo);
      await tapKey(tester, 'fr-new-statement');
      expect(find.byKey(const ValueKey('fr-new-unlocked')), findsNothing);
      await tapKey(tester, 'fr-new-preview');

      expect(find.byKey(const ValueKey('fr-new-unlocked')), findsOneWidget);
      expect(find.textContaining('2 days of this month aren’t closed yet (28 Nov, 29 Nov)'), findsOneWidget);
      expect(textOf(tester, 'fr-prev-net'), '₹12,40,000');
      expect(textOf(tester, 'fr-prev-royalty'), '₹74,400');
      expect(textOf(tester, 'fr-prev-marketing'), '₹24,800');
      expect(textOf(tester, 'fr-prev-cgst'), '₹8,928');
      expect(textOf(tester, 'fr-prev-sgst'), '₹8,928');
      expect(textOf(tester, 'fr-prev-total'), '₹1,17,056');
      expect(find.text('Royalty (6%)'), findsOneWidget);
      expect(find.text('CGST (9%)'), findsOneWidget);
      // The unpaid supply invoice is listed.
      expect(find.byKey(const ValueKey('fr-prev-supply-ind-supply')), findsOneWidget);
      expect(find.text('SUP-0001 · 12 Nov'), findsOneWidget);
    });

    testWidgets('create needs a preview of the same outlet and month', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      await _open(tester, repo);
      await tapKey(tester, 'fr-new-statement');
      expect(tester.widget<AppButton>(find.byKey(const ValueKey('fr-new-create'))).onPressed, isNull);
      await tapKey(tester, 'fr-new-preview');
      expect(tester.widget<AppButton>(find.byKey(const ValueKey('fr-new-create'))).onPressed, isNotNull);
      // Another month is a different preview.
      await pickOption<String>(tester, 'fr-new-month', 'Oct 2026');
      expect(tester.widget<AppButton>(find.byKey(const ValueKey('fr-new-create'))).onPressed, isNull);
    });

    testWidgets('issue is refused until the days are locked, then allowed', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      await _open(tester, repo);
      await tapKey(tester, 'fr-new-statement');
      await tapKey(tester, 'fr-new-preview');
      await tapKey(tester, 'fr-new-create');

      // The draft opens at once.
      expect(find.text('FRS-0001 created as a draft'), findsOneWidget);
      expect(find.byKey(const ValueKey('fr-detail-issue')), findsOneWidget);
      expect(repo.all.single.status, FrStatus.draft);

      await tapKey(tester, 'fr-detail-issue');
      expect(
        find.text('These days aren’t closed yet: 28 Nov, 29 Nov. Lock them in Day close, then issue again.'),
        findsOneWidget,
      );
      expect(repo.all.single.status, FrStatus.draft);

      repo.lockAllDays();
      await tapKey(tester, 'fr-detail-issue');
      expect(find.text('FRS-0001 issued'), findsOneWidget);
      expect(repo.all.single.status, FrStatus.issued);
      expect(find.byKey(const ValueKey('fr-detail-issue')), findsNothing);
      expect(find.byKey(const ValueKey('fr-detail-receipt')), findsOneWidget);
      expect(textOf(tester, 'fr-detail-total'), '₹1,17,056');
    });

    testWidgets('a second statement for the month is refused', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      await repo.create(outletId: mockPolId, month: '2026-11');
      await _open(tester, repo);
      await tapKey(tester, 'fr-new-statement');
      await tapKey(tester, 'fr-new-preview');
      await tapKey(tester, 'fr-new-create');
      expect(find.text('A statement for this month already exists.'), findsOneWidget);
      expect(repo.all.length, 1);
    });
  });

  group('receipts', () {
    testWidgets('a receipt for the full total makes the statement PAID', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await _open(tester, repo);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      await tapKey(tester, 'fr-detail-receipt');

      // The amount starts as what is due.
      expect(fieldText(tester, 'fr-rcpt-amount'), '117056');
      await tapKey(tester, 'fr-rcpt-save');
      expect(find.text('Receipt recorded'), findsOneWidget);

      expect(repo.all.single.status, FrStatus.paid);
      expect(textOf(tester, 'fr-detail-paid'), '₹1,17,056');
      expect(textOf(tester, 'fr-detail-due'), '₹0');
      expect(find.byKey(const ValueKey('fr-detail-receipt')), findsNothing);
      expect(find.byKey(const ValueKey('fr-detail-void')), findsNothing);
      expect(find.text('Paid'), findsWidgets);
    });

    testWidgets('a part payment leaves the statement open', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await _open(tester, repo);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      await tapKey(tester, 'fr-detail-receipt');
      await typeInto(tester, 'fr-rcpt-amount', '100000');
      await pickOption<String>(tester, 'fr-rcpt-method', 'Cash');
      await typeInto(tester, 'fr-rcpt-reference', 'Cash book 14');
      await tapKey(tester, 'fr-rcpt-save');
      expect(repo.all.single.status, FrStatus.issued);
      expect(textOf(tester, 'fr-detail-due'), '₹17,056');
      expect(find.text('2 Dec · CASH · Cash book 14'), findsOneWidget);
    });

    testWidgets('paying more than is due is refused', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await _open(tester, repo);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      await tapKey(tester, 'fr-detail-receipt');
      await typeInto(tester, 'fr-rcpt-amount', '200000');
      await tapKey(tester, 'fr-rcpt-save');
      expect(find.text('That is more than is due.'), findsOneWidget);
      expect(repo.all.single.paidNum, 0);
    });

    testWidgets('an amount of zero is refused', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await _open(tester, repo);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      await tapKey(tester, 'fr-detail-receipt');
      await typeInto(tester, 'fr-rcpt-amount', '0');
      await tapKey(tester, 'fr-rcpt-save');
      expect(find.text('Enter an amount above zero.'), findsOneWidget);
    });
  });

  group('statement of account', () {
    testWidgets('lists the supply invoice, the statement and the receipt with a running balance', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await repo.recordReceipt(FrReceiptInput(
        outletId: mockPolId,
        statementId: st.id,
        date: '2026-12-02',
        amount: '117056.00',
        method: FrMethod.bank,
      ));
      await _open(tester, repo, tab: FranchiseTab.account);

      // SUP-0001 stays open: INR 4,158 is the balance.
      expect(find.text('SUP-0001'), findsOneWidget);
      expect(find.text('FRS-0001'), findsOneWidget);
      expect(textOf(tester, 'fr-acct-amount-0'), '₹4,158');
      expect(textOf(tester, 'fr-acct-balance-0'), 'Balance ₹4,158');
      expect(textOf(tester, 'fr-acct-amount-1'), '₹1,17,056');
      expect(textOf(tester, 'fr-acct-balance-1'), 'Balance ₹1,21,214');
      // The receipt is a credit.
      expect(textOf(tester, 'fr-acct-amount-2'), '−₹1,17,056');
      expect(textOf(tester, 'fr-acct-balance-2'), 'Balance ₹4,158');
      expect(textOf(tester, 'fr-acct-balance'), '₹4,158');
    });

    testWidgets('a receipt on account lowers the balance', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      await _open(tester, repo, tab: FranchiseTab.account);
      expect(textOf(tester, 'fr-acct-balance'), '₹4,158');
      await tapKey(tester, 'fr-acct-receipt');
      expect(fieldText(tester, 'fr-rcpt-amount'), '4158');
      await tapKey(tester, 'fr-rcpt-save');
      expect(find.text('Receipt recorded'), findsOneWidget);
      expect(textOf(tester, 'fr-acct-balance'), '₹0');
    });
  });

  group('lists and permissions', () {
    testWidgets('the list filters by status', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      await _issued(repo);
      await repo.create(outletId: mockPolId, month: '2026-10');
      await _open(tester, repo);
      expect(find.byKey(const ValueKey('fr-stmt-row-frs-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('fr-stmt-row-frs-2')), findsOneWidget);
      await pickOption<String>(tester, 'fr-filter-status', 'Draft');
      expect(find.byKey(const ValueKey('fr-stmt-row-frs-1')), findsNothing);
      expect(find.byKey(const ValueKey('fr-stmt-row-frs-2')), findsOneWidget);
    });

    testWidgets('PDF goes to the saver', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      final saved = <FrFile>[];
      await _open(tester, repo, saved: saved);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      await tapKey(tester, 'fr-detail-pdf');
      expect(saved.single.filename, 'FRS-0001.pdf');
      expect(find.text('Saved FRS-0001.pdf'), findsOneWidget);
    });

    testWidgets('a franchise session sees its statements and cannot write', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await _open(
        tester,
        repo,
        supply: MockSupplyRepository(now: supNow, currentOutletId: mockPolId),
        session: polSession(),
      );
      expect(find.byKey(const ValueKey('fr-stmt-row-frs-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('fr-new-statement')), findsNothing);
      expect(find.byKey(const ValueKey('fr-filter-outlet')), findsNothing);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      expect(find.byKey(const ValueKey('fr-detail-receipt')), findsNothing);
      expect(find.byKey(const ValueKey('fr-detail-void')), findsNothing);
      expect(find.byKey(const ValueKey('fr-detail-pdf')), findsOneWidget);
    });

    testWidgets('void is offered only before any receipt', (tester) async {
      final repo = MockFranchiseRepository(now: frNow);
      final st = await _issued(repo);
      await _open(tester, repo);
      await tapKey(tester, 'fr-stmt-row-${st.id}');
      await tapKey(tester, 'fr-detail-void');
      await tester.tap(find.text('Void statement'));
      await tester.pumpAndSettle();
      expect(repo.all.single.status, FrStatus.voided);
    });
  });
}
