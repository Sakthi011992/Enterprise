// Widget tests for the redesigned Pay screen (Dec 2026,
// agents/designer/designs/pay-screen/HANDOFF.md): UPI first with a QR from the
// outlet's UPI ID, cash plus UPI, tip on the QR, and the no-UPI-ID fallback.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';
import 'package:pos_billing/features/pos/data/pos_repository.dart';
import 'package:pos_billing/features/pos/presentation/pay_math.dart';
import 'package:pos_billing/features/pos/presentation/pay_screen.dart';

import '../crm/crm_test_helpers.dart';

/// One ₹1,000 bill at table R1; the menu carries the outlet's UPI settings.
class _FakePos extends PosRepository {
  _FakePos({this.upiId}) : super(Dio());

  final String? upiId;
  PaymentRequest? lastPayment;

  static OrderView openBill() => OrderView.fromJson({
        'id': 'o-1',
        'orderNumber': 'A-12',
        'type': 'DINE_IN',
        'status': 'BILLED',
        'covers': 2,
        'table': {'id': 't-1', 'name': 'R1'},
        'items': [
          {'id': 'i1', 'name': 'Chicken Biryani', 'quantity': 2, 'status': 'SENT', 'unitPrice': '500.00', 'gross': '1000.00', 'discount': '0.00', 'net': '1000.00', 'tax': '0.00', 'total': '1000.00'},
        ],
        'totals': {'subtotal': '1000.00', 'grandTotal': '1000.00', 'due': '1000.00', 'paid': '0.00'},
      });

  @override
  Future<OrderView> order(String id) async => openBill();

  @override
  Future<PosMenu> menu() async => PosMenu.fromJson({
        'settings': {'upiId': upiId, 'upiPayeeName': 'Hop House'},
      });

  @override
  Future<PayResult> pay(String orderId, PaymentRequest request) async {
    lastPayment = request;
    return PayResult(order: openBill(), change: '0.00');
  }
}

Future<_FakePos> _pump(WidgetTester tester, {String? upiId = 'venue@okbank', Size size = const Size(1180, 820)}) async {
  final pos = _FakePos(upiId: upiId);
  useSurface(tester, size);
  await tester.pumpWidget(crmTestApp(
    repo: demoCrm(),
    overrides: [posRepositoryProvider.overrideWithValue(pos)],
    child: const PayScreen(orderId: 'o-1'),
  ));
  await _settle(tester);
  return pos;
}

/// The UPI panel's "waiting" spinner never stops, so pumpAndSettle would time
/// out: pump a few frames instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

void main() {
  testWidgets('UPI first: QR with the amount, payee and UPI ID; Paid by UPI sends one UPI line', (tester) async {
    final pos = await _pump(tester);
    expect(find.byKey(const ValueKey('pay-upi-qr')), findsOneWidget);
    expect(find.text('₹1,000.00'), findsWidgets); // To pay box and the QR amount
    expect(find.text('Hop House · UPI ID venue@okbank'), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-split-bar')), findsOneWidget);
    // Tender tiles are 76 px (till rule).
    expect(tester.getSize(find.byKey(const ValueKey('pay-tender-upi'))).height, 76);

    await _tap(tester, find.byKey(const ValueKey('pay-upi-ref-toggle')));
    await tester.enterText(fieldIn('pay-upi-ref'), 'UTR123');
    await tester.pump();
    await _tap(tester, find.text('Paid by UPI · ₹1,000.00'));
    expect(pos.lastPayment!.payments.map((p) => p.toJson()).toList(), [
      {'method': 'UPI', 'amount': '1000.00', 'reference': 'UTR123'},
    ]);
  });

  testWidgets('a 10% tip goes on the QR and is sent as the tip', (tester) async {
    final pos = await _pump(tester);
    await _tap(tester, find.byKey(const ValueKey('pay-tip-10')));
    expect(find.text('₹1,100.00'), findsWidgets);
    await _tap(tester, find.byKey(const ValueKey('pay-complete')));
    expect(pos.lastPayment!.tipAmount, '100.00');
    expect(pos.lastPayment!.payments.single.amount, '1000.00');
  });

  testWidgets('₹500 cash, then UPI covers the rest', (tester) async {
    final pos = await _pump(tester);
    await _tap(tester, find.byKey(const ValueKey('pay-tender-cash')));
    await _tap(tester, find.text('₹500'));
    await _tap(tester, find.byKey(const ValueKey('pay-tender-upi')));
    expect(find.text('Paid by UPI · ₹500.00'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('pay-complete')));
    expect(pos.lastPayment!.payments.map((p) => '${p.method} ${p.amount}'), ['CASH 500.00', 'UPI 500.00']);
  });

  testWidgets('no UPI ID: starts on Cash; the UPI tile explains there is no QR', (tester) async {
    await _pump(tester, upiId: null);
    expect(find.byKey(const ValueKey('pay-key-1')), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('pay-tender-upi')));
    expect(find.byKey(const ValueKey('pay-upi-qr')), findsNothing);
    expect(find.textContaining('No UPI ID set for this outlet'), findsOneWidget);
  });

  testWidgets('phone: one column, no overflow', (tester) async {
    await _pump(tester, size: const Size(390, 844));
    expect(find.byKey(const ValueKey('pay-upi-qr')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('UPI helpers', () {
    test('upiPayUri encodes the payee, amount and note', () {
      expect(
        upiPayUri(upiId: 'venue@okbank', payeeName: 'Hop House', amount: 2216, note: 'Order A-1'),
        'upi://pay?pa=venue%40okbank&pn=Hop%20House&am=2216.00&cu=INR&tn=Order%20A-1',
      );
      expect(upiPayUri(upiId: 'v@ybl', amount: 10.5), 'upi://pay?pa=v%40ybl&am=10.50&cu=INR');
    });

    test('nonCashAmount adds the tip only when no cash was given', () {
      final plan = planTender(due: 1000, tipChoice: '10', cash: 0, useUpi: true, upi: double.maxFinite, useCard: false);
      expect(nonCashAmount(plan.upiApplied, plan, 0), 1100);
      final mixed = planTender(due: 1000, tipChoice: '10', cash: 600, useUpi: true, upi: double.maxFinite, useCard: false);
      expect(mixed.upiApplied, 400);
      expect(nonCashAmount(mixed.upiApplied, mixed, 600), 400);
    });
  });
}
