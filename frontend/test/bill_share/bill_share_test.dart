// Bill on WhatsApp (Dec 2026): the staff dialog with and without a connected
// WhatsApp account, the wa.me link, and the guest's bill page.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/router/app_router.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/bill_share/data/bill_share_repository.dart';
import 'package:pos_billing/features/bill_share/presentation/public_bill_screen.dart';
import 'package:pos_billing/features/bill_share/presentation/share_bill_dialog.dart';

import '../crm/crm_test_helpers.dart';

class _FakeBills extends BillShareRepository {
  _FakeBills({this.live = true, this.onFile, this.last}) : super(Dio());

  final bool live;
  final String? onFile;
  final BillMessage? last;
  Object? linkError;
  Object? sendError;
  final sent = <String?>[];

  @override
  Future<BillLink> link(String orderId) async {
    if (linkError != null) throw linkError!;
    return BillLink(live: live, url: 'https://x/#/bill/t', text: 'Your bill: https://x/#/bill/t', customerPhoneMasked: onFile, lastMessage: last);
  }

  @override
  Future<BillMessage> send(String orderId, {String? phone}) async {
    sent.add(phone);
    if (sendError != null) throw sendError!;
    return const BillMessage(phoneMasked: '98••••••10', status: 'QUEUED');
  }
}

final _opened = <Uri>[];

Future<void> _openDialog(WidgetTester tester, _FakeBills bills, {bool canOpen = true}) async {
  _opened.clear();
  useSurface(tester, const Size(360, 760));
  await tester.pumpWidget(crmTestApp(
    repo: demoCrm(),
    overrides: [
      billShareRepositoryProvider.overrideWithValue(bills),
      billLinkOpenerProvider.overrideWithValue((uri) async {
        _opened.add(uri);
        return canOpen;
      }),
    ],
    child: Scaffold(
      body: Builder(
        builder: (context) => TextButton(onPressed: shareBillAction(context, 'o-1'), child: const Text('go')),
      ),
    ),
  ));
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

final _bill = {
  'seller': {'legalName': 'Hop Pvt Ltd', 'outletName': 'Hop House', 'address': '1 Main St', 'gstin': '33ABC'},
  'invoiceNumber': 'INV-7',
  'issuedAt': '2026-12-29T07:34:16.125Z',
  'orderNumber': 'A-1',
  'orderType': 'TAKEAWAY',
  'tableName': null,
  'status': 'PAID',
  'items': [
    {'name': 'Chicken Biryani with a rather long name', 'detail': 'Large', 'quantity': 2, 'amount': '1000.00'},
  ],
  'totals': {
    'subtotal': '1000.00', 'discount': '100.00', 'serviceCharge': '0.00', 'taxTotal': '45.00', 'roundOff': '0.00', 'grandTotal': '945.00', 'tip': '0.00',
    'taxes': [
      {'name': 'CGST', 'rate': '2.50', 'amount': '22.50'},
      {'name': 'SGST', 'rate': '2.50', 'amount': '22.50'},
    ],
  },
  'payments': [
    {'method': 'UPI', 'amount': '945.00'},
  ],
};

Future<void> _openBill(WidgetTester tester, Future<PublicBill> Function() load) async {
  useSurface(tester, const Size(360, 900));
  await tester.pumpWidget(crmTestApp(
    repo: demoCrm(),
    overrides: [publicBillProvider.overrideWith((ref, token) => load())],
    child: const PublicBillScreen(publicToken: 't'),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sends once the number is valid and the guest asked', (tester) async {
    final bills = _FakeBills();
    await _openDialog(tester, bills);
    await _tap(tester, 'bill-consent');
    await tester.enterText(fieldIn('bill-phone'), '98765');
    await tester.pump();
    await _tap(tester, 'bill-send');
    expect(bills.sent, isEmpty);
    await tester.enterText(fieldIn('bill-phone'), '98765 43210');
    await tester.pump();
    await _tap(tester, 'bill-send');
    expect(bills.sent, ['98765 43210']);
    expect(find.byType(ShareBillDialog), findsNothing);
    expect(find.text('Sending the bill to 98••••••10'), findsOneWidget);
  });

  testWidgets('without consent nothing is sent; the number on file works with an empty field', (tester) async {
    final bills = _FakeBills(onFile: '98••••••01', last: const BillMessage(phoneMasked: '98••••••01', status: 'FAILED'));
    await _openDialog(tester, bills);
    expect(find.text('Last sent to 98••••••01: not delivered'), findsOneWidget);
    await _tap(tester, 'bill-send');
    expect(bills.sent, isEmpty);
    await _tap(tester, 'bill-consent');
    await _tap(tester, 'bill-send');
    expect(bills.sent, [null]);
  });

  testWidgets('a refused send keeps the dialog open with the reason', (tester) async {
    final bills = _FakeBills(onFile: '98••••••01')..sendError = const ApiError(status: 429, message: 'This bill was already sent 5 times');
    await _openDialog(tester, bills);
    await _tap(tester, 'bill-consent');
    await _tap(tester, 'bill-send');
    expect(find.text('This bill was already sent 5 times'), findsOneWidget);
    expect(find.byType(ShareBillDialog), findsOneWidget);
  });

  testWidgets('not connected: only this device\'s WhatsApp is offered', (tester) async {
    await _openDialog(tester, _FakeBills(live: false, onFile: '98••••••01'));
    expect(find.byKey(const ValueKey('bill-not-live')), findsOneWidget);
    expect(find.byKey(const ValueKey('bill-send')), findsNothing);
    await tester.enterText(fieldIn('bill-phone'), '9876543210');
    await _tap(tester, 'bill-open-whatsapp');
    expect(_opened.single.toString(), startsWith('https://wa.me/919876543210?text=Your%20bill'));
    expect(find.byType(ShareBillDialog), findsNothing);
  });

  testWidgets('says so when WhatsApp cannot be opened, and when the bill cannot be shared', (tester) async {
    await _openDialog(tester, _FakeBills(live: false), canOpen: false);
    await _tap(tester, 'bill-open-whatsapp');
    expect(find.text('Could not open WhatsApp on this device.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _openDialog(tester, _FakeBills()..linkError = const ApiError(status: 409, message: 'The bill can be shared once it is paid'));
    expect(find.text('The bill can be shared once it is paid'), findsOneWidget);
  });

  testWidgets('a toast with an action closes by itself, so it never covers the till', (tester) async {
    await tester.pumpWidget(crmTestApp(
      repo: demoCrm(),
      child: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppToast(context, 'Paid.', actionLabel: 'WhatsApp bill', onAction: () {}),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp bill'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp bill'), findsNothing);
  });

  test('wa.me link: Indian default, kept country code, no number when unusable', () {
    expect(whatsappShareUri('98765 43210', 'a&b #1').toString(), 'https://wa.me/919876543210?text=a%26b%20%231');
    expect(whatsappShareUri('+44 7700 900123', 'x').path, '/447700900123');
    expect(whatsappShareUri('', 'x').path, '/');
    expect(whatsappShareUri('123', 'x').path, '/');
  });

  test('the bill page needs no login', () {
    expect(isBillPublicPath('/bill/abc'), isTrue);
    expect(isBillPublicPath('/bill'), isFalse);
    expect(isBillPublicPath('/bill/abc/x'), isFalse);
  });

  testWidgets('guest bill shows seller, GST split, discount and total', (tester) async {
    await _openBill(tester, () async => PublicBill.fromJson(_bill));
    for (final text in ['Hop House', 'GSTIN 33ABC', 'Invoice INV-7', 'CGST 2.5%', 'Discount', '₹945.00', 'Paid by UPI']) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    expect(find.text('Service charge'), findsNothing);
    expect(find.byKey(const ValueKey('bill-status-PAID')), findsOneWidget);
  });

  testWidgets('guest bill: refunded, unknown link, and retry after a network fault', (tester) async {
    await _openBill(tester, () async => PublicBill.fromJson({..._bill, 'status': 'REFUNDED'}));
    expect(find.text('Refunded'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _openBill(tester, () async => throw const ApiError(status: 404, message: 'x'));
    expect(find.byKey(const ValueKey('bill-not-found')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    var calls = 0;
    await _openBill(tester, () async => ++calls == 1 ? throw const ApiError(status: 0, message: 'x') : PublicBill.fromJson(_bill));
    await _tap(tester, 'bill-retry');
    expect(find.text('Invoice INV-7'), findsOneWidget);
  });
}
