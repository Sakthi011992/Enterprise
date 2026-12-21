// Floor setup layout: areas above the table grid on a phone, beside it on a
// wide screen, and press-and-hold to move a table.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/floor/data/floor_repository.dart';
import 'package:pos_billing/features/floor/presentation/floor_setup_screen.dart';

import '../crm/crm_test_helpers.dart';

class _FakeFloor extends FloorRepository {
  _FakeFloor() : super(Dio());

  final updates = <String, Map<String, dynamic>>{};

  @override
  Future<void> updateTable(String id, Map<String, dynamic> body) async => updates[id] = body;
}

const _table = FloorTable(
  id: 't-1',
  name: 'T1',
  areaId: 'a-1',
  seats: 4,
  shape: 'SQUARE',
  posX: 0,
  posY: 0,
  status: TableStatus.free,
);

Future<_FakeFloor> _pump(WidgetTester tester, Size size) async {
  useSurface(tester, size);
  final repo = _FakeFloor();
  await tester.pumpWidget(crmTestApp(
    repo: demoCrm(),
    overrides: [
      floorRepositoryProvider.overrideWithValue(repo),
      floorAreasProvider.overrideWith((ref) async => const [FloorArea(id: 'a-1', name: 'table1')]),
      floorTablesProvider.overrideWith((ref) async => const [_table]),
    ],
    child: const FloorSetupScreen(),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  final areas = find.byKey(const ValueKey('floor-setup-areas'));
  final layout = find.byKey(const ValueKey('floor-setup-layout'));

  testWidgets('phone: the layout card sits under the areas at full width', (tester) async {
    await _pump(tester, const Size(360, 800));

    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(layout).dy, greaterThan(tester.getBottomLeft(areas).dy));
    expect(tester.getSize(layout).width, tester.getSize(areas).width);
    expect(tester.getSize(layout).width, greaterThan(300));
    expect(tester.getRect(find.text('Add table')).right, lessThan(360));
  });

  testWidgets('wide: the areas stay beside the layout', (tester) async {
    await _pump(tester, const Size(1366, 900));

    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(layout).dy, tester.getTopLeft(areas).dy);
    expect(tester.getTopLeft(layout).dx, greaterThan(tester.getTopRight(areas).dx));
  });

  testWidgets('phone: a table held and dragged is saved in its new cell', (tester) async {
    final repo = await _pump(tester, const Size(360, 1200));

    final gesture = await tester.startGesture(tester.getCenter(find.text('T1')));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(96, 48));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(repo.updates['t-1'], {'posX': 2, 'posY': 1});
  });
}
