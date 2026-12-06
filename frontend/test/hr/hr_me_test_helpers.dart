import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/hr/data/my_hr_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Friday 20 Nov 2026, 7:14 pm: the board's evening, with Meera already clocked in.
final hrBoardNow = DateTime(2026, 11, 20, 19, 14);

MockMyHrRepository demoMyHr({bool withIncomingOffer = true, bool hasProfile = true}) =>
    MockMyHrRepository(now: hrBoardNow, withIncomingOffer: withIncomingOffer, hasProfile: hasProfile);

/// The app theme, English strings from the real ARB layer and a [MyHrRepository].
/// The "today" clock is fixed at [hrBoardNow].
Widget hrMeTestApp({
  required Widget child,
  required MyHrRepository repo,
  Session? session,
}) {
  final s = session ?? testSession(persona: 'bartender');
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      myHrRepositoryProvider.overrideWithValue(repo),
      myHrClockProvider.overrideWithValue(() => hrBoardNow),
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

/// Sets the test surface size and clears it afterwards.
void useHrSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Taps a widget that may be off screen.
Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// The TextField inside the kit field with this key.
Finder fieldIn(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

/// Types into a field and lets the screen react.
Future<void> typeInto(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pump();
}

/// Opens a kit select by key and taps the item with [label].
Future<void> chooseOption(WidgetTester tester, String key, String label) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pump();
  await tester.tap(find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(DropdownButtonFormField<String>),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
