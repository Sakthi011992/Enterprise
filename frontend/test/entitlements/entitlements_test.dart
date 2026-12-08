import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/entitlements/entitlements_models.dart';
import 'package:pos_billing/core/entitlements/entitlements_provider.dart';
import 'package:pos_billing/core/entitlements/entitlements_repository.dart';
import 'package:pos_billing/core/entitlements/feature_nav.dart';
import 'package:pos_billing/core/entitlements/locked_feature_screen.dart';
import 'package:pos_billing/core/entitlements/subscription_banner.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/shell/nav_registry.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'saas_test_helpers.dart';

Session _session({required bool admin}) => testSession(
      persona: admin ? 'admin' : 'waiter',
      permissions: {
        Perm.salesOrdersTake: grant(AccessLevel.edit),
        Perm.accountingView: grant(AccessLevel.view),
        Perm.hrRoster: grant(AccessLevel.view),
        Perm.crmCustomers: grant(AccessLevel.view),
        Perm.stockCount: grant(AccessLevel.edit),
        Perm.adminSettings: grant(AccessLevel.edit),
        if (admin) Perm.subscriptionView: grant(AccessLevel.edit),
      },
    );

ProviderContainer _container(Session? s, MockEntitlementsRepository repo) {
  final c = ProviderContainer(overrides: [
    sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
    entitlementsRepositoryProvider.overrideWithValue(repo),
    entitlementsRefreshIntervalProvider.overrideWithValue(null),
  ]);
  addTearDown(c.dispose);
  return c;
}

ErrorInterceptorHandler _handler() {
  final h = ErrorInterceptorHandler();
  h.future.ignore();
  return h;
}

void main() {
  group('model', () {
    test('parses the entitlement map', () {
      final e = Entitlements.fromJson({
        'status': 'GRACE',
        'mode': 'BANNER',
        'banner': {'kind': 'grace', 'text': 'Pay soon', 'dueAt': '2026-12-20T00:00:00Z'},
        'features': {
          'accounting': {'allowed': false, 'reason': 'NOT_IN_PLAN', 'inPlan': 'NONE', 'upgradeTo': 'pro'},
          'queue': {'allowed': false, 'reason': 'OFF_AT_OUTLET', 'inPlan': 'INCLUDED'},
          'pos': {'allowed': true},
        },
        'limits': {
          'users': {'limit': 15, 'used': 12},
          'ai_credits': {'limit': null, 'used': 0},
        },
        'flags': {'printing.retry_v2': true},
      });
      expect(e.mode, AppMode.banner);
      expect(e.banner!.kind, 'GRACE');
      expect(e.allows('accounting'), isFalse);
      expect(e.reasonFor('accounting'), FeatureReasons.notInPlan);
      expect(e.reasonFor('queue'), FeatureReasons.offAtOutlet);
      expect(e.allows('pos'), isTrue);
      expect(e.allows('something_new'), isTrue);
      expect(e.limits['users']!.limit, 15);
      expect(e.limits['ai_credits']!.limit, isNull);
      expect(e.flags['printing.retry_v2'], isTrue);
      expect(e.canWrite, isTrue);
    });

    test('read-only and suspended cannot write', () {
      expect(const Entitlements(mode: AppMode.readOnly).canWrite, isFalse);
      expect(const Entitlements(mode: AppMode.suspended).canWrite, isFalse);
      expect(Entitlements.allowAll.canWrite, isTrue);
    });

    test('routingKey ignores usage numbers', () {
      final a = Entitlements.fromJson({
        'limits': {'users': {'limit': 5, 'used': 1}},
      });
      final b = Entitlements.fromJson({
        'limits': {'users': {'limit': 5, 'used': 4}},
      });
      expect(a.routingKey, b.routingKey);
    });
  });

  group('nav', () {
    final growth = growthTrialEntitlements();

    List<String> ids(NavEntitlementView v) => [for (final i in v.items) i.id];

    NavEntitlementView view(Session s) => applyNavEntitlements(
          items: visibleNavItems(s),
          session: s,
          entitlements: growth,
        );

    test('admin sees locked entries with Upgrade, staff do not see them', () {
      final admin = view(_session(admin: true));
      expect(ids(admin), containsAll(['accounting', 'staff', 'customers', 'inventory']));
      expect(admin.lockedIds, containsAll(['accounting', 'staff', 'customers']));
      expect(admin.lockedIds.contains('inventory'), isFalse);

      final staff = view(_session(admin: false));
      expect(ids(staff).contains('accounting'), isFalse);
      expect(ids(staff).contains('staff'), isFalse);
      expect(ids(staff).contains('customers'), isFalse);
      expect(ids(staff), contains('inventory'));
      expect(staff.lockedIds, isEmpty);
    });

    test('a feature off at the outlet disappears for admins too', () {
      final s = _session(admin: true);
      final off = Entitlements(features: {
        'inventory': const FeatureEntitlement(allowed: false, reason: FeatureReasons.offAtOutlet),
      });
      final v = applyNavEntitlements(items: visibleNavItems(s), session: s, entitlements: off);
      expect(ids(v).contains('inventory'), isFalse);
      expect(v.lockedIds.contains('inventory'), isFalse);
    });

    test('feature keys of routes', () {
      expect(featureForRoute('/accounting'), 'accounting');
      expect(featureForRoute('/accounting/anything'), 'accounting');
      expect(featureForRoute('/settings/accounting'), 'accounting');
      expect(featureForRoute('/queue'), 'queue');
      expect(featureForRoute('/menu/outlet-prices'), 'multi_outlet');
      expect(featureForRoute('/menu'), isNull);
      expect(featureForRoute('/ai'), 'ai_assistant');
      expect(featureForRoute('/pos/123/pay'), isNull);
      expect(featureForNavId('ai'), 'ai_assistant');
    });

    test('redirects: locked feature, suspended, locked page itself', () {
      expect(entitlementRedirect('/accounting', growth, admin: true), '/locked?feature=accounting&reason=NOT_IN_PLAN');
      expect(entitlementRedirect('/inventory', growth, admin: true), isNull);
      expect(entitlementRedirect('/locked', growth, admin: false), isNull);
      const suspended = Entitlements(mode: AppMode.suspended);
      expect(entitlementRedirect('/pos', suspended, admin: true), '/settings/subscription');
      expect(entitlementRedirect('/pos', suspended, admin: false), '/locked?reason=SUSPENDED');
      expect(entitlementRedirect('/settings/subscription', suspended, admin: false), isNull);
    });
  });

  group('provider', () {
    test('loads at sign-in and keeps the last map when a refresh fails', () async {
      final repo = MockEntitlementsRepository(current: growthTrialEntitlements());
      final c = _container(_session(admin: true), repo);
      expect(c.read(entitlementsProvider).allows('accounting'), isTrue); // allow-all until loaded
      await c.read(entitlementsProvider.notifier).refresh();
      expect(c.read(entitlementsProvider).allows('accounting'), isFalse);
      expect(c.read(entitlementsProvider).status, 'TRIAL');
      repo.failing = true;
      await c.read(entitlementsProvider.notifier).refresh();
      expect(c.read(entitlementsProvider).allows('accounting'), isFalse);
      repo.failing = false;
      repo.current = const Entitlements(status: 'ACTIVE');
      await c.read(entitlementsProvider.notifier).refresh();
      expect(c.read(entitlementsProvider).allows('accounting'), isTrue);
      expect(c.read(canWriteProvider), isTrue);
    });

    test('an unreachable API on the first read allows everything', () async {
      final repo = MockEntitlementsRepository(failing: true);
      final c = _container(_session(admin: true), repo);
      await c.read(entitlementsProvider.notifier).refresh();
      expect(c.read(entitlementsProvider).allows('accounting'), isTrue);
    });

    test('read-only turns canWrite off', () async {
      final repo = MockEntitlementsRepository(current: const Entitlements(mode: AppMode.readOnly));
      final c = _container(_session(admin: true), repo);
      await c.read(entitlementsProvider.notifier).refresh();
      expect(c.read(canWriteProvider), isFalse);
    });

    test('no read while signed out', () async {
      final repo = MockEntitlementsRepository();
      final c = _container(null, repo);
      await c.read(entitlementsProvider.notifier).refresh();
      expect(repo.fetchCount, 0);
    });
  });

  group('interceptor', () {
    DioException err(int status, Object? data, {String path = '/accounting/accounts'}) {
      final req = RequestOptions(path: path);
      return DioException(requestOptions: req, response: Response(requestOptions: req, statusCode: status, data: data));
    }

    test('feature errors are recognised', () {
      expect(EntitlementsInterceptor.isFeatureError(err(403, {'code': 'FEATURE_NOT_IN_PLAN'})), isTrue);
      expect(EntitlementsInterceptor.isFeatureError(err(402, {'code': 'SUBSCRIPTION_READ_ONLY'})), isTrue);
      expect(EntitlementsInterceptor.isFeatureError(err(403, {'code': 'FORBIDDEN'})), isFalse);
      expect(EntitlementsInterceptor.isFeatureError(err(500, {'code': 'FEATURE_NOT_IN_PLAN'})), isFalse);
      expect(EntitlementsInterceptor.isFeatureError(err(403, {'code': 'FEATURE_NOT_IN_PLAN'}, path: '/entitlements')), isFalse);
    });

    test('a feature error triggers a refresh once per error', () {
      var calls = 0;
      final i = EntitlementsInterceptor(() => calls++);
      i.onError(err(403, {'code': 'FEATURE_OFF_AT_OUTLET'}), _handler());
      i.onError(err(404, {'code': 'NOT_FOUND'}), _handler());
      expect(calls, 1);
    });
  });

  group('widgets', () {
    Future<void> pumpBanner(WidgetTester tester, Entitlements e, {Session? session}) async {
      await tester.pumpWidget(saasTestApp(
        session: session,
        entitlements: MockEntitlementsRepository(current: e),
        child: const Column(children: [SubscriptionBanner()]),
      ));
      await saasLoad(tester);
    }

    testWidgets('no banner in good standing', (tester) async {
      await pumpBanner(tester, const Entitlements());
      expect(find.byKey(const ValueKey('sub-banner-past_due')), findsNothing);
      expect(find.textContaining('subscription'), findsNothing);
    });

    for (final c in [
      ('PAST_DUE', 'past due', const Entitlements(mode: AppMode.banner, banner: EntitlementBanner(kind: 'PAST_DUE', text: ''))),
      ('GRACE', 'grace period', const Entitlements(mode: AppMode.banner, banner: EntitlementBanner(kind: 'GRACE', text: ''))),
      ('READ_ONLY', 'read-only', const Entitlements(mode: AppMode.readOnly)),
      ('SUSPENDED', 'suspended', const Entitlements(mode: AppMode.suspended)),
    ]) {
      testWidgets('banner for ${c.$1}', (tester) async {
        await pumpBanner(tester, c.$3);
        expect(find.byKey(ValueKey('sub-banner-${c.$1.toLowerCase()}')), findsOneWidget);
        expect(find.textContaining(c.$2), findsOneWidget);
        expect(find.text('Open Subscription'), findsOneWidget); // admin
      });
    }

    testWidgets('server text wins and staff get no action', (tester) async {
      await pumpBanner(
        tester,
        const Entitlements(mode: AppMode.banner, banner: EntitlementBanner(kind: 'PAST_DUE', text: 'Invoice SAAS/2026-27/0007 is due')),
        session: saasSession(admin: false),
      );
      expect(find.text('Invoice SAAS/2026-27/0007 is due'), findsOneWidget);
      expect(find.text('Open Subscription'), findsNothing);
    });

    testWidgets('locked feature screen: admin gets Upgrade, staff are told to ask', (tester) async {
      await tester.pumpWidget(saasTestApp(child: const LockedFeatureScreen(feature: 'accounting', reason: 'NOT_IN_PLAN')));
      await saasLoad(tester);
      expect(find.text('This feature is not in your plan'), findsOneWidget);
      expect(find.text('Upgrade'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(saasTestApp(
        session: saasSession(admin: false),
        child: const LockedFeatureScreen(feature: 'accounting', reason: 'NOT_IN_PLAN'),
      ));
      await saasLoad(tester);
      expect(find.text('Upgrade'), findsNothing);
      expect(find.textContaining('Ask an admin'), findsOneWidget);
    });

    testWidgets('nav upgrade chip shows its item id key', (tester) async {
      await tester.pumpWidget(saasTestApp(child: const NavUpgradeChip(itemId: 'accounting')));
      await saasLoad(tester);
      expect(find.byKey(const ValueKey('nav-upgrade-accounting')), findsOneWidget);
      expect(find.text('Upgrade'), findsOneWidget);
    });
  });
}
