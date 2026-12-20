import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/orders/data/orders_repository.dart';
import 'package:pos_billing/features/orders/presentation/orders_screen.dart';

import '../mo/mo_test_helpers.dart';

const _rows = [
  OrderRow(id: 'a', orderNumber: 'A-118', type: 'DINE_IN', status: 'BILLED', grandTotal: '2380.00', tableName: 'T4'),
  OrderRow(id: 'b', orderNumber: 'A-117', type: 'TAKEAWAY', status: 'PAID', grandTotal: '540.00'),
  OrderRow(id: 'c', orderNumber: 'SW-48190', type: 'DELIVERY', status: 'PAID', grandTotal: '520.00', source: 'AGGREGATOR'),
  OrderRow(id: 'd', orderNumber: 'A-116', type: 'DINE_IN', status: 'OPEN', grandTotal: '4615.00', tableName: 'T2'),
];

final _queries = <OrderQuery>[];

Future<void> _open(WidgetTester tester, Size size) async {
  _queries.clear();
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(
    child: const OrdersScreen(),
    overrides: [
      ordersSearchProvider.overrideWith((ref, q) async {
        _queries.add(q);
        return _rows;
      }),
    ],
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('status chips carry counts and filter on the device', (tester) async {
    await _open(tester, const Size(1180, 820));
    expect(find.text('All 4'), findsOneWidget);
    expect(find.text('Open 1'), findsOneWidget);
    expect(find.text('Unpaid 1'), findsOneWidget);
    expect(find.text('Paid 2'), findsOneWidget);
    expect(find.text('Online 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('orders-status-paid')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('A-118'), findsNothing);
    expect(find.text('A-117'), findsOneWidget);
  });

  testWidgets('Yesterday asks for one day ending a day ago', (tester) async {
    await _open(tester, const Size(1180, 820));
    await tester.tap(find.byKey(const ValueKey('orders-date-1')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_queries.last.days, 1);
    expect(_queries.last.endDaysAgo, 1);
  });

  testWidgets('phone shows cards', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('order-card-a')), findsOneWidget);
  });
}
