import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/crm/data/crm_models.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';
import 'package:pos_billing/features/pos/data/pos_repository.dart';
import 'package:pos_billing/features/pos/presentation/pay_screen.dart';

import 'crm_test_helpers.dart';

/// Serves one open bill of ₹1,000 and records the payment it receives.
class _FakePos extends PosRepository {
  _FakePos() : super(Dio());

  PaymentRequest? paid;

  static OrderView openBill() => OrderView.fromJson({
        'id': 'o-1',
        'orderNumber': 'A-12',
        'type': 'DINE_IN',
        'status': 'BILLED',
        'covers': 2,
        'totals': {'subtotal': '1000.00', 'grandTotal': '1000.00', 'due': '1000.00', 'paid': '0.00'},
      });

  @override
  Future<OrderView> order(String id) async => openBill();

  @override
  Future<PayResult> pay(String orderId, PaymentRequest request) async {
    paid = request;
    // Still open, so the screen stays and no router is needed.
    return PayResult(order: openBill(), change: '0.00');
  }
}

Future<_FakePos> pumpPay(WidgetTester tester, MockCrmRepository crm) async {
  final pos = _FakePos();
  useSurface(tester, const Size(1200, 1600));
  await tester.pumpWidget(crmTestApp(
    repo: crm,
    overrides: [posRepositoryProvider.overrideWithValue(pos)],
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

const _loyalty = OrderLoyalty(
  customerId: 'c-anita',
  balance: 48,
  redeemablePoints: 48,
  redeemableValue: '12.00',
  pointValue: 0.25,
);

const _deposit = ReservationDeposit(reservationId: 'r-9', amount: '1500.00', method: 'UPI');

void main() {
  testWidgets('no chips when the order has no customer and no deposit', (tester) async {
    await pumpPay(tester, demoCrm());
    expect(find.byKey(const ValueKey('pay-crm-extras')), findsNothing);
    expect(find.text('Complete payment'), findsOneWidget);
  });

  testWidgets('Redeem points offers the capped amount from the loyalty lookup', (tester) async {
    await pumpPay(tester, MockCrmRepository(loyalty: _loyalty));
    expect(find.text('Redeem points · up to 48 pts (₹12.00)'), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-deposit-chip')), findsNothing);
  });

  testWidgets('redeeming 40 points plus cash sends a LOYALTY line and a cash line', (tester) async {
    final pos = await pumpPay(tester, MockCrmRepository(loyalty: _loyalty));
    await tapVisible(tester, find.byKey(const ValueKey('pay-redeem-chip')));
    // Defaults to the most allowed.
    expect(find.text('48 points redeemed: ₹12.00'), findsOneWidget);

    await tester.enterText(fieldIn('pay-points-field'), '40');
    await tester.pump();
    expect(find.text('40 points redeemed: ₹10.00'), findsOneWidget);
    expect(find.text('₹990.00'), findsWidgets);

    await tapVisible(tester, find.text('Exact'));
    await tapVisible(tester, find.text('Complete payment'));

    final lines = pos.paid!.payments.map((p) => p.toJson()).toList();
    expect(lines, [
      {'method': 'LOYALTY', 'amount': '10.00', 'points': 40},
      {'method': 'CASH', 'amount': '990.00', 'tendered': '990.00'},
    ]);
  });

  testWidgets('typing more points than allowed is capped at the redeemable amount', (tester) async {
    final pos = await pumpPay(tester, MockCrmRepository(loyalty: _loyalty));
    await tapVisible(tester, find.byKey(const ValueKey('pay-redeem-chip')));
    await tester.enterText(fieldIn('pay-points-field'), '500');
    await tester.pump();
    expect(find.text('48 points redeemed: ₹12.00'), findsOneWidget);
    await tapVisible(tester, find.text('Exact'));
    await tapVisible(tester, find.text('Complete payment'));
    expect(pos.paid!.payments.first.points, 48);
    expect(pos.paid!.payments.first.amount, '12.00');
  });

  testWidgets('the deposit chip adds a line with the deposit method and reference', (tester) async {
    final pos = await pumpPay(tester, MockCrmRepository(deposit: _deposit));
    expect(find.text('Reservation deposit ₹1,500.00 available'), findsOneWidget);

    // Not covered until the deposit is applied.
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, 'Complete payment')).onPressed, isNull);

    await tapVisible(tester, find.byKey(const ValueKey('pay-deposit-chip')));
    // The bill is ₹1,000, so only that much of the deposit is applied.
    expect(find.text('Reservation deposit applied: ₹1,000.00'), findsOneWidget);
    await tapVisible(tester, find.text('Complete payment'));

    final lines = pos.paid!.payments.map((p) => p.toJson()).toList();
    expect(lines, [
      {'method': 'UPI', 'amount': '1000.00', 'reference': 'RESERVATION_DEPOSIT'},
    ]);
  });

  testWidgets('points and a deposit can be combined, points first', (tester) async {
    final pos = await pumpPay(tester, MockCrmRepository(loyalty: _loyalty, deposit: _deposit));
    await tapVisible(tester, find.byKey(const ValueKey('pay-redeem-chip')));
    await tapVisible(tester, find.byKey(const ValueKey('pay-deposit-chip')));
    expect(find.text('Reservation deposit applied: ₹988.00'), findsOneWidget);
    await tapVisible(tester, find.text('Complete payment'));
    final lines = pos.paid!.payments.map((p) => p.toJson()).toList();
    expect(lines.map((l) => l['method']), ['LOYALTY', 'UPI']);
    expect(lines[1]['amount'], '988.00');
  });
}
