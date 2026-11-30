import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/crm/data/crm_providers.dart';
import 'package:pos_billing/features/crm/data/crm_repository.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/reservations/data/mock_reservations_repository.dart';
import 'package:pos_billing/features/reservations/data/reservation_providers.dart';
import 'package:pos_billing/features/reservations/data/reservations_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Manager-like session: EDIT on customers and loyalty, EDIT on reservations.
Session crmSession({Map<String, PermissionGrant>? permissions}) => testSession(
      persona: 'manager',
      permissions: permissions ??
          {
            Perm.crmCustomers: grant(AccessLevel.edit),
            Perm.crmLoyalty: grant(AccessLevel.edit),
            Perm.reservations: grant(AccessLevel.edit),
            Perm.salesOrdersTake: grant(AccessLevel.edit),
            Perm.salesPaymentsTake: grant(AccessLevel.edit),
          },
    );

/// The app theme, English strings from the real ARB layer and the mock CRM
/// repository. Realtime refresh of the nav badge is switched off.
Widget crmTestApp({
  required Widget child,
  required CrmRepository repo,
  Session? session,
  List<Override> overrides = const [],
}) {
  final s = session ?? crmSession();
  return ProviderScope(
    overrides: [
      ...overrides,
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      crmRepositoryProvider.overrideWithValue(repo),
      crmLiveProvider.overrideWith((ref) {}),
      // The Reservations tab (R-E) runs on its mock repository in CRM screen tests.
      reservationsRepositoryProvider.overrideWithValue(MockReservationsRepository()),
      reservationsLiveProvider.overrideWith((ref) {}),
    ],
    child: TokenTheme(
      tokens: testTokens.forBrightness(Brightness.light),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.from(testTokens.light, Brightness.light),
        home: child,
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

MockCrmRepository demoCrm({DateTime? now}) => MockCrmRepository(now: now);

/// The TextField inside the kit field with this key.
Finder fieldIn(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );
