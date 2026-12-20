import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/pos/presentation/pos_order_controller.dart';
import 'package:pos_billing/features/tabs/data/tabs_models.dart';
import 'package:pos_billing/features/tabs/presentation/bar_tabs_screen.dart';
import 'package:pos_billing/features/tabs/presentation/tabs_providers.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../mo/mo_test_helpers.dart';

TabView _tab(String id, String spent, String limit, {bool near = false, String status = TabStatuses.open}) => TabView(
      id: id,
      number: 'Tab #$id',
      guestName: 'Guest $id',
      security: TabSecurities.none,
      tabLimit: limit,
      spent: spent,
      remaining: '0.00',
      nearLimit: near,
      status: status,
      orderId: 'o$id',
    );

Future<void> _open(WidgetTester tester, Size size) async {
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(
    child: const BarTabsScreen(),
    session: moSession(permissions: {Perm.salesTabOpen: grant(AccessLevel.edit)}),
    overrides: [
      managerStaffProvider.overrideWith((ref) async => const []),
      tabsPageProvider(null).overrideWith((ref) async => TabsPage(items: [
            _tab('12', '1940.00', '3000.00'),
            _tab('14', '4320.00', '5000.00', near: true),
            _tab('9', '6180.00', '6000.00', near: true),
            _tab('3', '800.00', '2000.00', status: TabStatuses.closed),
          ])),
    ],
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('summary, filter counts and over-limit wording on a tablet', (tester) async {
    await _open(tester, const Size(1180, 820));
    expect(find.text('3 open · ₹12,440 running'), findsOneWidget);
    expect(find.text('Open 3'), findsOneWidget);
    expect(find.text('Near limit 1'), findsOneWidget);
    expect(find.text('Over limit 1'), findsOneWidget);
    expect(find.text('Closed today 1'), findsOneWidget);
    expect(find.text('Over limit by ₹180'), findsOneWidget);
    expect(find.text('86% of limit'), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-add-12')), findsOneWidget);
  });

  testWidgets('Over limit filter shows only that tab; phone uses compact rows', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('tab-add-12')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('tabs-filter-overLimit')));
    await tester.tap(find.byKey(const ValueKey('tabs-filter-overLimit')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('tab-card-9')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-card-12')), findsNothing);
  });
}
