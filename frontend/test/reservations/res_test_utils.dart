import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/reservations/data/mock_reservations_repository.dart';
import 'package:pos_billing/features/reservations/data/reservation_providers.dart';
import 'package:pos_billing/features/reservations/data/reservations_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Host session: EDIT on reservations, EDIT on settings.
Session resSession({Map<String, PermissionGrant>? permissions}) => testSession(
      persona: 'captain',
      permissions: permissions ??
          {
            Perm.reservations: grant(AccessLevel.edit),
            Perm.adminSettings: grant(AccessLevel.edit),
          },
    );

/// The app theme, English strings from the real ARB layer, and the given
/// reservations repository. Live sync (socket and polling) is switched off.
Widget resTestApp({
  required Widget child,
  required ReservationsRepository repo,
  Session? session,
}) {
  final s = session ?? resSession();
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      reservationsRepositoryProvider.overrideWithValue(repo),
      reservationsLiveProvider.overrideWith((ref) {}),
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
void useSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Lets futures and short timers finish without waiting on animations.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

MockReservationsRepository demoReservations({DateTime? now}) => MockReservationsRepository(now: now);

/// The text field inside a kit field with [key].
Finder fieldIn(Key key) => find.descendant(of: find.byKey(key), matching: find.byType(TextField));

/// True when the kit button with [key] can be tapped.
bool buttonEnabled(WidgetTester tester, Key key) {
  final inner = find.descendant(
    of: find.byKey(key),
    matching: find.byWidgetPredicate((w) => w is FilledButton || w is OutlinedButton || w is TextButton),
  );
  final w = tester.widget(inner.first);
  if (w is FilledButton) return w.onPressed != null;
  if (w is OutlinedButton) return w.onPressed != null;
  return (w as TextButton).onPressed != null;
}
