// Widget and helper tests for the redesigned floor plan (Dec 2026, option B,
// agents/designer/designs/floor-plan/HANDOFF.md): area counts, legend counts,
// tiles with guests / time / spend / server, long stay, side panel, list view
// and the phone bottom sheet.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/floor/data/floor_repository.dart';
import 'package:pos_billing/features/floor/domain/floor_stats.dart';
import 'package:pos_billing/features/floor/presentation/floor_plan_screen.dart';
import 'package:pos_billing/features/guest_requests/data/guest_requests_providers.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';
import 'package:pos_billing/features/pos/data/pos_repository.dart';

import '../crm/crm_test_helpers.dart';

final _now = DateTime.now();

Map<String, dynamic> _table(String id, String name, int x, int y,
        {String area = 'a-roof', String status = 'FREE', String shape = 'SQUARE', Map<String, dynamic>? order}) =>
    {'id': id, 'name': name, 'areaId': area, 'seats': 4, 'shape': shape, 'posX': x, 'posY': y, 'status': status, 'order': order};

Map<String, dynamic> _order(String id, int minutesAgo, String total, {String waiter = 'Ravi Kumar', int covers = 4}) => {
      'id': id,
      'orderNumber': 'A-$id',
      'covers': covers,
      'grandTotal': total,
      'openedAt': _now.subtract(Duration(minutes: minutesAgo, seconds: 30)).toIso8601String(),
      'waiterName': waiter,
    };

final _tables = [
  for (final j in [
    _table('t-r1', 'R1', 0, 0, status: 'OCCUPIED', order: _order('o1', 18, '2216.00')),
    _table('t-r2', 'R2', 2, 0),
    _table('t-r3', 'R3', 4, 0, status: 'BILL_PRINTED', order: _order('o3', 95, '5400.00', waiter: 'Meena')),
    _table('t-in1', 'T1', 0, 0, area: 'a-in', shape: 'ROUND'),
  ])
    FloorTable.fromJson(j),
];

class _FakePos extends PosRepository {
  _FakePos() : super(Dio());

  @override
  Future<OrderView> order(String id) async => OrderView.fromJson({
        'id': id,
        'orderNumber': 'A-1',
        'type': 'DINE_IN',
        'status': 'OPEN',
        'covers': 4,
        'items': [
          {
            'id': 'i1', 'productId': 'p1', 'name': 'House Whisky', 'variantName': '60 ml', 'quantity': 2,
            'status': 'SENT', 'unitPrice': '340.00', 'gross': '680.00', 'discount': '0.00', 'net': '680.00',
            'tax': '0.00', 'total': '680.00',
          },
        ],
        'totals': {'subtotal': '2110.00', 'taxTotal': '105.50', 'grandTotal': '2216.00', 'due': '2216.00', 'paid': '0.00'},
      });
}

Future<void> _pump(WidgetTester tester, Size size) async {
  useSurface(tester, size);
  await tester.pumpWidget(crmTestApp(
    repo: demoCrm(),
    overrides: [
      floorAreasProvider.overrideWith((ref) async => const [
            FloorArea(id: 'a-roof', name: 'Rooftop'),
            FloorArea(id: 'a-in', name: 'Indoor', sortOrder: 1),
          ]),
      floorTablesProvider.overrideWith((ref) async => _tables),
      posRepositoryProvider.overrideWithValue(_FakePos()),
      guestLiveProvider.overrideWith((ref) {}),
      tableGuestInfoProvider.overrideWith((ref, id) => const TableGuestInfo()),
      guestPinProvider.overrideWith((ref, id) async => null),
    ],
    child: const FloorPlanScreen(),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tablet: area counts, legend counts and tiles with guests, time, spend and server', (tester) async {
    await _pump(tester, const Size(1366, 900));

    expect(find.text('Rooftop 2/3'), findsOneWidget);
    expect(find.text('Indoor 0/1'), findsOneWidget);
    expect(find.text('Free · 1'), findsOneWidget);
    expect(find.text('Seated · 1'), findsOneWidget);
    // R3 has been open 95 min: long stay wins over "Bill printed".
    expect(find.text('Long stay · 1'), findsOneWidget);
    expect(find.text('Bill printed · 0'), findsOneWidget);

    expect(find.text('₹2,216'), findsOneWidget);
    expect(find.text('4 · 18 min'), findsOneWidget);
    expect(find.text('RK'), findsOneWidget);
    expect(find.text('Long stay'), findsOneWidget);

    // Tables sit where floor setup put them: R2 (x 2) is right of R1 (x 0).
    final r1 = tester.getCenter(find.byKey(const ValueKey('floor-table-t-r1')));
    final r2 = tester.getCenter(find.byKey(const ValueKey('floor-table-t-r2')));
    expect(r2.dx, greaterThan(r1.dx));
    expect(r2.dy, r1.dy);
    // Tablet tiles are at least 110 px.
    expect(tester.getSize(find.byKey(const ValueKey('floor-table-t-r1'))).width, greaterThanOrEqualTo(110));
  });

  testWidgets('tapping a seated table opens the side panel with items, Open bill, Move and Pay', (tester) async {
    await _pump(tester, const Size(1366, 900));
    await tester.tap(find.byKey(const ValueKey('floor-table-t-r1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('floor-panel')), findsOneWidget);
    expect(find.text('Table R1'), findsOneWidget);
    expect(find.text('2 × House Whisky · 60 ml'), findsOneWidget);
    expect(find.text('Pay ₹2,216.00'), findsOneWidget);
    expect(find.byKey(const ValueKey('floor-open-bill')), findsOneWidget);
    expect(find.byKey(const ValueKey('floor-move')), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('floor-pay'))).height, 56);
  });

  testWidgets('an empty table offers Start order and the status bar', (tester) async {
    await _pump(tester, const Size(1366, 900));
    await tester.tap(find.byKey(const ValueKey('floor-table-t-r2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('floor-start-order')), findsOneWidget);
    expect(find.byKey(const ValueKey('floor-status-bar')), findsOneWidget);
  });

  testWidgets('list view shows open checks, longest open first', (tester) async {
    await _pump(tester, const Size(1366, 900));
    await tester.tap(find.byKey(const ValueKey('floor-view-list')));
    await tester.pumpAndSettle();
    final r3 = tester.getTopLeft(find.byKey(const ValueKey('floor-check-t-r3')));
    final r1 = tester.getTopLeft(find.byKey(const ValueKey('floor-check-t-r1')));
    expect(r3.dy, lessThan(r1.dy));
    expect(find.byKey(const ValueKey('floor-check-t-r2')), findsNothing);
  });

  testWidgets('phone: compact tiles and the table opens in a bottom sheet', (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(find.text('RK'), findsNothing); // compact tiles: name, icon, time
    expect(find.text('18 min'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('floor-table-t-r1')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Pay ₹2,216.00'), findsOneWidget);
  });

  group('floor helpers', () {
    test('long stay after 90 minutes, only for seated tables', () {
      expect(isLongStay(_tables[0], _now), isFalse);
      expect(isLongStay(_tables[2], _now), isTrue);
      expect(isLongStay(_tables[1], _now), isFalse);
    });

    test('initials, minutes text and a stable server colour', () {
      expect(initialsOf('Ravi Kumar'), 'RK');
      expect(initialsOf('Meena'), 'M');
      expect(initialsOf('  '), '?');
      expect(formatMinutes(45), '45 min');
      expect(formatMinutes(120), '2 h');
      expect(formatMinutes(95), '1 h 35 min');
      expect(serverColorIndex('Ravi', 6), serverColorIndex(' ravi ', 6));
    });

    test('area counts and grid extent', () {
      expect(areaCounts(_tables, 'a-roof'), (2, 3));
      expect(gridExtent(_tables.where((t) => t.areaId == 'a-roof')), (5, 2));
    });
  });
}
