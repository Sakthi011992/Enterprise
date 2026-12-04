import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/accounting_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'accounting_test_helpers.dart';

Future<void> pumpScreen(
  WidgetTester tester,
  MockAccountingRepository repo, {
  Session? session,
  AccountingTab? initialTab,
  Size size = const Size(1500, 1300),
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(accountingTestApp(
    repo: repo,
    session: session,
    child: AccountingScreen(initialTab: initialTab),
  ));
  await tester.pumpAndSettle();
}

Finder tabKey(AccountingTab t) => find.byKey(ValueKey('acc-tabbar-${t.name}'));

/// Storekeeper: sees payables and expenses, no books.
Session storekeeper() => accountingSession(permissions: {
      Perm.accountingView: grant(AccessLevel.view),
      Perm.accountingExpenses: grant(AccessLevel.view),
      Perm.accountingPayables: grant(AccessLevel.view),
    });

void main() {
  group('Accounting shell', () {
    testWidgets('a manager sees all eight tabs and opens on Day close', (tester) async {
      await pumpScreen(tester, demoAccounting());
      for (final t in AccountingTab.values) {
        expect(tabKey(t), findsOneWidget, reason: t.name);
      }
      expect(find.byKey(const ValueKey('acc-z-title')), findsOneWidget);
    });

    testWidgets('the ledger, bank, chart and P&L tabs show their screens', (tester) async {
      await pumpScreen(tester, demoAccounting());
      for (final (tab, key) in [
        (AccountingTab.ledger, 'ledger'),
        (AccountingTab.bank, 'bank'),
        (AccountingTab.chart, 'chart'),
        (AccountingTab.pnl, 'pl'),
      ]) {
        // The tab bar scrolls sideways: bring the tab into view first.
        await tester.ensureVisible(tabKey(tab));
        await tester.pumpAndSettle();
        await tester.tap(tabKey(tab));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('acc-tab-$key')), findsOneWidget, reason: key);
      }
    });

    testWidgets('switching tabs shows the matching content', (tester) async {
      await pumpScreen(tester, demoAccounting());
      await tester.tap(tabKey(AccountingTab.payables));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-ageing-card')), findsOneWidget);
      await tester.tap(tabKey(AccountingTab.receivables));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-ar-table')), findsOneWidget);
      await tester.tap(tabKey(AccountingTab.expenses));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-exp-total')), findsOneWidget);
    });

    testWidgets('initialTab opens that tab', (tester) async {
      await pumpScreen(tester, demoAccounting(), initialTab: AccountingTab.payables);
      expect(find.byKey(const ValueKey('acc-ageing-card')), findsOneWidget);
    });

    testWidgets('a storekeeper sees only the tabs they may open', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: storekeeper());
      expect(tabKey(AccountingTab.expenses), findsOneWidget);
      expect(tabKey(AccountingTab.payables), findsOneWidget);
      expect(tabKey(AccountingTab.dayClose), findsNothing);
      expect(tabKey(AccountingTab.ledger), findsNothing);
      expect(tabKey(AccountingTab.receivables), findsNothing);
      // Opens on their first tab, and a tab they cannot see falls back to it.
      expect(find.byKey(const ValueKey('acc-exp-total')), findsOneWidget);
    });

    testWidgets('a requested tab the user cannot see falls back', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: storekeeper(), initialTab: AccountingTab.ledger);
      expect(find.byKey(const ValueKey('acc-tab-ledger')), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-total')), findsOneWidget);
    });

    testWidgets('cashier: Day close and Expenses, with Record expense but no Export', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: accountingSession(permissions: cashierPermissions()));
      expect(tabKey(AccountingTab.dayClose), findsOneWidget);
      expect(tabKey(AccountingTab.expenses), findsOneWidget);
      expect(tabKey(AccountingTab.ledger), findsNothing);
      expect(find.byKey(const ValueKey('acc-record-expense')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-export')), findsNothing);
    });

    testWidgets('no accounting permission shows the no-access state', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: accountingSession(permissions: {}));
      expect(find.text('You can’t see accounting on this device.'), findsOneWidget);
      expect(tabKey(AccountingTab.dayClose), findsNothing);
    });
  });

  group('Header actions', () {
    testWidgets('X-report opens with the expected cash and closes', (tester) async {
      final repo = demoAccounting();
      await pumpScreen(tester, repo);
      await tester.tap(find.byKey(const ValueKey('acc-xreport')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-x-body')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-x-cash-expected')), findsOneWidget);
      expect(repo.log, contains('xReport'));
      await tester.tap(find.byKey(const ValueKey('acc-x-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-x-body')), findsNothing);
    });

    testWidgets('Record expense opens the dialog from any tab', (tester) async {
      await pumpScreen(tester, demoAccounting());
      await tester.tap(tabKey(AccountingTab.payables));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('acc-record-expense')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-exp-save')), findsOneWidget);
    });

    testWidgets('Export opens the export dialog', (tester) async {
      await pumpScreen(tester, demoAccounting());
      await tester.tap(find.byKey(const ValueKey('acc-export')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('export-run')), findsOneWidget);
    });
  });

  group('tabFromQuery', () {
    test('maps the query values', () {
      expect(AccountingScreen.tabFromQuery('day-close'), AccountingTab.dayClose);
      expect(AccountingScreen.tabFromQuery('payables'), AccountingTab.payables);
      expect(AccountingScreen.tabFromQuery('pl'), AccountingTab.pnl);
      expect(AccountingScreen.tabFromQuery('nope'), isNull);
      expect(AccountingScreen.tabFromQuery(null), isNull);
    });
  });
}
