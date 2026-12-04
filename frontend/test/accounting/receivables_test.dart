import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/receivables_tab.dart';
import 'package:pos_billing/features/crm/data/crm_providers.dart';
import 'package:pos_billing/features/crm/data/crm_repository.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'accounting_test_helpers.dart';

Future<void> pumpTab(
  WidgetTester tester,
  MockAccountingRepository repo, {
  Session? session,
  Size size = const Size(1500, 1400),
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(accountingTestApp(
    repo: repo,
    session: session,
    overrides: [crmRepositoryProvider.overrideWithValue(MockCrmRepository(now: boardNow))],
    child: const Scaffold(body: ReceivablesTab()),
  ));
  await tester.pumpAndSettle();
}

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';

Session viewOnly() => accountingSession(permissions: {
      Perm.accountingView: grant(AccessLevel.view),
      Perm.accountingReceivables: grant(AccessLevel.view),
      Perm.reportsView: grant(AccessLevel.view),
    });

Finder inDialog(Finder f) => find.descendant(of: find.byType(Dialog), matching: f);

void main() {
  group('Receivables tab', () {
    testWidgets('lists house accounts with balance and status', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(find.byKey(const ValueKey('acc-ar-table')), findsOneWidget);
      expect(find.text('Hotel Grand (corporate)'), findsOneWidget);
      expect(textOf(tester, 'acc-ar-balance-c-hotel'), '₹15,500');
      expect(textOf(tester, 'acc-ar-balance-c-sea'), '₹26,000');
      expect(find.descendant(of: find.byKey(const ValueKey('acc-ar-status-c-hotel')), matching: find.text('Active')),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('acc-ar-status-c-sea')), matching: find.text('Over limit')),
          findsOneWidget);
      expect(textOf(tester, 'acc-ar-total'), 'Receivable ₹41,500');
    });

    testWidgets('settle shows only for accounts that owe', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(find.byKey(const ValueKey('acc-ar-settle-c-hotel')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-ar-settle-c-nolimit')), findsNothing);
    });

    testWidgets('narrow screens show cards', (tester) async {
      await pumpTab(tester, demoAccounting(), size: const Size(420, 1800));
      expect(find.byKey(const ValueKey('acc-ar-table')), findsNothing);
      expect(find.byKey(const ValueKey('acc-ar-card-c-hotel')), findsOneWidget);
    });

    testWidgets('a viewer sees statements but no add, settle or limit', (tester) async {
      await pumpTab(tester, demoAccounting(), session: viewOnly());
      expect(find.byKey(const ValueKey('acc-ar-add')), findsNothing);
      expect(find.byKey(const ValueKey('acc-ar-settle-c-hotel')), findsNothing);
      expect(find.byKey(const ValueKey('acc-ar-limit-c-hotel')), findsNothing);
      expect(find.byKey(const ValueKey('acc-ar-statement-c-hotel')), findsOneWidget);
    });
  });

  group('Statement', () {
    testWidgets('shows the charge and the closing balance', (tester) async {
      await pumpTab(tester, demoAccounting());
      await tapVisible(tester, find.byKey(const ValueKey('acc-ar-statement-c-hotel')));
      expect(find.byKey(const ValueKey('acc-stmt-row-0')), findsOneWidget);
      expect(find.textContaining('Bill A-118'), findsOneWidget);
      expect(textOf(tester, 'acc-stmt-closing'), '₹15,500.00');
    });
  });

  group('Settlement', () {
    testWidgets('settling part of the balance is recorded and the balance drops', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-ar-settle-c-hotel')));
      // The amount starts at the full balance.
      expect(tester.widget<TextField>(fieldIn('acc-settle-amount')).controller!.text, '15500');
      await typeInto(tester, fieldIn('acc-settle-amount'), '10000');
      await typeInto(tester, fieldIn('acc-settle-reference'), 'NEFT-5521');
      await tapVisible(tester, find.byKey(const ValueKey('acc-settle-save')));

      expect(repo.lastSettlementCustomer, 'c-hotel');
      expect(repo.lastSettlement!.amount, '10000.00');
      expect(repo.lastSettlement!.reference, 'NEFT-5521');
      expect(repo.lastSettlement!.date, '2026-11-20');
      expect(textOf(tester, 'acc-ar-balance-c-hotel'), '₹5,500');
    });

    testWidgets('more than the balance is refused and nothing is sent', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-ar-settle-c-hotel')));
      await typeInto(tester, fieldIn('acc-settle-amount'), '20000');
      await tapVisible(tester, find.byKey(const ValueKey('acc-settle-save')));
      expect(find.textContaining('more than the balance'), findsOneWidget);
      expect(repo.lastSettlement, isNull);
    });
  });

  group('Credit limit', () {
    testWidgets('editing the limit sends it to the server', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-ar-limit-c-hotel')));
      expect(tester.widget<TextField>(fieldIn('acc-limit-amount')).controller!.text, '50000');
      await typeInto(tester, fieldIn('acc-limit-amount'), '75000');
      await tapVisible(tester, find.byKey(const ValueKey('acc-limit-save')));
      final sent = repo.lastHouseSetting!;
      expect(sent.customerId, 'c-hotel');
      expect(sent.enabled, isTrue);
      expect(sent.creditLimit, '75000.00');
    });

    testWidgets('an invalid limit is not sent', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-ar-limit-c-hotel')));
      await typeInto(tester, fieldIn('acc-limit-amount'), 'abc');
      await tapVisible(tester, find.byKey(const ValueKey('acc-limit-save')));
      expect(repo.lastHouseSetting, isNull);
    });

    testWidgets('add a house account by picking a customer', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-ar-add')));
      await typeInto(tester, fieldIn('acc-pick-search'), 'Vikram');
      await tapVisible(tester, find.byKey(const ValueKey('acc-pick-go')));
      await tapVisible(tester, find.byKey(const ValueKey('acc-pick-c-vikram')));

      await typeInto(tester, fieldIn('acc-limit-amount'), '20000');
      await tapVisible(tester, find.byKey(const ValueKey('acc-limit-save')));
      final sent = repo.lastHouseSetting!;
      expect(sent.customerId, 'c-vikram');
      expect(sent.creditLimit, '20000.00');
    });
  });
}
