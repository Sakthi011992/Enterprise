import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/accounting_screen.dart';
import 'package:pos_billing/features/reports/presentation/day_close_screen.dart';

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
    testWidgets('a manager sees Daily and Books and opens on Expenses', (tester) async {
      await pumpScreen(tester, demoAccounting());
      expect(find.byKey(const ValueKey('acc-group-daily')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-group-books')), findsOneWidget);
      for (final t in [AccountingTab.expenses, AccountingTab.payables, AccountingTab.receivables]) {
        expect(tabKey(t), findsOneWidget, reason: t.name);
      }
      // Books tabs are hidden until Books is picked.
      expect(tabKey(AccountingTab.gst), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-total')), findsOneWidget);
    });

    testWidgets('Books shows GST, P&L, ledger, bank and chart', (tester) async {
      await pumpScreen(tester, demoAccounting());
      await tester.tap(find.byKey(const ValueKey('acc-group-books')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-tab-gst')), findsOneWidget);
      expect(tabKey(AccountingTab.expenses), findsNothing);
      for (final (tab, key) in [
        (AccountingTab.gst, 'gst'),
        (AccountingTab.pnl, 'pl'),
        (AccountingTab.ledger, 'ledger'),
        (AccountingTab.bank, 'bank'),
        (AccountingTab.chart, 'chart'),
      ]) {
        await tester.ensureVisible(tabKey(tab));
        await tester.pumpAndSettle();
        await tester.tap(tabKey(tab));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('acc-tab-$key')), findsOneWidget, reason: key);
      }
    });

    testWidgets('switching back to Daily returns to the last daily tab', (tester) async {
      await pumpScreen(tester, demoAccounting());
      await tester.tap(tabKey(AccountingTab.payables));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('acc-group-books')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('acc-group-daily')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acc-ageing-card')), findsOneWidget);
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

    testWidgets('a storekeeper sees only the tabs they may open, with no Books', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: storekeeper());
      expect(tabKey(AccountingTab.expenses), findsOneWidget);
      expect(tabKey(AccountingTab.payables), findsOneWidget);
      expect(tabKey(AccountingTab.receivables), findsNothing);
      expect(find.byKey(const ValueKey('acc-group-books')), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-total')), findsOneWidget);
    });

    testWidgets('a requested tab the user cannot see falls back', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: storekeeper(), initialTab: AccountingTab.ledger);
      expect(find.byKey(const ValueKey('acc-tab-ledger')), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-total')), findsOneWidget);
    });

    testWidgets('cashier: Expenses, with Record expense but no Export', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: accountingSession(permissions: cashierPermissions()));
      expect(tabKey(AccountingTab.expenses), findsOneWidget);
      expect(tabKey(AccountingTab.ledger), findsNothing);
      expect(find.byKey(const ValueKey('acc-record-expense')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-export')), findsNothing);
    });

    testWidgets('no accounting permission shows the no-access state', (tester) async {
      await pumpScreen(tester, demoAccounting(), session: accountingSession(permissions: {}));
      expect(find.text('You can’t see accounting on this device.'), findsOneWidget);
      expect(tabKey(AccountingTab.expenses), findsNothing);
    });
  });

  group('Header actions', () {
    testWidgets('Day close page: X-report opens with the expected cash and closes', (tester) async {
      final repo = demoAccounting();
      useSurface(tester, const Size(1500, 1300));
      await tester.pumpWidget(accountingTestApp(repo: repo, child: const DayCloseScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('dc-xreport')));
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
      expect(AccountingScreen.tabFromQuery('gst'), AccountingTab.gst);
      expect(AccountingScreen.tabFromQuery('day-close'), isNull);
      expect(AccountingScreen.tabFromQuery('payables'), AccountingTab.payables);
      expect(AccountingScreen.tabFromQuery('pl'), AccountingTab.pnl);
      expect(AccountingScreen.tabFromQuery('nope'), isNull);
      expect(AccountingScreen.tabFromQuery(null), isNull);
    });
  });
}
