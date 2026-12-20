import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/devices/data/devices_repository.dart';
import 'package:pos_billing/features/devices/presentation/devices_screen.dart';

import '../mo/mo_test_helpers.dart';

List<Device> _devices() {
  final now = DateTime.now();
  return [
    Device(id: 'a', outletId: 'o', name: 'Front till', type: 'POS_TABLET', lastSeenAt: now, isActive: true),
    Device(
      id: 'b',
      outletId: 'o',
      name: 'Bar printer',
      type: 'PRINTER',
      lastSeenAt: now.subtract(const Duration(hours: 3)),
      isActive: true,
    ),
    const Device(id: 'c', outletId: 'o', name: 'Waiting area TV', type: 'TV', isActive: true),
  ];
}

Future<void> _open(WidgetTester tester, Size size) async {
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(
    child: const DevicesScreen(),
    overrides: [devicesListProvider.overrideWith((ref, id) async => _devices())],
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('tablet', const Size(1180, 820))]) {
    testWidgets('lists every device with its status on $name', (tester) async {
      await _open(tester, size);
      expect(find.byKey(const ValueKey('devices-summary')), findsOneWidget);
      expect(find.text('3 devices · 1 offline'), findsOneWidget);
      for (final id in ['a', 'b', 'c']) {
        expect(find.byKey(ValueKey('device-$id')), findsOneWidget);
      }
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Not connected yet'), findsOneWidget);
    });
  }

  testWidgets('Offline filter shows only offline devices', (tester) async {
    await _open(tester, const Size(1180, 820));
    await tester.tap(find.byKey(const ValueKey('devices-filter-attention')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('device-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('device-a')), findsNothing);
  });
}
