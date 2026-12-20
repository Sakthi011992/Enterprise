import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/kds/data/kds_models.dart';
import 'package:pos_billing/features/kds/presentation/kds_providers.dart';
import 'package:pos_billing/features/kds/presentation/ready_to_serve_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../mo/mo_test_helpers.dart';

ReadyItem _item(String id, String table, {int minutes = 2, bool overdue = false}) => ReadyItem(
      ticketId: id,
      label: 'KOT $id',
      station: 'KITCHEN',
      tableName: table,
      items: const [ReadyLine(name: 'Chicken 65', quantity: 2)],
      readyAt: DateTime.now().subtract(Duration(minutes: minutes)),
      waitingSeconds: minutes * 60,
      overdue: overdue,
    );

Future<void> _open(WidgetTester tester, Size size) async {
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(
    child: const ReadyToServeScreen(),
    session: moSession(permissions: {
      Perm.salesOrdersTake: grant(AccessLevel.edit),
      Perm.kdsBump: grant(AccessLevel.edit),
    }),
    overrides: [
      readyItemsProvider(true).overrideWith((ref) async => [_item('a', 'T4', minutes: 7, overdue: true), _item('b', 'T2')]),
      readyItemsProvider(false)
          .overrideWith((ref) async => [_item('a', 'T4', minutes: 7, overdue: true), _item('b', 'T2'), _item('c', 'B1')]),
    ],
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('Mine and All carry counts; overdue card says how long it waited', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.text('Mine 2'), findsOneWidget);
    expect(find.text('All 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('ready-overdue-a')), findsOneWidget);
    expect(find.text('Waiting 7 min'), findsOneWidget);
    expect(find.text('ready 2 min'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('ready-served-b'))).height, 56);
  });

  testWidgets('All shows every ready ticket, two to a row on a tablet', (tester) async {
    await _open(tester, const Size(1180, 820));
    await tester.tap(find.byKey(const ValueKey('ready-all')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('ready-card-c')), findsOneWidget);
    final a = tester.getTopLeft(find.byKey(const ValueKey('ready-card-a')));
    final b = tester.getTopLeft(find.byKey(const ValueKey('ready-card-b')));
    expect(a.dy, b.dy);
  });
}
