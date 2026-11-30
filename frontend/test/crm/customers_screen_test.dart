import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/crm/presentation/customers_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'crm_test_helpers.dart';

Future<void> pumpScreen(
  WidgetTester tester,
  MockCrmRepository repo, {
  Map<String, PermissionGrant>? permissions,
  CrmTab? initialTab,
}) async {
  useSurface(tester, const Size(1500, 1000));
  await tester.pumpWidget(crmTestApp(
    repo: repo,
    session: permissions == null ? null : crmSession(permissions: permissions),
    child: CustomersScreen(initialTab: initialTab),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the three tabs and hides the board tabs that are out of scope', (tester) async {
    await pumpScreen(tester, demoCrm());
    expect(find.text('Customers & bookings'), findsOneWidget);
    expect(find.byKey(const ValueKey('crm-tab-customers')), findsOneWidget);
    expect(find.byKey(const ValueKey('crm-tab-reservations')), findsOneWidget);
    expect(find.byKey(const ValueKey('crm-tab-tiers')), findsOneWidget);
    for (final hidden in ['Events & tickets', 'Marketing campaigns', 'Feedback', 'House accounts']) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    expect(find.text('Vikram S'), findsOneWidget);
  });

  testWidgets('the Reservations tab shows the placeholder until R-E is merged', (tester) async {
    await pumpScreen(tester, demoCrm());
    await tester.tap(find.byKey(const ValueKey('crm-tab-reservations')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('crm-reservations-placeholder')), findsOneWidget);
    expect(find.text('Vikram S'), findsNothing);
  });

  testWidgets('the initial tab can be chosen', (tester) async {
    await pumpScreen(tester, demoCrm(), initialTab: CrmTab.tiers);
    expect(find.text('Earn and redeem rules'), findsOneWidget);
  });

  testWidgets('a user with only reservations sees just that tab', (tester) async {
    await pumpScreen(tester, demoCrm(), permissions: {Perm.reservations: grant(AccessLevel.view)});
    expect(find.byKey(const ValueKey('crm-tab-customers')), findsNothing);
    expect(find.byKey(const ValueKey('crm-tab-tiers')), findsNothing);
    expect(find.byKey(const ValueKey('crm-reservations-placeholder')), findsOneWidget);
  });

  testWidgets('a user with neither permission sees the no-access message', (tester) async {
    await pumpScreen(tester, demoCrm(), permissions: {Perm.salesOrdersTake: grant(AccessLevel.edit)});
    expect(find.text('You can’t see customers on this device.'), findsOneWidget);
  });

  testWidgets('tab query values map to tabs', (tester) async {
    expect(CustomersScreen.tabFromQuery('reservations'), CrmTab.reservations);
    expect(CustomersScreen.tabFromQuery('tiers'), CrmTab.tiers);
    expect(CustomersScreen.tabFromQuery('customers'), CrmTab.customers);
    expect(CustomersScreen.tabFromQuery('nope'), isNull);
    expect(CustomersScreen.tabFromQuery(null), isNull);
  });

  group('Loyalty tiers tab', () {
    testWidgets('shows the default rules and tiers', (tester) async {
      await pumpScreen(tester, demoCrm(), initialTab: CrmTab.tiers);
      expect(fieldIn('crm-rule-earn'), findsOneWidget);
      expect(tester.widget<TextField>(fieldIn('crm-rule-earn')).controller!.text, '2');
      expect(tester.widget<TextField>(fieldIn('crm-rule-point-value')).controller!.text, '0.25');
      expect(tester.widget<TextField>(fieldIn('crm-rule-min-redeem')).controller!.text, '20');
      expect(tester.widget<TextField>(fieldIn('crm-rule-max-percent')).controller!.text, '50');
      expect(tester.widget<TextField>(fieldIn('crm-tier-name-1')).controller!.text, 'Silver');
      expect(tester.widget<TextField>(fieldIn('crm-tier-spend-2')).controller!.text, '150000');
      expect(tester.widget<TextField>(fieldIn('crm-tier-mult-1')).controller!.text, '1.25');
    });

    testWidgets('saves the edited rules as the full config', (tester) async {
      final repo = demoCrm();
      await pumpScreen(tester, repo, initialTab: CrmTab.tiers);
      await tester.enterText(fieldIn('crm-rule-earn'), '3');
      await tester.enterText(fieldIn('crm-tier-spend-1'), '60000');
      await tester.pump();
      final save = find.byKey(const ValueKey('crm-tiers-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(repo.log, contains('saveConfig'));
      final saved = await repo.config();
      expect(saved.earnPointsPer100, 3);
      expect(saved.tiers[1].minLifetimeSpend, 60000);
      expect(saved.tiers[2].key, 'GOLD');
      expect(find.text('Loyalty rules saved.'), findsOneWidget);
    });

    testWidgets('an out-of-order tier is refused and not sent', (tester) async {
      final repo = demoCrm();
      await pumpScreen(tester, repo, initialTab: CrmTab.tiers);
      await tester.enterText(fieldIn('crm-tier-spend-1'), '200000');
      await tester.pump();
      final save = find.byKey(const ValueKey('crm-tiers-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Each tier must start above the one before it.'), findsOneWidget);
      expect(repo.log, isNot(contains('saveConfig')));
    });

    testWidgets('a tier can be added and removed', (tester) async {
      await pumpScreen(tester, demoCrm(), initialTab: CrmTab.tiers);
      final add = find.byKey(const ValueKey('crm-tier-add'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('crm-tier-name-3')), findsOneWidget);
      expect(tester.widget<TextField>(fieldIn('crm-tier-spend-3')).controller!.text, '200000');
      final remove = find.byKey(const ValueKey('crm-tier-remove-3'));
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('crm-tier-name-3')), findsNothing);
    });

    testWidgets('without crm.loyalty EDIT the rules are read-only', (tester) async {
      await pumpScreen(tester, demoCrm(),
          permissions: {Perm.crmCustomers: grant(AccessLevel.view)}, initialTab: CrmTab.tiers);
      expect(find.text('You can see the loyalty rules but not change them.'), findsOneWidget);
      expect(find.byKey(const ValueKey('crm-tiers-save')), findsNothing);
    });
  });
}
