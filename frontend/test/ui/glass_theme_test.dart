import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/theme/glass.dart';
import 'package:pos_billing/core/theme/theme_tokens.dart';
import 'package:pos_billing/core/theme/token_ext.dart';
import 'package:pos_billing/core/ui/ui.dart';

import 'test_harness.dart';

/// The seeded "Frosted Glass" theme, read from the same file the backend seeds.
AppThemeTokens _glass() {
  final raw = File('../backend/prisma/themes/frosted-glass.json').readAsStringSync();
  return AppThemeTokens.fromJson({
    'id': 'glass',
    'name': 'Frosted Glass',
    'revision': 1,
    'tokens': jsonDecode(raw),
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget _app(AppThemeTokens tokens, Brightness b, Widget child) => TokenTheme(
      tokens: tokens.forBrightness(b),
      child: MaterialApp(
        theme: AppTheme.from(tokens.light, Brightness.light),
        darkTheme: AppTheme.from(tokens.dark, Brightness.dark),
        themeMode: b == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, c) => GlassBackdrop(child: c!),
        home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
      ),
    );

void main() {
  final glass = _glass();

  test('Frosted Glass is a glass theme in both modes; an opaque theme is not', () {
    expect(glass.light.isGlass, isTrue);
    expect(glass.dark.isGlass, isTrue);
    expect(testTokens.light.isGlass, isFalse);
    expect(testTokens.dark.isGlass, isFalse);
  });

  test('text stays readable on the frosted panels (4.5:1 over the page colour)', () {
    for (final t in [glass.light, glass.dark]) {
      for (final panel in [t.color.background.surface, t.color.background.raised]) {
        final bg = t.solid(panel);
        for (final fg in [
          t.color.content.primary,
          t.color.content.secondary,
          t.color.content.muted
        ]) {
          expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$fg on $bg');
        }
      }
    }
  });

  test('dialogs, menus, sheets and drawers are solid in a glass theme', () {
    for (final b in Brightness.values) {
      final data = AppTheme.from(glass.forBrightness(b), b);
      expect(data.dialogTheme.backgroundColor!.a, 1.0);
      expect(data.popupMenuTheme.color!.a, 1.0);
      expect(data.bottomSheetTheme.backgroundColor!.a, 1.0);
      expect(data.canvasColor.a, 1.0);
      expect(data.colorScheme.surfaceContainer.a, 1.0);
      // The page itself is see-through so the backdrop shows.
      expect(data.scaffoldBackgroundColor.a, 0.0);
    }
  });

  test('the sidebar uses the frosted header pane in a glass theme', () {
    final ext = ExtTokens.fromTokens(glass.light, Brightness.light);
    expect(ext.navBackground, glass.light.color.background.header);
  });

  testWidgets('glass theme: backdrop behind the app and frosted cards', (tester) async {
    await tester.pumpWidget(
        _app(glass, Brightness.light, const AppCard(title: 'Sales', child: Text('₹12,400'))));
    expect(find.byKey(const ValueKey('glass-backdrop')), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('₹12,400'), findsOneWidget);
  });

  testWidgets('opaque theme: no backdrop and no blur', (tester) async {
    await tester.pumpWidget(
        _app(testTokens, Brightness.light, const AppCard(title: 'Sales', child: Text('₹12,400'))));
    expect(find.byKey(const ValueKey('glass-backdrop')), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
