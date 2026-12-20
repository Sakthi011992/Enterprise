import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/theme/theme_providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/auth/data/auth_repository.dart';
import 'package:pos_billing/features/auth/presentation/pin_login_screen.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// A signed-out tablet that has its device key.
class _TabletStore extends FakeSessionStore {
  _TabletStore() : super(null);

  @override
  String? get deviceKey => 'device-key';
}

class _FakeModeStore implements ThemeModeStore {
  @override
  ThemeMode read() => ThemeMode.light;

  @override
  Future<void> write(ThemeMode mode) async {}
}

const _staff = PinStaffList(outletName: 'Main outlet', staff: [
  PinStaffMember(userId: 'u1', displayName: 'Ravi Kumar', personaName: 'Cashier'),
  PinStaffMember(userId: 'u2', displayName: 'Asha S', personaName: 'Captain'),
]);

Future<void> _open(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(_TabletStore()),
      pinStaffProvider.overrideWith((ref) async => _staff),
      themeModeProvider.overrideWith((ref) => ThemeModeController(_FakeModeStore())),
    ],
    child: TokenTheme(
      tokens: testTokens.forBrightness(Brightness.light),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.from(testTokens.light, Brightness.light),
        home: const PinLoginScreen(),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('tablet: pick your face, then a 72 dp keypad for that person', (tester) async {
    await _open(tester, const Size(1180, 820));
    expect(find.text('Who is signing in?'), findsOneWidget);
    expect(find.text('RK'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pin-staff-u2')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pin-pad-u2')), findsOneWidget);
    final key = find.ancestor(of: find.text('5'), matching: find.byType(Container)).first;
    expect(tester.getSize(key).width, 72);
  });

  testWidgets('phone: names in a row above the keypad', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('pin-names')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pin-staff-u1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pin-pad-u1')), findsOneWidget);
  });
}
