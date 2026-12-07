import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/features/online_order/application/online_order_controllers.dart';
import 'package:pos_billing/features/online_order/data/online_order_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../ui/test_harness.dart';

/// Pumps [child] on a phone-sized (or [size]) surface with the English strings
/// and [repo]. The quote debounce is 10 ms, the OTP resend lock is off unless
/// [resendSeconds] is set, and tracking polls only when [poll] is given.
Future<void> pumpOrder(
  WidgetTester tester,
  Widget child,
  OnlineOrderRepository repo, {
  Size size = const Size(480, 2800),
  Duration? poll,
  int resendSeconds = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      onlineOrderRepositoryProvider.overrideWithValue(repo),
      onlineOrderQuoteDebounceProvider.overrideWithValue(const Duration(milliseconds: 10)),
      onlineOrderTrackPollProvider.overrideWithValue(poll),
      onlineOrderResendSecondsProvider.overrideWithValue(resendSeconds),
    ],
    child: TokenTheme(
      tokens: testTokens.light,
      child: MaterialApp(
        theme: AppTheme.from(testTokens.light, Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  ));
  await settleOrder(tester);
}

/// Lets futures, short timers and route animations finish. `pumpAndSettle`
/// would wait for spinners forever.
Future<void> settleOrder(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls [key] into view, taps it and settles.
Future<void> tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await settleOrder(tester);
}

/// The `onPressed` of the button inside the kit button with [key]; null when
/// the button is disabled.
VoidCallback? pressedOf(WidgetTester tester, Key key) {
  final inner = find.descendant(
    of: find.byKey(key),
    matching: find.byWidgetPredicate((w) => w is FilledButton || w is OutlinedButton || w is TextButton),
  );
  final w = tester.widget(inner.first);
  if (w is FilledButton) return w.onPressed;
  if (w is OutlinedButton) return w.onPressed;
  return (w as TextButton).onPressed;
}

/// The text field inside the kit field with [key].
Finder fieldOf(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

Future<void> enter(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(fieldOf(key));
  await tester.enterText(fieldOf(key), text);
  await tester.pump();
}

/// The string of the `Text` with [key].
String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data ?? '';
