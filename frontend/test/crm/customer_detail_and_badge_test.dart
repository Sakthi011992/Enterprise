import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/crm/data/crm_models.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/crm/presentation/crm_nav_badge.dart';
import 'package:pos_billing/features/crm/presentation/customer_detail_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'crm_test_helpers.dart';

Future<void> pumpDetail(WidgetTester tester, MockCrmRepository repo, String id, {Session? session}) async {
  useSurface(tester, const Size(1000, 1800));
  await tester.pumpWidget(crmTestApp(
    repo: repo,
    session: session,
    child: CustomerDetailScreen(customerId: id),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('customer page', () {
    testWidgets('shows the profile numbers, visits, bookings and ledger', (tester) async {
      await pumpDetail(tester, demoCrm(), 'c-vikram');
      expect(tester.widget<Text>(find.byKey(const ValueKey('crm-detail-name'))).data, 'Vikram S');
      expect(tester.widget<Text>(find.byKey(const ValueKey('crm-stat-points'))).data, '4,820');
      expect(tester.widget<Text>(find.byKey(const ValueKey('crm-stat-visits'))).data, '38');
      expect(tester.widget<Text>(find.byKey(const ValueKey('crm-stat-spend'))).data, '₹2,14,600');
      expect(tester.widget<Text>(find.byKey(const ValueKey('crm-stat-last'))).data, 'Today');
      expect(find.text('14 Dec'), findsOneWidget);
      expect(find.byKey(const ValueKey('crm-visit-o-1')), findsOneWidget);
      expect(find.textContaining('INV-2041'), findsOneWidget);
      expect(find.textContaining('R9'), findsOneWidget);
      expect(find.byKey(const ValueKey('crm-ledger-l-3')), findsOneWidget);
      expect(find.text('Complaint goodwill · ${_today()}'), findsOneWidget);
      expect(find.text('+100'), findsOneWidget);
      expect(find.text('-40'), findsOneWidget);
    });

    testWidgets('Adjust points on the page updates the balance', (tester) async {
      final repo = demoCrm();
      await pumpDetail(tester, repo, 'c-vikram');
      await tester.tap(find.byKey(const ValueKey('crm-detail-adjust')));
      await tester.pumpAndSettle();
      await tester.enterText(fieldIn('crm-adjust-points-field'), '-20');
      await tester.enterText(fieldIn('crm-adjust-reason-field'), 'Wrong tier points');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('crm-adjust-save')));
      await tester.pumpAndSettle();
      expect(repo.lastAdjust?.points, -20);
      expect(tester.widget<Text>(find.byKey(const ValueKey('crm-stat-points'))).data, '4,800');
    });

    testWidgets('an erased customer has no edit, adjust or erase buttons', (tester) async {
      await pumpDetail(tester, demoCrm(), 'c-erased');
      expect(find.text('Erased'), findsOneWidget);
      expect(find.byKey(const ValueKey('crm-detail-edit')), findsNothing);
      expect(find.byKey(const ValueKey('crm-detail-adjust')), findsNothing);
      expect(find.byKey(const ValueKey('crm-detail-erase')), findsNothing);
    });

    testWidgets('a customer with no visits says so', (tester) async {
      final repo = MockCrmRepository(customers: const [
        CrmCustomer(id: 'c-new', name: 'New guest', tier: CrmTierRef(key: 'MEMBER', name: 'Member')),
      ]);
      await pumpDetail(tester, repo, 'c-new');
      expect(find.byKey(const ValueKey('crm-visits-empty')), findsOneWidget);
      expect(find.text('No upcoming bookings.'), findsOneWidget);
    });

    testWidgets('a missing customer shows the error state', (tester) async {
      await pumpDetail(tester, demoCrm(), 'nope');
      expect(find.text('Customer not found.'), findsOneWidget);
    });

    testWidgets('without crm.customers the page is closed', (tester) async {
      await pumpDetail(
        tester,
        demoCrm(),
        'c-vikram',
        session: crmSession(permissions: {Perm.salesOrdersTake: grant(AccessLevel.edit)}),
      );
      expect(find.text('You can’t see customers on this device.'), findsOneWidget);
    });
  });

  group('nav badge', () {
    Future<void> pumpBadge(WidgetTester tester, MockCrmRepository repo) async {
      await tester.pumpWidget(crmTestApp(repo: repo, child: const Scaffold(body: CrmNavBadge())));
      await tester.pumpAndSettle();
    }

    testWidgets('shows today’s unconfirmed bookings', (tester) async {
      await pumpBadge(tester, MockCrmRepository(unconfirmed: 3));
      expect(find.byKey(const ValueKey('crm-nav-badge')), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('is hidden at zero', (tester) async {
      await pumpBadge(tester, MockCrmRepository(unconfirmed: 0));
      expect(find.byKey(const ValueKey('crm-nav-badge')), findsNothing);
    });

    testWidgets('is hidden when the count cannot be loaded', (tester) async {
      final repo = MockCrmRepository(unconfirmed: 5)..failNext = Exception('403');
      await pumpBadge(tester, repo);
      expect(find.byKey(const ValueKey('crm-nav-badge')), findsNothing);
    });
  });
}

String _today() {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final d = DateTime.now();
  return '${d.day} ${months[d.month - 1]}';
}
