import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/entitlements/entitlements_provider.dart';
import 'package:pos_billing/core/entitlements/entitlements_repository.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/monitoring/data/mock_monitoring_repository.dart';
import 'package:pos_billing/features/monitoring/data/monitoring_providers.dart';
import 'package:pos_billing/features/monitoring/data/monitoring_repository.dart';
import 'package:pos_billing/features/subscription/data/mock_subscription_repository.dart';
import 'package:pos_billing/features/subscription/data/sub_file_saver.dart';
import 'package:pos_billing/features/subscription/data/subscription_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// The fixed "now" of the Phase 11 tenant tests.
final saasNow = DateTime(2026, 12, 9, 12);

/// A signed-in admin by default: Subscription and Monitoring at EDIT. Pass [admin] false for staff
/// (no `subscription.view`) and [support] to change the `support.manage` level.
Session saasSession({
  bool admin = true,
  AccessLevel support = AccessLevel.edit,
  Map<String, PermissionGrant> extra = const {},
}) =>
    testSession(
      persona: admin ? 'admin' : 'waiter',
      permissions: {
        Perm.salesOrdersTake: grant(AccessLevel.edit),
        if (admin) Perm.subscriptionView: grant(AccessLevel.edit),
        if (support != AccessLevel.none) Perm.supportManage: grant(support),
        ...extra,
      },
    );

/// Files the screens "saved", as `name` in order.
class SavedFiles {
  final List<String> names = [];
  final List<List<int>> bytes = [];
}

/// Theme, localizations and provider overrides for the tenant SaaS screens. Timers (entitlement
/// refresh, session poll) are off and the clock is fixed.
Widget saasTestApp({
  required Widget child,
  Session? session,
  MockEntitlementsRepository? entitlements,
  MockSubscriptionRepository? subscription,
  MockMonitoringRepository? monitoring,
  SavedFiles? saved,
  List<Override> overrides = const [],
}) {
  final s = session ?? saasSession();
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      entitlementsRepositoryProvider.overrideWithValue(entitlements ?? MockEntitlementsRepository()),
      subscriptionRepositoryProvider.overrideWithValue(subscription ?? MockSubscriptionRepository()),
      monitoringRepositoryProvider.overrideWithValue(monitoring ?? MockMonitoringRepository(clock: () => saasNow)),
      entitlementsRefreshIntervalProvider.overrideWithValue(null),
      supportPollIntervalProvider.overrideWithValue(null),
      saasClockProvider.overrideWithValue(() => saasNow),
      subFileSaverProvider.overrideWithValue((name, bytes) async {
        saved?.names.add(name);
        saved?.bytes.add(bytes);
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

/// A tall surface: finders skip off-screen widgets, and the pages are long.
void saasSurface(WidgetTester tester, [Size size = const Size(1400, 4000)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

/// Scrolls the widget with this key into view, taps it, and pumps a bounded time
/// (pumpAndSettle would run past the toast's timer).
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

/// The `onPressed` of the AppButton with this key.
VoidCallback? pressedOf(WidgetTester tester, String key) =>
    tester.widget<AppButton>(find.byKey(ValueKey(key))).onPressed;

/// Lets futures resolve without a settle that would outlive timers.
Future<void> saasLoad(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets the toast go away so it no longer covers bottom buttons.
Future<void> waitToast(WidgetTester tester) => tester.pump(const Duration(seconds: 5));
