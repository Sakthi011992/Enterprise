import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/online/data/mock_online_repository.dart';
import 'package:pos_billing/features/online/data/online_providers.dart';
import 'package:pos_billing/features/online/data/online_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// The mock repository's own "now" (Monday 7 Dec 2026, noon).
final onlNow = DateTime(2026, 12, 7, 12);

Session onlSession({bool manage = true, bool orders = true, bool settlements = true}) => testSession(
      persona: 'admin',
      permissions: {
        if (orders) Perm.onlineOrders: grant(AccessLevel.edit),
        if (manage) Perm.onlineManage: grant(AccessLevel.edit),
        if (settlements) Perm.onlineSettlements: grant(AccessLevel.edit),
      },
    );

/// Theme, localizations and provider overrides for the online screens. Live sync is off, the clock is fixed
/// and the alarm sound is recorded in [sounds] instead of played.
Widget onlineTestApp({
  required Widget child,
  MockOnlineRepository? repo,
  Session? session,
  List<int>? sounds,
  List<Override> overrides = const [],
}) {
  final s = session ?? onlSession();
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      onlineRepositoryProvider.overrideWithValue(repo ?? MockOnlineRepository()),
      onlineLiveProvider.overrideWith((ref) {}),
      onlineClockProvider.overrideWithValue(() => onlNow),
      onlineSoundProvider.overrideWithValue(() => sounds?.add(1)),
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

/// Wide enough for the five-column board and the wide tables.
void onlSurface(WidgetTester tester, [Size size = const Size(1400, 1400)]) {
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

/// Lets the toast go away so it no longer covers bottom buttons.
Future<void> waitToast(WidgetTester tester) => tester.pump(const Duration(seconds: 5));

/// The `onPressed` of the AppButton with this key.
VoidCallback? pressedOf(WidgetTester tester, String key) =>
    tester.widget<AppButton>(find.byKey(ValueKey(key))).onPressed;

/// Loads the first frames (futures resolve without a settle that would outlive timers).
Future<void> onlLoad(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
