import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/floor/data/floor_repository.dart';
import 'package:pos_billing/features/pos/data/offline_queue.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';
import 'package:pos_billing/features/pos/presentation/pos_order_controller.dart';
import 'package:pos_billing/features/pos/presentation/pos_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../mo/mo_test_helpers.dart';

final _tables = [
  const TableView(id: 't1', name: 'T1', areaId: 'in', seats: 2, shape: 'SQUARE', status: 'FREE'),
  TableView(
    id: 't2',
    name: 'T2',
    areaId: 'in',
    seats: 4,
    shape: 'SQUARE',
    status: 'OCCUPIED',
    order: TableOrderSummary(
      id: 'o2',
      orderNumber: 'A-116',
      covers: 4,
      grandTotal: '4615.00',
      openedAt: DateTime.now().subtract(const Duration(minutes: 52)),
      waiterName: 'Ravi Kumar',
    ),
  ),
  const TableView(id: 'r1', name: 'R1', areaId: 'roof', seats: 4, shape: 'SQUARE', status: 'FREE'),
];

Future<void> _open(WidgetTester tester, Size size) async {
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(
    child: const PosScreen(),
    session: moSession(permissions: {Perm.salesOrdersTake: grant(AccessLevel.edit)}),
    overrides: [
      // No Hive in widget tests: the offline queue never loads, so its banner stays hidden.
      offlineOrderQueueProvider.overrideWith((ref) => Completer<OfflineOrderQueue>().future),
      posTablesProvider.overrideWith((ref) async => _tables),
      floorAreasProvider.overrideWith((ref) async => const [
            FloorArea(id: 'in', name: 'Indoor'),
            FloorArea(id: 'roof', name: 'Rooftop'),
          ]),
    ],
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('tablet: busy tables show time, spend and server; takeaway panel beside', (tester) async {
    await _open(tester, const Size(1180, 820));
    expect(find.text('52m'), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-table-spend-t2')), findsOneWidget);
    expect(find.text('RK'), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-quick-takeaway')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pos-area-roof')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pos-table-r1')), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-table-t1')), findsNothing);
  });

  testWidgets('phone: Takeaway button opens the quick takeaway sheet', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('pos-quick-takeaway')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pos-takeaway-fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pos-takeaway-mobile')), findsOneWidget);
  });
}
