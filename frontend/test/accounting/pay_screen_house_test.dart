import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/accounting_providers.dart';
import 'package:pos_billing/features/accounting/data/accounting_repository.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';
import 'package:pos_billing/features/pos/data/pos_repository.dart';
import 'package:pos_billing/features/pos/presentation/pay_screen.dart';

import '../crm/crm_test_helpers.dart';

/// Serves one open bill of 1,000 and records the payment it receives.
class _FakePos extends PosRepository {
  _FakePos({this.customer}) : super(Dio());

  /// The `customer` object of the order view, or null for a walk-in.
  final Map<String, dynamic>? customer;

  PaymentRequest? paid;

  OrderView openBill() => OrderView.fromJson({
        'id': 'o-1',
        'orderNumber': 'A-12',
        'type': 'DINE_IN',
        'status': 'BILLED',
        'covers': 2,
        'totals': {'subtotal': '1000.00', 'grandTotal': '1000.00', 'due': '1000.00', 'paid': '0.00'},
        if (customer != null) 'customer': customer,
      });

  @override
  Future<OrderView> order(String id) async => openBill();

  @override
  Future<PayResult> pay(String orderId, PaymentRequest request) async {
    paid = request;
    return PayResult(order: openBill(), change: '0.00');
  }
}

Future<_FakePos> pumpPay(
  WidgetTester tester, {
  Map<String, dynamic>? customer,
  MockAccountingRepository? accounting,
}) async {
  final pos = _FakePos(customer: customer);
  useSurface(tester, const Size(1200, 1600));
  await tester.pumpWidget(crmTestApp(
    repo: MockCrmRepository(),
    overrides: [
      posRepositoryProvider.overrideWithValue(pos),
      accountingRepositoryProvider.overrideWithValue(accounting ?? MockAccountingRepository()),
      accountingClockProvider.overrideWithValue(() => DateTime(2026, 11, 20, 12)),
    ],
    child: const PayScreen(orderId: 'o-1'),
  ));
  await tester.pumpAndSettle();
  return pos;
}

Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

const _hotel = {'id': 'c-hotel', 'name': 'Hotel Grand'};

MockAccountingRepository tightAccount() => MockAccountingRepository(houseAccounts: const [
      HouseAccount(
        customerId: 'c-tight',
        name: 'Tight Co',
        creditLimit: '10000.00',
        balance: '9700.00',
      ),
    ]);

void main() {
  testWidgets('hidden when the order has no customer', (tester) async {
    await pumpPay(tester);
    expect(find.byKey(const ValueKey('pay-house-option')), findsNothing);
  });

  testWidgets('hidden when the customer has no house account', (tester) async {
    await pumpPay(tester, customer: {'id': 'c-walkin', 'name': 'Walk In'});
    expect(find.byKey(const ValueKey('pay-house-option')), findsNothing);
    expect(find.byKey(const ValueKey('pay-house-chip')), findsNothing);
  });

  testWidgets('hidden when the house account is disabled', (tester) async {
    final accounting = MockAccountingRepository(houseAccounts: const [
      HouseAccount(customerId: 'c-off', name: 'Off Co', enabled: false, creditLimit: '5000.00'),
    ]);
    await pumpPay(tester, customer: {'id': 'c-off', 'name': 'Off Co'}, accounting: accounting);
    expect(find.byKey(const ValueKey('pay-house-option')), findsNothing);
  });

  testWidgets('shows balance and limit for a customer with an account', (tester) async {
    await pumpPay(tester, customer: _hotel);
    expect(find.byKey(const ValueKey('pay-house-option')), findsOneWidget);
    expect(find.textContaining('House account · ₹15,500.00 of ₹50,000.00'), findsOneWidget);
  });

  testWidgets('charging 600 to the house account and 400 cash sends both lines', (tester) async {
    final pos = await pumpPay(tester, customer: _hotel);
    await tapVisible(tester, find.byKey(const ValueKey('pay-house-chip')));
    await tester.enterText(fieldIn('pay-house-amount'), '600');
    await tester.pump();
    expect(find.text('Charged to house account: ₹600.00'), findsOneWidget);

    await tapVisible(tester, find.text('Exact'));
    await tapVisible(tester, find.text('Complete payment'));

    final lines = pos.paid!.payments.map((p) => p.toJson()).toList();
    expect(lines, [
      {'method': 'HOUSE_ACCOUNT', 'amount': '600.00'},
      {'method': 'CASH', 'amount': '400.00', 'tendered': '400.00'},
    ]);
  });

  testWidgets('with no amount typed the whole bill goes on the account', (tester) async {
    final pos = await pumpPay(tester, customer: _hotel);
    await tapVisible(tester, find.byKey(const ValueKey('pay-house-chip')));
    expect(find.text('Charged to house account: ₹1,000.00'), findsOneWidget);
    await tapVisible(tester, find.text('Complete payment'));
    final lines = pos.paid!.payments.map((p) => p.toJson()).toList();
    expect(lines, [
      {'method': 'HOUSE_ACCOUNT', 'amount': '1000.00'},
    ]);
  });

  testWidgets('the charge is capped at the room under the credit limit', (tester) async {
    await pumpPay(tester, customer: {'id': 'c-tight', 'name': 'Tight Co'}, accounting: tightAccount());
    await tapVisible(tester, find.byKey(const ValueKey('pay-house-chip')));
    expect(find.text('Charged to house account: ₹300.00'), findsOneWidget);
    await tester.enterText(fieldIn('pay-house-amount'), '900');
    await tester.pump();
    expect(find.text('Charged to house account: ₹300.00'), findsOneWidget);
  });

  testWidgets('an account over its limit cannot be charged', (tester) async {
    await pumpPay(tester, customer: {'id': 'c-sea', 'name': 'Sea View Caterers'});
    expect(find.byKey(const ValueKey('pay-house-over')), findsOneWidget);
    final chip = find.byKey(const ValueKey('pay-house-chip'));
    await tester.ensureVisible(chip);
    await tester.tap(chip, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pay-house-amount')), findsNothing);
    expect(find.byKey(const ValueKey('pay-applied-house')), findsNothing);
  });

  testWidgets('the order can carry the house account itself', (tester) async {
    // No account behind the lookup: the option comes from the order view.
    final empty = MockAccountingRepository(houseAccounts: const []);
    await pumpPay(
      tester,
      customer: {
        'id': 'c-inline',
        'name': 'Inline Co',
        'houseAccount': {'enabled': true, 'creditLimit': '20000.00', 'balance': '2500.00'},
      },
      accounting: empty,
    );
    expect(find.byKey(const ValueKey('pay-house-option')), findsOneWidget);
    expect(find.textContaining('₹2,500.00 of ₹20,000.00'), findsOneWidget);
  });

  testWidgets('Complete payment is disabled until the house charge plus cash covers the bill', (tester) async {
    await pumpPay(tester, customer: _hotel);
    await tapVisible(tester, find.byKey(const ValueKey('pay-house-chip')));
    await tester.enterText(fieldIn('pay-house-amount'), '600');
    await tester.pump();
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, 'Complete payment')).onPressed, isNull);
  });
}
