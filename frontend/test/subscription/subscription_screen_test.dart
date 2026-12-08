import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/entitlements/entitlements_models.dart';
import 'package:pos_billing/core/entitlements/entitlements_repository.dart';
import 'package:pos_billing/features/subscription/data/mock_subscription_repository.dart';
import 'package:pos_billing/features/subscription/data/subscription_models.dart';
import 'package:pos_billing/features/subscription/presentation/subscription_screen.dart';

import '../entitlements/saas_test_helpers.dart';

Future<MockSubscriptionRepository> _pump(
  WidgetTester tester, {
  bool admin = true,
  MockSubscriptionRepository? repo,
  SavedFiles? saved,
  MockEntitlementsRepository? entitlements,
}) async {
  saasSurface(tester);
  final r = repo ?? MockSubscriptionRepository();
  await tester.pumpWidget(saasTestApp(
    session: saasSession(admin: admin),
    subscription: r,
    saved: saved,
    entitlements: entitlements,
    child: const SubscriptionScreen(),
  ));
  await saasLoad(tester);
  return r;
}

void main() {
  testWidgets('shows the plan cards, features, usage and invoices', (tester) async {
    await _pump(tester);
    expect(find.byKey(const ValueKey('sub-plan-current-growth')), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-plan-action-pro')), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-plan-action-starter')), findsOneWidget);
    expect(find.text('Downgrade'), findsOneWidget);
    expect(find.text('Talk to sales'), findsOneWidget);
    expect(find.text('₹2,999 / month'), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-feature-inventory')), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-upgrade-accounting')), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-toggle-accounting')), findsNothing);
    expect(find.text('12 / 15'), findsOneWidget);
    expect(find.text('3,420 / 5,000'), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-limit-banner')), findsOneWidget); // screens 5 / 5
    expect(find.byKey(const ValueKey('sub-invoice-inv-1')), findsOneWidget);
  });

  testWidgets('yearly switch shows yearly prices', (tester) async {
    await _pump(tester);
    await tapKey(tester, 'sub-cycle-yearly');
    expect(find.text('₹29,990 / year'), findsOneWidget);
  });

  testWidgets('outlet switch toggles a feature and re-reads the entitlements', (tester) async {
    final ent = MockEntitlementsRepository(current: growthTrialEntitlements());
    final repo = await _pump(tester, entitlements: ent);
    await tapKey(tester, 'sub-toggle-queue');
    expect(repo.toggles, ['o:queue:false']);
    expect(tester.widget<Switch>(find.byKey(const ValueKey('sub-toggle-queue'))).value, isFalse);
  });

  testWidgets('a dependency is explained and nothing changes', (tester) async {
    final repo = await _pump(tester);
    await tapKey(tester, 'sub-toggle-inventory');
    expect(repo.toggles, isEmpty);
    expect(find.textContaining('need it'), findsOneWidget);
    await waitToast(tester);
  });

  testWidgets('upgrade to Pro sends a request with the note', (tester) async {
    final repo = await _pump(tester);
    await tapKey(tester, 'sub-plan-action-pro');
    expect(find.byKey(const ValueKey('sub-request-send')), findsOneWidget);
    await typeKey(tester, 'sub-request-note', 'We need accounting');
    await tapKey(tester, 'sub-request-send');
    expect(repo.requests, hasLength(1));
    final r = repo.requests.single;
    expect(r.kind, PlanRequestKinds.upgrade);
    expect(r.planKey, 'pro');
    expect(r.cycle, BillingCycles.monthly);
    expect(r.note, 'We need accounting');
    expect(find.text('Request sent. The platform team will review it.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-pending-banner')), findsOneWidget);
    await waitToast(tester);
  });

  testWidgets('a locked feature offers Upgrade to the plan that includes it', (tester) async {
    final repo = await _pump(tester, entitlements: MockEntitlementsRepository(current: growthTrialEntitlements()));
    await tapKey(tester, 'sub-upgrade-accounting');
    await tapKey(tester, 'sub-request-send');
    expect(repo.requests.single.planKey, 'pro');
    await waitToast(tester);
  });

  testWidgets('limit banner: Buy add-on sends an add-on request', (tester) async {
    final repo = await _pump(tester);
    await tapKey(tester, 'sub-buy-addon');
    expect(find.byKey(const ValueKey('sub-request-addon')), findsOneWidget);
    await tapKey(tester, 'sub-request-send');
    expect(repo.requests.single.kind, PlanRequestKinds.addAddon);
    expect(repo.requests.single.addonKey, 'ai_assistant'); // first add-on that is not active
    await waitToast(tester);
  });

  testWidgets('a downgrade is a request too', (tester) async {
    final repo = await _pump(tester);
    await tapKey(tester, 'sub-plan-action-starter');
    expect(find.textContaining('next renewal'), findsOneWidget);
    await tapKey(tester, 'sub-request-send');
    expect(repo.requests.single.kind, PlanRequestKinds.downgrade);
    await waitToast(tester);
  });

  testWidgets('PDF and export go through the saver and the repository', (tester) async {
    final saved = SavedFiles();
    final repo = await _pump(tester, saved: saved);
    await tapKey(tester, 'sub-pdf-inv-1');
    expect(saved.names, ['SAAS-2026-27-0001.pdf']);
    expect(repo.pdfs, 1);
    await waitToast(tester);
    await tapKey(tester, 'sub-export');
    expect(repo.exports, 1);
    await waitToast(tester);
  });

  testWidgets('staff without subscription.view see no data', (tester) async {
    await _pump(tester, admin: false);
    expect(find.text('You don’t have access to this page.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-plan-section')), findsNothing);
  });
}
