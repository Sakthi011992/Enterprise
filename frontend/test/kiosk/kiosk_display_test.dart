import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session_controller.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/features/kiosk/presentation/kiosk_display_screen.dart';

import '../guest_requests/guest_test_helpers.dart' show FakeSessionStore;
import '../mo/mo_test_helpers.dart' show moSession, recordingSession;
import '../supply/supply_test_helpers.dart' as sup;
import '../ui/test_harness.dart';

Future<void> _pump(WidgetTester tester, Object? Function(dynamic) respond) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recordingSession(SessionState(session: moSession()), []),
      sessionStoreProvider.overrideWithValue(FakeSessionStore(moSession())),
      dioProvider.overrideWithValue(sup.captureDio(sup.CaptureAdapter(respond)))],
    child: TokenTheme(
      tokens: testTokens.light,
      child: MaterialApp(
        theme: AppTheme.from(testTokens.light, Brightness.light),
        home: const KioskDisplayScreen(),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('no specials shows a friendly welcome, not an error', (tester) async {
    await _pump(tester, (_) => []);
    expect(find.byKey(const Key('kiosk-welcome')), findsOneWidget);
    expect(find.textContaining('Error'), findsNothing);
    expect(find.text('Exit'), findsNothing);
  });

  testWidgets('a special shows its name, price and badge', (tester) async {
    await _pump(tester, (_) => [
          {
            'label': 'Craft beer pitcher + Chicken 65',
            'product': {'name': 'Craft beer pitcher + Chicken 65', 'price': '899.00'},
          },
          {
            'label': 'Ladies night',
            'product': {'name': 'Cocktail of the day', 'price': '350.00'},
          },
        ]);
    expect(find.byKey(const Key('kiosk-headline')), findsOneWidget);
    expect(find.text('Craft beer pitcher + Chicken 65'), findsOneWidget);
    expect(find.text("Tonight's special"), findsOneWidget);
    expect(find.byKey(const Key('kiosk-price')), findsOneWidget);
    expect(find.byKey(const Key('kiosk-dots')), findsOneWidget);
  });
}
