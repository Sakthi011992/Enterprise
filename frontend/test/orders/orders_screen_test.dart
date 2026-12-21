import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/orders/data/orders_repository.dart';
import 'package:pos_billing/features/orders/presentation/orders_screen.dart';

import '../mo/mo_test_helpers.dart';

const _rows = [
  OrderRow(id: 'a', orderNumber: 'A-118', type: 'DINE_IN', status: 'BILLED', grandTotal: '2380.00', tableName: 'T4'),
  OrderRow(id: 'b', orderNumber: 'A-117', type: 'TAKEAWAY', status: 'PAID', grandTotal: '540.00'),
  OrderRow(
      id: 'c', orderNumber: 'SW-48190', type: 'DELIVERY', status: 'PAID', grandTotal: '520.00', source: 'AGGREGATOR'),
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

/// Opens the Filters sheet and picks [option] in the dropdown with [key].
Future<void> _pick(WidgetTester tester, String key, String option) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _openFilters(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('orders-filters')));
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in const [('phone', Size(360, 780)), ('tablet', Size(820, 1180)), ('web', Size(1440, 900))]) {
    testWidgets('$name: no filter bars above the list, only search and Filters', (tester) async {
      await _open(tester, size);
      expect(find.byType(AppSegmentedBar), findsNothing);
      expect(find.text('Yesterday'), findsNothing);
      expect(find.text('All 4'), findsNothing);
      expect(find.byKey(const ValueKey('orders-search')), findsOneWidget);
      expect(find.text('Filters'), findsOneWidget);
      expect(find.byKey(const ValueKey('orders-filter-summary')), findsNothing);
      expect(_queries.last.days, 1, reason: 'Today is the default period');
      expect(_queries.last.endDaysAgo, 0);
    });
  }

  testWidgets('scenario: cashier on a phone finds yesterday\'s paid orders through Filters, then clears',
      (tester) async {
    await _open(tester, const Size(360, 780));
    expect(find.byKey(const ValueKey('order-card-a')), findsOneWidget);

    await _openFilters(tester);
    expect(find.text('Period'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);

    await _pick(tester, 'orders-date', 'Yesterday');
    expect(_queries.last.days, 1);
    expect(_queries.last.endDaysAgo, 1);

    await _pick(tester, 'orders-status', 'Paid 2');
    await _done(tester);

    expect(find.text('Filters on'), findsOneWidget);
    expect(find.text('Showing Yesterday · Paid · 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-card-a')), findsNothing);
    expect(find.byKey(const ValueKey('order-card-b')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('orders-filter-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Filters'), findsOneWidget);
    expect(find.byKey(const ValueKey('orders-filter-summary')), findsNothing);
    expect(find.byKey(const ValueKey('order-card-a')), findsOneWidget);
    await _openFilters(tester);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('status options in the sheet carry counts', (tester) async {
    await _open(tester, const Size(1180, 820));
    await _openFilters(tester);
    await tester.tap(find.byKey(const ValueKey('orders-status')));
    await tester.pumpAndSettle();
    for (final label in ['Open 1', 'Unpaid 1', 'Paid 2', 'Refunds 0', 'Online 1']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('reset in the sheet goes back to today, all orders', (tester) async {
    await _open(tester, const Size(820, 1180));
    await _openFilters(tester);
    await _pick(tester, 'orders-date', '30 days');
    expect(_queries.last.days, 30);
    await tester.tap(find.byKey(const ValueKey('orders-filters-reset')));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.byKey(const ValueKey('orders-filters-reset')), findsNothing);
    await _done(tester);
    expect(find.text('Filters'), findsOneWidget);
  });

  testWidgets('phone shows cards', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('order-card-a')), findsOneWidget);
  });
}
