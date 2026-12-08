import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/platform/presentation/tenants/platform_tenants_screen.dart';

import 'platform_test_helpers.dart';

void main() {
  testWidgets('tenants list shows the five tenants, the count and the plan request inbox', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const PlatformTenantsScreen(), mocks: PltMocks()));
    await pltLoad(tester);

    expect(find.text('Tenants · 5'), findsOneWidget);
    for (final id in ['ten-1', 'ten-2', 'ten-3', 'ten-4', 'ten-5']) {
      expect(find.byKey(ValueKey('plt-tenant-row-$id')), findsOneWidget);
    }
    expect(find.text('Your Venue'), findsOneWidget);
    expect(find.text('Payments failing'), findsOneWidget);
    expect(find.text('Growth + 2 add-ons'), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-requests')), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-new-tenant')), findsOneWidget);
    await pltUnmount(tester);
  });

  testWidgets('search narrows the list and a row opens the detail panel', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const PlatformTenantsScreen(), mocks: PltMocks()));
    await pltLoad(tester);

    await typeKey(tester, 'plt-tenant-search', 'hop');
    await pltLoad(tester);
    expect(find.byKey(const ValueKey('plt-tenant-row-ten-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-tenant-row-ten-1')), findsNothing);

    await tapKey(tester, 'plt-tenant-row-ten-2');
    await pltLoad(tester);
    expect(find.byKey(const ValueKey('plt-detail-name')), findsOneWidget);
    expect(find.textContaining('Support access: Standard'), findsOneWidget);
    await pltUnmount(tester);
  });

  testWidgets('New tenant dialog validates before it creates, then shows the invite link', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const PlatformTenantsScreen(), mocks: mocks));
    await pltLoad(tester);

    await tapKey(tester, 'plt-new-tenant');
    expect(find.byKey(const ValueKey('plt-nt-create')), findsOneWidget);

    // Nothing filled in: required errors, no call.
    await tapKey(tester, 'plt-nt-create');
    expect(find.text('Required'), findsWidgets);
    expect(mocks.tenants.log.where((e) => e.startsWith('create')), isEmpty);

    // A bad trial length is refused too.
    await typeKey(tester, 'plt-nt-name', 'Hop House');
    await typeKey(tester, 'plt-nt-city', 'Pune');
    await typeKey(tester, 'plt-nt-admin-name', 'Hari');
    await typeKey(tester, 'plt-nt-admin-username', 'hop@demo');
    await typeKey(tester, 'plt-nt-outlet-name', 'Main outlet');
    await typeKey(tester, 'plt-nt-outlet-code', 'MAIN');
    await typeKey(tester, 'plt-nt-trial', '200');
    await tapKey(tester, 'plt-nt-create');
    expect(find.text('Enter 0 to 90 days (0 = paid now).'), findsOneWidget);
    expect(mocks.tenants.log.where((e) => e.startsWith('create')), isEmpty);

    await typeKey(tester, 'plt-nt-trial', '14');
    await tapKey(tester, 'plt-nt-create');
    expect(mocks.tenants.log.where((e) => e.startsWith('create')).length, 1);
    expect(find.byKey(const ValueKey('plt-nt-invite')), findsOneWidget);

    await tapKey(tester, 'plt-nt-done');
    await pltLoad(tester);
    expect(find.byKey(const ValueKey('plt-nt-create')), findsNothing);
    expect(find.text('Tenants · 6'), findsOneWidget);
    await waitToast(tester);
    await pltUnmount(tester);
  });

  testWidgets('Suspend needs a reason before the confirm button works', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const PlatformTenantsScreen(), mocks: mocks));
    await pltLoad(tester);

    await tapKey(tester, 'plt-tenant-row-ten-3');
    await pltLoad(tester);
    await tapKey(tester, 'plt-suspend');
    expect(pressedOf(tester, 'plt-reason-confirm'), isNull);

    await typeKey(tester, 'plt-reason', 'Unpaid for 30 days');
    expect(pressedOf(tester, 'plt-reason-confirm'), isNotNull);
    await tapKey(tester, 'plt-reason-confirm');
    await pltLoad(tester);

    expect(mocks.tenants.log, contains('suspend:ten-3:Unpaid for 30 days'));
    await waitToast(tester);
    await pltUnmount(tester);
  });

  testWidgets('a Support account cannot create tenants', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const PlatformTenantsScreen(), mocks: PltMocks(), user: pltSupportJson));
    await pltLoad(tester);

    expect(find.byKey(const ValueKey('plt-tenant-row-ten-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-new-tenant')), findsNothing);
    await pltUnmount(tester);
  });
}
