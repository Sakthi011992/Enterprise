import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/hr/data/hr_models.dart';
import 'package:pos_billing/features/hr/data/hr_providers.dart';
import 'package:pos_billing/features/hr/data/hr_repository.dart';
import 'package:pos_billing/features/hr/data/mock_hr_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Friday 20 Nov 2026 (the week 16-22 Nov), the day the mock's attendance is built around.
final hrBoardNow = DateTime(2026, 11, 20, 12);

/// The Monday of that week.
const hrBoardWeek = '2026-11-16';

/// HR persona: the five hr keys EDIT, users and accounting VIEW.
Session hrSession({Map<String, PermissionGrant>? permissions}) => testSession(
      persona: 'hr',
      permissions: permissions ??
          {
            Perm.hrRoster: grant(AccessLevel.edit),
            Perm.hrAttendance: grant(AccessLevel.edit),
            Perm.hrLeave: grant(AccessLevel.edit),
            Perm.hrTips: grant(AccessLevel.edit),
            Perm.hrPayroll: grant(AccessLevel.edit),
            Perm.adminUsers: grant(AccessLevel.view),
            Perm.accountingView: grant(AccessLevel.view),
          },
    );

/// All five hr keys at VIEW.
Map<String, PermissionGrant> hrViewOnly() => {
      Perm.hrRoster: grant(AccessLevel.view),
      Perm.hrAttendance: grant(AccessLevel.view),
      Perm.hrLeave: grant(AccessLevel.view),
      Perm.hrTips: grant(AccessLevel.view),
      Perm.hrPayroll: grant(AccessLevel.view),
    };

MockHrRepository demoHr() => MockHrRepository(now: hrBoardNow);

/// The app theme, English strings from the real ARB layer and an HR repository.
/// The clock is fixed at [hrBoardNow]; exports go to [saved] when given.
Widget hrTestApp({
  required Widget child,
  required HrRepository repo,
  Session? session,
  List<HrFile>? saved,
  List<Override> overrides = const [],
}) {
  final s = session ?? hrSession();
  return ProviderScope(
    overrides: [
      ...overrides,
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      hrRepositoryProvider.overrideWithValue(repo),
      hrClockProvider.overrideWithValue(() => hrBoardNow),
      if (saved != null) hrExportSaverProvider.overrideWithValue((f) async => saved.add(f)),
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

/// The TextField inside the kit field with this key.
Finder fieldIn(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

/// Opens a kit select by key.
Future<void> openSelect<T>(WidgetTester tester, String key) async {
  final f = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(DropdownButtonFormField<T>),
  );
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Picks an option of a kit select by its label.
Future<void> pickOption<T>(WidgetTester tester, String key, String label) async {
  await openSelect<T>(tester, key);
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// Types into a keyed field and lets the screen react.
Future<void> typeInto(WidgetTester tester, String key, String text) async {
  final f = fieldIn(key);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.enterText(f, text);
  await tester.pump();
}

/// Taps a widget that may be off screen.
Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  // A bounded settle: pumpAndSettle would run past the snackbar's 4 s timer and dismiss the toast.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

/// The `onPressed` of the AppButton with this key.
VoidCallback? pressedOf(WidgetTester tester, String key) =>
    tester.widget<AppButton>(find.byKey(ValueKey(key))).onPressed;

/// The shift of [staffId] on [date] in the mock's roster.
Future<HrShift> shiftOf(HrRepository repo, String staffId, String date) async {
  final roster = await repo.roster(mondayOf(date));
  return roster.staff.firstWhere((r) => r.staff.id == staffId).onDate(date).first;
}

/// Monday of the week of a `YYYY-MM-DD` date in November 2026.
String mondayOf(String date) {
  final d = DateTime.parse(date);
  final m = d.subtract(Duration(days: d.weekday - 1));
  return '${m.year}-${m.month.toString().padLeft(2, '0')}-${m.day.toString().padLeft(2, '0')}';
}
