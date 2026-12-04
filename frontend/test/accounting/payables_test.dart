import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/payables_tab.dart';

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
    child: const Scaffold(body: PayablesTab()),
  ));
  await tester.pumpAndSettle();
}

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';

/// Two open bills from one vendor, due on different days.
List<AccBill> twoSunriseBills() => const [
      AccBill(
        id: 'b-new',
        number: 'BILL-0050',
        vendorId: 'v-sunrise',
        vendorName: 'Sunrise Traders',
        billDate: '2026-11-18',
        dueDate: '2026-12-10',
        taxableValue: '5000.00',
        total: '5000.00',
        status: BillStatuses.open,
      ),
      AccBill(
        id: 'b-old',
        number: 'BILL-0041',
        vendorId: 'v-sunrise',
        vendorName: 'Sunrise Traders',
        billDate: '2026-10-30',
        dueDate: '2026-11-14',
        taxableValue: '3000.00',
        total: '3000.00',
        status: BillStatuses.open,
      ),
    ];

void main() {
  group('Payables tab', () {
    testWidgets('lists bills with outstanding, due notes and ageing', (tester) async {
      await pumpTab(tester, demoAccounting());

      expect(find.byKey(const ValueKey('acc-bill-table')), findsOneWidget);
      // 13,924 less the 590 debit note.
      expect(textOf(tester, 'acc-bill-out-b-42'), '₹13,334');
      expect(textOf(tester, 'acc-bill-out-b-40'), '₹8,400');
      expect(find.text('Due in 15 days'), findsOneWidget);
      expect(find.text('10 days overdue'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('acc-ap-age-current')), matching: find.textContaining('13,334')),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('acc-ap-age-d1')), matching: find.textContaining('8,400')),
          findsOneWidget);
      // The settled bill carries no due note and no outstanding.
      expect(textOf(tester, 'acc-bill-out-b-38'), '₹0');
    });

    testWidgets('status filter asks the server for that status', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await openSelect<String>(tester, 'acc-bill-status');
      await tester.tap(find.text('Paid').last);
      await tester.pumpAndSettle();
      expect(repo.lastBillsStatus, BillStatuses.paid);
      expect(find.byKey(const ValueKey('acc-bill-out-b-38')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-bill-out-b-42')), findsNothing);
    });

    testWidgets('narrow screens show cards', (tester) async {
      await pumpTab(tester, demoAccounting(), size: const Size(420, 1600));
      expect(find.byKey(const ValueKey('acc-bill-table')), findsNothing);
      expect(find.byKey(const ValueKey('acc-bill-card-b-42')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-bill-card-b-40')), findsOneWidget);
    });

    testWidgets('a storekeeper without edit cannot pay', (tester) async {
      await pumpTab(
        tester,
        demoAccounting(),
        session: accountingSession(permissions: {
          Perm.accountingView: grant(AccessLevel.view),
          Perm.accountingPayables: grant(AccessLevel.view),
          Perm.reportsView: grant(AccessLevel.view),
        }),
      );
      expect(find.byKey(const ValueKey('acc-pay-bills')), findsNothing);
      expect(find.byKey(const ValueKey('acc-bill-open-b-42')), findsOneWidget);
    });
  });

  group('Bill detail', () {
    testWidgets('shows the GRN link, debit note and outstanding', (tester) async {
      await pumpTab(tester, demoAccounting());
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-open-b-42')));
      expect(find.byKey(const ValueKey('acc-bill-grn')), findsOneWidget);
      expect(find.textContaining('GRN-0101'), findsWidgets);
      expect(find.byKey(const ValueKey('acc-bill-outstanding')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-bill-edit')), findsOneWidget);
    });

    testWidgets('editing the GST sends only the changed fields', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-open-b-42')));
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-edit')));
      await typeInto(tester, fieldIn('acc-bill-edit-gst'), '2000');
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-save')));

      final sent = repo.lastBillEdit!;
      expect(sent.gstAmount, '2000.00');
      expect(sent.taxableValue, isNull);
      expect(sent.dueDate, isNull);
    });

    testWidgets('a taxable value below what is already paid is refused', (tester) async {
      final repo = MockAccountingRepository(
        now: boardNow,
        bills: const [
          AccBill(
            id: 'b-p',
            number: 'BILL-0060',
            vendorId: 'v-sunrise',
            vendorName: 'Sunrise Traders',
            billDate: '2026-11-10',
            dueDate: '2026-12-10',
            taxableValue: '10000.00',
            total: '10000.00',
            paid: '6000.00',
            status: BillStatuses.partlyPaid,
          ),
        ],
      );
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-open-b-p')));
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-edit')));
      await typeInto(tester, fieldIn('acc-bill-edit-taxable'), '5000');
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-save')));
      expect(repo.lastBillEdit, isNull);
    });
  });

  group('Pay bills', () {
    testWidgets('paying a bill from its detail sends the allocation', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-open-b-42')));
      await tapVisible(tester, find.byKey(const ValueKey('acc-bill-pay')));

      // The bill starts fully allocated; pay part of it.
      await typeInto(tester, fieldIn('acc-pay-amount'), '10000');
      await typeInto(tester, fieldIn('acc-pay-reference'), 'UTR-991');
      await tapVisible(tester, find.byKey(const ValueKey('acc-pay-submit')));

      final sent = repo.lastPayment!;
      expect(sent.vendorId, 'v-sunrise');
      expect(sent.amount, '10000.00');
      expect(sent.paidFrom, PayableSources.bank);
      expect(sent.mode, PayableModes.neft);
      expect(sent.reference, 'UTR-991');
      expect(sent.allocations.length, 1);
      expect(sent.allocations.first.billId, 'b-42');
      expect(sent.allocations.first.amount, '10000.00');

      // The list reloads: 13,334 less 10,000.
      expect(textOf(tester, 'acc-bill-out-b-42'), '₹3,334');
      expect(find.text('Partly paid'), findsWidgets);
    });

    testWidgets('an amount is split across a vendor\'s bills, oldest due first', (tester) async {
      final repo = MockAccountingRepository(now: boardNow, bills: twoSunriseBills());
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-pay-bills')));

      await typeInto(tester, fieldIn('acc-pay-amount'), '4000');
      expect(tester.widget<TextField>(find.byKey(const ValueKey('acc-alloc-b-old'))).controller!.text, '3000');
      expect(tester.widget<TextField>(find.byKey(const ValueKey('acc-alloc-b-new'))).controller!.text, '1000');

      await tapVisible(tester, find.byKey(const ValueKey('acc-pay-submit')));
      final sent = repo.lastPayment!;
      expect(sent.amount, '4000.00');
      expect({for (final a in sent.allocations) a.billId: a.amount}, {'b-old': '3000.00', 'b-new': '1000.00'});
    });

    testWidgets('an amount above what is owed is refused and nothing is sent', (tester) async {
      final repo = MockAccountingRepository(now: boardNow, bills: twoSunriseBills());
      await pumpTab(tester, repo);
      await tapVisible(tester, find.byKey(const ValueKey('acc-pay-bills')));
      await typeInto(tester, fieldIn('acc-pay-amount'), '9000');
      expect(find.textContaining('8,000'), findsWidgets);
      expect(repo.lastPayment, isNull);
    });
  });
}
