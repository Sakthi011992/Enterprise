import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/accounting/data/ledger_providers.dart';
import 'package:pos_billing/features/accounting/data/ledger_repository.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// The demo "today" of the ledger tests: late in the board's November.
final ledgerTestNow = DateTime(2026, 11, 25);

/// Accountant session: EDIT on accounting.view and accounting.ledger.
Session ledgerSession({Map<String, PermissionGrant>? permissions}) => testSession(
      persona: 'accountant',
      permissions: permissions ??
          {
            Perm.accountingView: grant(AccessLevel.edit),
            Perm.accountingLedger: grant(AccessLevel.edit),
          },
    );

/// View-only accountant.
Session ledgerViewSession() => ledgerSession(permissions: {
      Perm.accountingView: grant(AccessLevel.view),
      Perm.accountingLedger: grant(AccessLevel.view),
    });

/// The app theme, English strings from the real ARB layer and the given
/// ledger repository. The clock is fixed to [ledgerTestNow]; the CSV picker and
/// the export saver can be replaced.
Widget ledgerTestApp({
  required Widget child,
  required LedgerRepository repo,
  Session? session,
  DateTime? now,
  BankCsvPicker? csvPicker,
  ExportSaver? saver,
  List<Override> overrides = const [],
}) {
  final s = session ?? ledgerSession();
  final today = now ?? ledgerTestNow;
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      ledgerRepositoryProvider.overrideWithValue(repo),
      ledgerClockProvider.overrideWithValue(() => today),
      if (csvPicker != null) ledgerCsvPickerProvider.overrideWithValue(csvPicker),
      if (saver != null) ledgerExportSaverProvider.overrideWithValue(saver),
      ...overrides,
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

void useLedgerSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Lets futures and short timers finish without waiting on animations.
Future<void> ledgerSettle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

MockLedgerRepository demoLedger({int pageSize = 50}) => MockLedgerRepository(pageSize: pageSize);

/// Scrolls the widget with [key] into view, taps it and lets the UI settle.
Future<void> tapLedgerKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await ledgerSettle(tester);
}

/// The text field inside the kit field with [key].
Finder ledgerFieldIn(String key) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));

/// Types [text] into the kit field with [key] and pumps (a `tester.pump()`
/// after `enterText`, so the widget sees the change).
Future<void> typeLedger(WidgetTester tester, String key, String text) async {
  final f = ledgerFieldIn(key);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// Opens the kit select with [key] and picks the option labelled [label].
Future<void> pickLedgerOption(WidgetTester tester, String key, String label) async {
  final select = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
  );
  await tester.ensureVisible(select);
  await tester.pump();
  await tester.tap(select);
  await tester.pumpAndSettle();
  final item = find.text(label).last;
  await tester.ensureVisible(item);
  await tester.pump();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

/// True when the kit button with [key] can be tapped.
bool ledgerButtonEnabled(WidgetTester tester, String key) {
  final inner = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byWidgetPredicate((w) => w is FilledButton || w is OutlinedButton || w is TextButton),
  );
  final w = tester.widget(inner.first);
  if (w is FilledButton) return w.onPressed != null;
  if (w is OutlinedButton) return w.onPressed != null;
  return (w as TextButton).onPressed != null;
}

/// The string shown by the `Text` with [key].
String ledgerTextOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';
