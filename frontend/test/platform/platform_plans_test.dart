import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/platform/presentation/plans/platform_plans_screen.dart';

import 'platform_test_helpers.dart';

void main() {
  testWidgets('the matrix shows the plans, features and limits', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const PlatformPlansScreen(), mocks: PltMocks()));
    await pltLoad(tester);

    expect(find.byKey(const ValueKey('plt-matrix')), findsOneWidget);
    expect(find.text('Growth v1'), findsOneWidget);
    expect(find.text('Inventory & liquor variance'), findsOneWidget);
    expect(find.text('Walk-in queue + WhatsApp'), findsOneWidget);
    // Publish stays off until something changes.
    expect(pressedOf(tester, 'plt-publish'), isNull);
    await pltUnmount(tester);
  });

  testWidgets('publish asks for confirmation, then publishes version 2', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const PlatformPlansScreen(), mocks: mocks));
    await pltLoad(tester);

    await typeKey(tester, 'plt-price-monthly-growth', '3499');
    expect(pressedOf(tester, 'plt-publish'), isNotNull);

    // Cancelling the confirm publishes nothing.
    await tapKey(tester, 'plt-publish');
    expect(find.text('Publish plan changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await pltLoad(tester);
    expect(mocks.plans.log.where((e) => e.startsWith('publish')), isEmpty);

    await tapKey(tester, 'plt-publish');
    await tester.tap(find.text('Publish'));
    await pltLoad(tester);

    expect(mocks.plans.log, containsAll(['draft:growth', 'publish:growth']));
    expect(find.text('Growth v2'), findsOneWidget);
    expect(pressedOf(tester, 'plt-publish'), isNull);
    await waitToast(tester);
    await pltUnmount(tester);
  });

  testWidgets('the kill switch needs a reason', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const PlatformPlansScreen(), mocks: mocks));
    await pltLoad(tester);

    expect(find.byKey(const ValueKey('plt-flag-stats')), findsOneWidget);
    await tapKey(tester, 'plt-kill');
    expect(pressedOf(tester, 'plt-reason-confirm'), isNull);

    await typeKey(tester, 'plt-reason', 'Crashes on Android 9');
    await tapKey(tester, 'plt-reason-confirm');
    await pltLoad(tester);

    expect(mocks.plans.log, contains('kill:qr_ordering.v2:Crashes on Android 9'));
    expect(find.byKey(const ValueKey('plt-flag-killed')), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-unkill')), findsOneWidget);
    await waitToast(tester);
    await pltUnmount(tester);
  });

  testWidgets('moving a flag to the next stage works, and Support can only read', (tester) async {
    pltSurface(tester);
    final mocks = PltMocks();
    await tester.pumpWidget(pltTestApp(child: const PlatformPlansScreen(), mocks: mocks));
    await pltLoad(tester);
    await tapKey(tester, 'plt-next-stage');
    await pltLoad(tester);
    expect(mocks.plans.log, contains('stage:qr_ordering.v2:PERCENT_25'));
    await waitToast(tester);
    await pltUnmount(tester);

    await tester.pumpWidget(pltTestApp(child: const PlatformPlansScreen(), mocks: PltMocks(canEditPlans: false), user: pltSupportJson));
    await pltLoad(tester);
    expect(find.byKey(const ValueKey('plt-plans-readonly')), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-kill')), findsNothing);
    expect(pressedOf(tester, 'plt-publish'), isNull);
    await pltUnmount(tester);
  });
}
