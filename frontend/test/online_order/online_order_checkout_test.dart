import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/features/online_order/data/online_order_models.dart';
import 'package:pos_billing/features/online_order/data/online_order_repository.dart';
import 'package:pos_billing/features/online_order/presentation/online_order_screen.dart';

import 'order_test_helpers.dart';

/// A mock whose place call is refused the way the server does for a stale quote.
class _RefusingRepo extends MockOnlineOrderRepository {
  @override
  Future<OrderPlaced> placeOrder(String outletCode, String orderToken, PlaceOrderRequest request) async =>
      throw const ApiError(
        status: 422,
        code: 'QUOTE_INVALID',
        message: 'Quote invalid',
        details: {
          'errors': ['PINCODE'],
        },
      );
}

/// Two Paneer Butter Masala on delivery, then to the checkout page.
Future<void> _toCheckout(WidgetTester tester) async {
  await tapKey(tester, const Key('ord-mode-delivery'));
  await tapKey(tester, const Key('ord-add-p-pbm'));
  await tapKey(tester, const Key('ord-opt-o-mild'));
  await tapKey(tester, const Key('ord-sheet-qty-inc'));
  await tapKey(tester, const Key('ord-sheet-add'));
  await tapKey(tester, const Key('ord-cart-bar'));
  await tapKey(tester, const Key('ord-checkout'));
  expect(find.byKey(const Key('ord-checkout-page')), findsOneWidget);
}

Future<void> _verifyPhone(WidgetTester tester, {String phone = '98765 43210'}) async {
  await enter(tester, 'ord-name', 'Deepa');
  await enter(tester, 'ord-phone', phone);
  await tapKey(tester, const Key('ord-otp-send'));
  await enter(tester, 'ord-otp-code', '123456');
  await tapKey(tester, const Key('ord-otp-verify'));
}

void main() {
  testWidgets('checkout shows the quote and the delivery fields', (tester) async {
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
    await _toCheckout(tester);
    expect(textOf(tester, 'ord-sum-total'), '₹777');
    expect(find.byKey(const Key('ord-pincode')), findsOneWidget);
    expect(find.byKey(const Key('ord-pay-CASH_ON_DELIVERY')), findsOneWidget);
    expect(find.byKey(const Key('ord-pay-UPI_ON_DELIVERY')), findsOneWidget);
    expect(find.byKey(const Key('ord-slot-asap')), findsOneWidget);
    expect(find.byKey(const Key('ord-slot-0')), findsOneWidget); // 7:30 pm
    // Marketing consent starts unticked.
    expect(tester.widget<Checkbox>(find.descendant(of: find.byKey(const Key('ord-consent')), matching: find.byType(Checkbox))).value, isFalse);
  });

  testWidgets('a pincode we do not serve says so', (tester) async {
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
    await _toCheckout(tester);
    await enter(tester, 'ord-pincode', '641035');
    await settleOrder(tester);
    expect(find.text("We don't deliver to 641035 yet"), findsOneWidget);
    // A served pincode clears it.
    await enter(tester, 'ord-pincode', '641004');
    await settleOrder(tester);
    expect(find.text("We don't deliver to 641035 yet"), findsNothing);
    expect(find.textContaining("We don't deliver"), findsNothing);
  });

  testWidgets('placing without the details lists what is missing', (tester) async {
    final repo = MockOnlineOrderRepository();
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), repo);
    await _toCheckout(tester);
    await tapKey(tester, const Key('ord-place'));
    expect(find.byKey(const Key('ord-errors')), findsOneWidget);
    expect(find.text('Enter your name'), findsWidgets);
    expect(repo.placed, isEmpty);
  });

  testWidgets('OTP, then place goes to tracking with the order token', (tester) async {
    final repo = MockOnlineOrderRepository();
    String? token;
    await pumpOrder(
      tester,
      OnlineOrderScreen(outletCode: 'MAIN', onPlaced: (_, t) => token = t),
      repo,
    );
    await _toCheckout(tester);
    await enter(tester, 'ord-name', 'Deepa');
    await enter(tester, 'ord-phone', '98765 43210');
    await tapKey(tester, const Key('ord-otp-send'));
    expect(repo.otpPhones, ['9876543210']);
    // A wrong code is refused.
    await enter(tester, 'ord-otp-code', '000000');
    await tapKey(tester, const Key('ord-otp-verify'));
    expect(find.byKey(const Key('ord-otp-error')), findsOneWidget);
    expect(find.byKey(const Key('ord-verified')), findsNothing);
    await enter(tester, 'ord-otp-code', '123456');
    await tapKey(tester, const Key('ord-otp-verify'));
    expect(find.byKey(const Key('ord-verified')), findsOneWidget);

    await enter(tester, 'ord-line1', '12 Race Course Road');
    await enter(tester, 'ord-pincode', '641004');
    await settleOrder(tester);
    await tapKey(tester, const Key('ord-consent'));
    await tapKey(tester, const Key('ord-place'));

    expect(repo.placed, hasLength(1));
    final body = repo.placed.single.toJson();
    expect(body['mode'], 'DELIVERY');
    expect(body['paymentMode'], 'CASH_ON_DELIVERY');
    expect(body['marketingConsent'], isTrue);
    expect((body['address'] as Map)['pincode'], '641004');
    expect(body['slot'], isNull);
    expect(token, 'mock-track-1');
    // The cart was emptied.
    expect(find.byKey(const Key('ord-cart-bar')), findsNothing);
  });

  testWidgets('pay-at-pickup is the only payment for pickup', (tester) async {
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
    await tapKey(tester, const Key('ord-add-p-egg'));
    await tapKey(tester, const Key('ord-add-p-egg'));
    await tapKey(tester, const Key('ord-cart-bar'));
    await tapKey(tester, const Key('ord-checkout'));
    expect(find.byKey(const Key('ord-pay-PAY_AT_PICKUP')), findsOneWidget);
    expect(find.byKey(const Key('ord-pay-CASH_ON_DELIVERY')), findsNothing);
    expect(find.byKey(const Key('ord-pincode')), findsNothing);
  });

  testWidgets('too many OTP requests shows the rate-limit message', (tester) async {
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
    await _toCheckout(tester);
    await enter(tester, 'ord-phone', '9999999999');
    await tapKey(tester, const Key('ord-otp-send'));
    expect(find.byKey(const Key('ord-otp-error')), findsOneWidget);
    expect(find.textContaining('Too many codes requested'), findsOneWidget);
  });

  testWidgets('resend is locked while the timer runs', (tester) async {
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository(),
        resendSeconds: 2);
    await _toCheckout(tester);
    await enter(tester, 'ord-phone', '98765 43210');
    await tapKey(tester, const Key('ord-otp-send'));
    expect(pressedOf(tester, const Key('ord-otp-resend')), isNull);
    expect(find.textContaining('Resend in'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(pressedOf(tester, const Key('ord-otp-resend')), isNotNull);
  });

  testWidgets('QUOTE_INVALID from the server shows the problems', (tester) async {
    final repo = _RefusingRepo();
    await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), repo);
    await _toCheckout(tester);
    await _verifyPhone(tester);
    await enter(tester, 'ord-line1', '12 Race Course Road');
    await enter(tester, 'ord-pincode', '641004');
    await settleOrder(tester);
    await tapKey(tester, const Key('ord-place'));
    expect(find.byKey(const Key('ord-place-error')), findsOneWidget);
    expect(find.text("We don't deliver to 641004 yet"), findsOneWidget);
  });
}
