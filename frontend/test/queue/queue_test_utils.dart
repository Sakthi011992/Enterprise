import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../ui/test_harness.dart';

/// Pumps [child] with the app's localisation delegates, theme tokens and the
/// given provider overrides. The surface is [size] at pixel ratio 1.
Future<void> pumpQueue(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const [],
  Size size = const Size(400, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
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
  await tester.pump();
  await tester.pump();
}

/// The text field inside a kit field with [key].
Finder fieldIn(Key key) => find.descendant(of: find.byKey(key), matching: find.byType(TextField));
