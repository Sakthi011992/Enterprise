import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/platform/data/mock_platform_auth_repository.dart';
import 'package:pos_billing/features/platform/data/mock_platform_plans_repository.dart';
import 'package:pos_billing/features/platform/data/mock_platform_revenue_repository.dart';
import 'package:pos_billing/features/platform/data/mock_platform_support_repository.dart';
import 'package:pos_billing/features/platform/data/mock_platform_tenants_repository.dart';
import 'package:pos_billing/features/platform/data/platform_models.dart';
import 'package:pos_billing/features/platform/data/platform_providers.dart';
import 'package:pos_billing/features/platform/data/platform_session_controller.dart';
import 'package:pos_billing/features/platform/data/platform_session_store.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../ui/test_harness.dart';

/// "Now" of the platform tests (Tuesday 8 Dec 2026, 21:40).
final pltNow = DateTime(2026, 12, 8, 21, 40);

const pltSuperAdminJson = {'id': 'pu-1', 'email': 'superadmin@platform.local', 'role': 'SUPER_ADMIN', 'name': 'Ravi'};
const pltSupportJson = {'id': 'pu-2', 'email': 'support@platform.local', 'role': 'SUPPORT', 'name': 'Meera'};

/// The mocks a test works with, so it can read their `log` afterwards.
class PltMocks {
  PltMocks({DateTime Function()? clock, bool canEditPlans = true})
      : tenants = MockPlatformTenantsRepository(clock: clock ?? () => pltNow),
        plans = MockPlatformPlansRepository(canEdit: canEditPlans),
        revenue = MockPlatformRevenueRepository(clock: clock ?? () => pltNow),
        support = MockPlatformSupportRepository(clock: clock ?? () => pltNow),
        auth = MockPlatformAuthRepository();

  final MockPlatformTenantsRepository tenants;
  final MockPlatformPlansRepository plans;
  final MockPlatformRevenueRepository revenue;
  final MockPlatformSupportRepository support;
  final MockPlatformAuthRepository auth;
}

/// Theme, localizations and provider overrides for the console screens. Signed in as [user] unless it is null
/// (the sign-in tests). Returns the store through [store] when given.
Widget pltTestApp({
  required Widget child,
  required PltMocks mocks,
  Map<String, dynamic>? user = pltSuperAdminJson,
  MemoryPlatformSessionStore? store,
  DateTime Function()? clock,
  List<Override> overrides = const [],
}) {
  final s = store ??
      MemoryPlatformSessionStore(
        accessToken: user == null ? null : 'access',
        refreshToken: user == null ? null : 'refresh',
        user: user == null ? null : Map<String, dynamic>.from(user),
      );
  return ProviderScope(
    overrides: [
      platformSessionStoreProvider.overrideWithValue(s),
      platformAuthRepositoryProvider.overrideWithValue(mocks.auth),
      platformTenantsRepositoryProvider.overrideWithValue(mocks.tenants),
      platformPlansRepositoryProvider.overrideWithValue(mocks.plans),
      platformRevenueRepositoryProvider.overrideWithValue(mocks.revenue),
      platformSupportRepositoryProvider.overrideWithValue(mocks.support),
      platformClockProvider.overrideWithValue(clock ?? () => pltNow),
      platformSessionProvider.overrideWith((ref) {
        final c = PlatformSessionController(ref.watch(platformSessionStoreProvider), ref.watch(platformAuthRepositoryProvider));
        c.ensureRestored();
        return c;
      }),
      ...overrides,
    ],
    child: TokenTheme(
      tokens: testTokens.forBrightness(Brightness.light),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.from(testTokens.light, Brightness.light),
        home: Scaffold(body: child),
      ),
    ),
  );
}

/// A tall, wide surface so finders see every widget (PLAN 0.7).
void pltSurface(WidgetTester tester, [Size size = const Size(1400, 4000)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

/// Scrolls the widget with this key into view, taps it, and pumps a bounded time.
Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

/// Types into the field with this key and pumps so dependent buttons rebuild.
Future<void> typeKey(WidgetTester tester, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.enterText(f, text);
  await tester.pump();
}

/// Lets the toast go away so it no longer covers bottom buttons.
Future<void> waitToast(WidgetTester tester) => tester.pump(const Duration(seconds: 5));

/// The `onPressed` of the AppButton with this key.
VoidCallback? pressedOf(WidgetTester tester, String key) =>
    tester.widget<AppButton>(find.byKey(ValueKey(key))).onPressed;

/// Loads the first frames (futures resolve without a settle that would outlive timers).
Future<void> pltLoad(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Removes the screen so its timers are cancelled before the test ends (no pending timers).
Future<void> pltUnmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

/// The signed-in state of the app under test.
PlatformSessionState pltSessionOf(WidgetTester tester) {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  return container.read(platformSessionProvider);
}
