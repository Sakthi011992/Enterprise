import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/theme/theme_tokens.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/reservations/data/reservation_models.dart';
import 'package:pos_billing/features/reservations/presentation/reservation_dialogs.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

/// Scenario check: every popup (dialog, bottom sheet, popup menu, dropdown,
/// drawer) has a solid background in every seeded theme, light and dark, so
/// the page behind never shows through its text. Frosted Glass is the theme
/// that used to leak: its `raised` and `surface` colours are see-through.

Map<String, AppThemeTokens> _seededThemes() {
  final dir = Directory('../backend/prisma/themes');
  return {
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
      f.uri.pathSegments.last: AppThemeTokens.fromJson({
        'id': f.uri.pathSegments.last,
        'name': f.uri.pathSegments.last,
        'revision': 1,
        'tokens': jsonDecode(f.readAsStringSync()),
      }),
  };
}

AppThemeTokens _glass() => _seededThemes()['frosted-glass.json']!;

Widget _app(AppThemeTokens tokens, Brightness b, Widget home) => TokenTheme(
      tokens: tokens.forBrightness(b),
      child: MaterialApp(
        theme: AppTheme.from(tokens.light, Brightness.light),
        darkTheme: AppTheme.from(tokens.dark, Brightness.dark),
        themeMode: b == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, c) => GlassBackdrop(child: c!),
        home: Scaffold(body: home),
      ),
    );

/// The colour a popup paints behind its content: the first non-transparent
/// Material or box decoration under [popup].
Color _popupColor(WidgetTester tester, Finder popup) {
  for (final m in tester.widgetList<Material>(find.descendant(of: popup, matching: find.byType(Material)))) {
    if (m.type != MaterialType.transparency && m.color != null && m.color!.a > 0) return m.color!;
  }
  fail('no painted surface found under $popup');
}

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  final themes = _seededThemes();

  test('the seeded themes are all found (Frosted Glass among them)', () {
    expect(themes.keys, contains('frosted-glass.json'));
    expect(themes.length, greaterThanOrEqualTo(4));
  });

  test('every popup background in the theme is opaque, in every seeded theme and mode', () {
    for (final MapEntry(key: name, value: theme) in themes.entries) {
      for (final b in Brightness.values) {
        final t = theme.forBrightness(b);
        final d = AppTheme.from(t, b);
        final why = '$name ${b.name}';
        expect(t.popupSurface.a, 1.0, reason: '$why popupSurface');
        expect(t.popupSurfaceLow.a, 1.0, reason: '$why popupSurfaceLow');
        expect(d.dialogTheme.backgroundColor!.a, 1.0, reason: '$why dialog');
        expect(d.bottomSheetTheme.backgroundColor!.a, 1.0, reason: '$why sheet');
        expect(d.popupMenuTheme.color!.a, 1.0, reason: '$why popup menu');
        expect(d.drawerTheme.backgroundColor!.a, 1.0, reason: '$why drawer');
        expect(d.menuTheme.style!.backgroundColor!.resolve({})!.a, 1.0, reason: '$why menu');
        expect(d.dropdownMenuTheme.menuStyle!.backgroundColor!.resolve({})!.a, 1.0, reason: '$why dropdown');
        expect(d.datePickerTheme.backgroundColor!.a, 1.0, reason: '$why date picker');
        expect(d.canvasColor.a, 1.0, reason: '$why canvas (dropdown lists)');
      }
    }
  });

  test('in an opaque theme the popup colour is exactly the raised token', () {
    final t = themes['ink-emerald.json']!.light;
    expect(t.isGlass, isFalse);
    expect(t.popupSurface, t.color.background.raised);
  });

  group('Frosted Glass on a phone (360 dp)', () {
    final glass = _glass();

    for (final b in Brightness.values) {
      testWidgets('cancel booking dialog is solid (${b.name})', (tester) async {
        await _phone(tester);
        final r = Reservation.fromJson({'id': 'r1', 'guestName': 'Kavya R', 'partySize': 12, 'status': 'CONFIRMED'});
        await tester.pumpWidget(_app(glass, b, Builder(
          builder: (context) => TextButton(
            onPressed: () => showCloseReservationDialog(context, reservation: r, noShow: false),
            child: const Text('open'),
          ),
        )));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Cancel booking for Kavya R?'), findsOneWidget);
        final c = _popupColor(tester, find.byKey(const ValueKey('res-close-dialog')));
        expect(c.a, 1.0);
        expect(c, glass.forBrightness(b).popupSurface);
      });

      testWidgets('confirm dialog is solid (${b.name})', (tester) async {
        await _phone(tester);
        await tester.pumpWidget(_app(glass, b, Builder(
          builder: (context) => TextButton(
            onPressed: () => showConfirmDialog(context, title: 'Void order?', message: 'This cannot be undone.'),
            child: const Text('open'),
          ),
        )));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(_popupColor(tester, find.byType(AlertDialog)).a, 1.0);
      });

      testWidgets('bottom sheet with no colour of its own is solid (${b.name})', (tester) async {
        await _phone(tester);
        await tester.pumpWidget(_app(glass, b, Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => const SizedBox(height: 200, child: Text('Item sheet')),
            ),
            child: const Text('open'),
          ),
        )));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(_popupColor(tester, find.byType(BottomSheet)).a, 1.0);
      });

      testWidgets('⋮ popup menu is solid (${b.name})', (tester) async {
        await _phone(tester);
        await tester.pumpWidget(_app(glass, b, Align(
          alignment: Alignment.topRight,
          child: PopupMenuButton<int>(
            key: const ValueKey('more'),
            itemBuilder: (_) => const [PopupMenuItem(value: 1, child: Text('Edit'))],
          ),
        )));
        await tester.tap(find.byKey(const ValueKey('more')));
        await tester.pumpAndSettle();
        final menu = find.ancestor(of: find.text('Edit'), matching: find.byType(Material)).last;
        expect(tester.widget<Material>(menu).color!.a, 1.0);
      });

      testWidgets('AppSelect dropdown list is solid (${b.name})', (tester) async {
        await _phone(tester);
        await tester.pumpWidget(_app(glass, b, Padding(
          padding: const EdgeInsets.all(16),
          child: AppSelect<String>(
            label: 'Deposit',
            value: 'a',
            items: const [AppSelectItem('a', 'Refund'), AppSelectItem('b', 'Keep')],
            onChanged: (_) {},
          ),
        )));
        await tester.tap(find.text('Refund'));
        await tester.pumpAndSettle();
        // Flutter paints the open list with the button's dropdownColor.
        expect(find.text('Keep'), findsWidgets);
        final button = tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>));
        expect(button.dropdownColor!.a, 1.0);
      });
    }
  });

  test('no popup in lib/ sets its background to a see-through token', () {
    // A popup's own background must be `popupSurface` (or a solid palette
    // colour), never the raw `raised` / `surface` tokens, which are see-through
    // in glass themes. Looks a few lines after each popup constructor.
    final popup = RegExp(
        r'\b(AlertDialog|Dialog|SimpleDialog|Drawer|showModalBottomSheet<[^>]*>|showModalBottomSheet|PopupMenuButton<[^>]*>|DropdownButtonFormField<[^>]*>|DropdownButton<[^>]*>)\(');
    final leak = RegExp(r'(backgroundColor|dropdownColor|color):\s*[\w.()]*color\.background\.(raised|surface)\b');
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('core/theme/')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!popup.hasMatch(lines[i])) continue;
        for (var j = i; j < lines.length && j <= i + 8; j++) {
          if (leak.hasMatch(lines[j])) offenders.add('${f.path}:${j + 1}: ${lines[j].trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: 'use t.popupSurface for popup backgrounds');
  });
}
