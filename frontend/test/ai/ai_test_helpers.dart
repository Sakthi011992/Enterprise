import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/ai/data/ai_models.dart';
import 'package:pos_billing/features/ai/data/ai_providers.dart';
import 'package:pos_billing/features/ai/data/ai_repository.dart';
import 'package:pos_billing/features/ai/data/mock_ai_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// The mock's "today" (Tuesday 8 Dec 2026, noon): yesterday is 7 Dec.
final aiNow = DateTime(2026, 12, 8, 12);

Session aiSession({bool aiUse = true}) => testSession(
      persona: 'admin',
      permissions: {if (aiUse) Perm.aiUse: grant(AccessLevel.edit)},
    );

/// Files the fake file dialog hands over.
List<AiPickedFile> menuFiles() => [AiPickedFile(name: 'menu-2026.xlsx', bytes: const [1, 2, 3])];
List<AiPickedFile> staffFiles() => [AiPickedFile(name: 'staff.csv', bytes: const [1, 2, 3])];

/// Theme, localizations and provider overrides for the AI screens. The file dialog returns [files].
Widget aiTestApp({
  required Widget child,
  MockAiRepository? repo,
  Session? session,
  List<AiPickedFile>? files,
  List<Override> overrides = const [],
}) {
  final s = session ?? aiSession();
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      aiRepositoryProvider.overrideWithValue(repo ?? MockAiRepository()),
      aiClockProvider.overrideWithValue(() => aiNow),
      aiFilePickerProvider.overrideWithValue(() async => files ?? menuFiles()),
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

/// A tall, wide surface: finders skip widgets that are off screen, and the preview table needs room.
void aiSurface(WidgetTester tester, [Size size = const Size(1600, 4000)]) {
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
Future<void> aiLoad(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The label of the choice chip or badge with this key.
Finder k(String key) => find.byKey(ValueKey(key));
