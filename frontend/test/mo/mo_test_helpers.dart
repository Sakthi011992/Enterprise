import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/auth/session_controller.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/theme/app_theme.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/ho/data/ho_models.dart';
import 'package:pos_billing/features/ho/data/ho_providers.dart';
import 'package:pos_billing/features/ho/data/ho_repository.dart';
import 'package:pos_billing/features/ho/data/mock_ho_repository.dart';
import 'package:pos_billing/features/menu/data/mock_outlet_prices_repository.dart';
import 'package:pos_billing/features/menu/data/outlet_prices_repository.dart';
import 'package:pos_billing/features/outlets/data/mock_outlets_repository.dart';
import 'package:pos_billing/features/outlets/data/outlets_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Friday 20 Nov 2026, the day the head office mock's figures are built around.
final moNow = DateTime(2026, 11, 20, 12);

/// admin at Main, Rooftop and Pollachi. [hoView] sets the optional server flag on every outlet.
List<OutletAccess> moOutlets({String persona = 'admin', bool? hoView}) => [
      for (final (id, name, code) in const [
        ('o-main', 'Main outlet', 'MAIN'),
        ('o-roof', 'Rooftop bar', 'ROOF'),
        ('o-pol', 'Pollachi', 'POL'),
      ])
        OutletAccess(
          id: id,
          name: name,
          code: code,
          persona: OutletPersona(key: persona, name: persona),
          isDefault: id == 'o-main',
          hoView: hoView,
        ),
    ];

/// Everything an owner needs on these screens.
Map<String, PermissionGrant> moAdminPermissions() => {
      Perm.outletsManage: grant(AccessLevel.edit),
      Perm.hoView: grant(AccessLevel.edit),
      Perm.menuEdit: grant(AccessLevel.edit),
      Perm.menuCentral: grant(AccessLevel.edit),
      Perm.adminSettings: grant(AccessLevel.edit),
      Perm.reportsView: grant(AccessLevel.edit),
    };

Session moSession({
  String persona = 'admin',
  Map<String, PermissionGrant>? permissions,
  List<OutletAccess>? outlets,
  String outletId = 'o-main',
}) =>
    Session(
      user: const SessionUser(id: 'u-1', username: 'owner', displayName: 'Owner'),
      tenant: const NamedRef(id: 't', name: 'Pegs & Bottles'),
      outlet: OutletRef(id: outletId, name: 'Main outlet', code: 'MAIN'),
      persona: PersonaRef(id: 'p', key: persona, name: persona, homeRoute: '/dashboard'),
      permissions: permissions ?? moAdminPermissions(),
      outlets: outlets ?? moOutlets(persona: persona),
      role: 'USER',
    );

/// A session controller that records calls instead of calling the server.
class RecordingSessionController extends SessionController {
  RecordingSessionController(Ref ref, SessionState initial, this.log) : super(ref) {
    state = initial;
  }

  final List<String> log;

  @override
  Future<bool> switchOutlet(String outletId) async {
    log.add('switch:$outletId');
    return true;
  }

  @override
  Future<void> selectOutlet(String outletId) async {
    log.add('select:$outletId');
  }

  @override
  Future<void> selectHeadOffice(String outletId) async {
    log.add('ho:$outletId');
  }
}

/// Overrides the session with [initial] and a call log.
Override recordingSession(SessionState initial, List<String> log) =>
    sessionProvider.overrideWith((ref) => RecordingSessionController(ref, initial, log));

/// The app's theme and the real English strings, with the Phase 9 mocks wired in.
/// Pass [router] instead of [child] to test navigation.
Widget moTestApp({
  Widget? child,
  GoRouter? router,
  Session? session,
  List<Override> overrides = const [],
  MockOutletsRepository? outlets,
  MockHoRepository? ho,
  MockOutletPricesRepository? prices,
  List<HoFile>? saved,
}) {
  final s = session ?? moSession();
  final theme = AppTheme.from(testTokens.light, Brightness.light);
  Widget app;
  if (router != null) {
    app = MaterialApp.router(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme,
      routerConfig: router,
    );
  } else {
    app = MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme,
      home: child,
    );
  }
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      outletsRepositoryProvider.overrideWithValue(outlets ?? MockOutletsRepository()),
      hoRepositoryProvider.overrideWithValue(ho ?? MockHoRepository()),
      outletPricesRepositoryProvider.overrideWithValue(prices ?? MockOutletPricesRepository()),
      hoClockProvider.overrideWithValue(() => moNow),
      hoExportSaverProvider.overrideWithValue((f) async => saved?.add(f)),
      ...overrides,
    ],
    child: TokenTheme(
      tokens: testTokens.forBrightness(Brightness.light),
      child: app,
    ),
  );
}

/// Sets the test surface size and clears it afterwards.
void moSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The TextField inside the kit field with this key.
Finder moField(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));

/// Types into a keyed kit field and lets the screen react.
Future<void> moType(WidgetTester tester, String key, String text) async {
  final f = moField(key);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.enterText(f, text);
  await tester.pump();
}

/// Picks an option of a kit select by its label.
Future<void> moPick<T>(WidgetTester tester, String key, String label) async {
  final f = find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DropdownButtonFormField<T>));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// The text of a keyed Text widget.
String moText(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

/// The text inside the (non-Text) widget with this key, such as a change label.
String moInner(WidgetTester tester, String key) => tester
    .widget<Text>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text)))
    .data!;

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
