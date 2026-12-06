import 'package:flutter/material.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';
import 'package:pos_billing/features/supply/data/outlet_directory.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/accounting_providers.dart';
import 'package:pos_billing/features/accounting/data/accounting_repository.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';
import 'package:pos_billing/features/accounting/data/ledger_providers.dart';
import 'package:pos_billing/features/accounting/data/ledger_repository.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Friday 20 Nov 2026, the day on the design board.
final boardNow = DateTime(2026, 11, 20, 12);

/// Manager-like session: EDIT on every accounting key and on reports.
Session accountingSession({Map<String, PermissionGrant>? permissions, String persona = 'manager'}) => testSession(
      persona: persona,
      permissions: permissions ??
          {
            Perm.accountingView: grant(AccessLevel.edit),
            Perm.accountingExpenses: grant(AccessLevel.edit),
            Perm.accountingPayables: grant(AccessLevel.edit),
            Perm.accountingReceivables: grant(AccessLevel.edit),
            Perm.accountingLedger: grant(AccessLevel.edit),
            Perm.reportsView: grant(AccessLevel.edit),
            Perm.salesOrdersTake: grant(AccessLevel.edit),
            Perm.salesPaymentsTake: grant(AccessLevel.edit),
          },
    );

/// Cashier column: expenses and receivables LIMITED, reports LIMITED.
Map<String, PermissionGrant> cashierPermissions() => {
      Perm.accountingView: grant(AccessLevel.view),
      Perm.accountingExpenses: grant(AccessLevel.limited),
      Perm.accountingReceivables: grant(AccessLevel.limited),
      Perm.reportsView: grant(AccessLevel.limited),
      Perm.salesOrdersTake: grant(AccessLevel.edit),
      Perm.salesPaymentsTake: grant(AccessLevel.edit),
    };

/// The app theme, English strings from the real ARB layer and the mock
/// accounting repository. The clock is fixed at [boardNow].
Widget accountingTestApp({
  required Widget child,
  required AccountingRepository repo,
  Session? session,
  List<Override> overrides = const [],
}) {
  final s = session ?? accountingSession();
  return ProviderScope(
    overrides: [
      ...overrides,
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      accountingRepositoryProvider.overrideWithValue(repo),
      accountingClockProvider.overrideWithValue(() => boardNow),
      // The ledger, bank, chart and P&L tabs (A-F) run on their mock repository.
      ledgerRepositoryProvider.overrideWithValue(MockLedgerRepository()),
      ledgerClockProvider.overrideWithValue(() => boardNow),
      // Phase 9 (M-F): the Book selector reads the outlet list; keep it off the network.
      outletDirectoryProvider.overrideWithValue(MockOutletDirectory()),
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

MockAccountingRepository demoAccounting() => MockAccountingRepository(now: boardNow);

/// The TextField inside the kit field with this key.
Finder fieldIn(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

/// Opens a kit select by key.
Future<void> openSelect<T>(WidgetTester tester, String key) async {
  await tester.tap(find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(DropdownButtonFormField<T>),
  ));
  await tester.pumpAndSettle();
}

/// Types into a keyed TextField (or a kit field) and lets the screen react.
Future<void> typeInto(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pump();
}

/// Taps a widget that may be off screen.
Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// The `onPressed` of the AppButton with this key, so a test can tell
/// enabled from disabled.
VoidCallback? pressedOf(WidgetTester tester, String key) =>
    tester.widget<AppButton>(find.byKey(ValueKey(key))).onPressed;

/// Locks the board day on the mock, as another till would have.
Future<void> lockBoardDay(MockAccountingRepository repo) => repo.zLock(const ZLockInput(
      date: '2026-11-20',
      denominations: {'500': 58, '200': 31, '100': 24, '50': 8, 'coins': '120.00'},
      differenceReason: 'Change given wrongly',
      managerPin: mockManagerPin,
      nextOpeningFloat: '5000.00',
    ));
