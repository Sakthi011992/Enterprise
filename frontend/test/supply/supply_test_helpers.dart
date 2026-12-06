import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/franchise/data/franchise_models.dart';
import 'package:pos_billing/features/franchise/data/franchise_providers.dart';
import 'package:pos_billing/features/franchise/data/franchise_repository.dart';
import 'package:pos_billing/features/franchise/data/mock_franchise_repository.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';
import 'package:pos_billing/features/supply/data/outlet_directory.dart';
import 'package:pos_billing/features/supply/data/supply_providers.dart';
import 'package:pos_billing/features/supply/data/supply_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Friday 20 Nov 2026, the day the mock's indents are built around.
final supNow = DateTime(2026, 11, 20, 12);

/// Early December: the finished month is November.
final frNow = DateTime(2026, 12, 2, 12);

/// A session at [outletId] with the given permissions (EDIT on every supply
/// and franchise key by default).
Session supSession({
  String outletId = mockRoofId,
  String name = 'Rooftop bar',
  String code = 'ROOF',
  Map<String, PermissionGrant>? permissions,
}) =>
    Session(
      user: const SessionUser(id: 'u-1', username: 'tester', displayName: 'Tester'),
      tenant: const NamedRef(id: 't', name: 'Pegs & Bottles'),
      outlet: OutletRef(id: outletId, name: name, code: code),
      persona: const PersonaRef(id: 'p', key: 'storekeeper', name: 'Storekeeper', homeRoute: '/supply'),
      permissions: permissions ??
          {
            Perm.supplyIndent: grant(AccessLevel.edit),
            Perm.supplyDispatch: grant(AccessLevel.edit),
            Perm.supplyProduction: grant(AccessLevel.edit),
            Perm.franchiseManage: grant(AccessLevel.edit),
          },
      outlets: const [],
      role: 'USER',
    );

Session ckSession({Map<String, PermissionGrant>? permissions}) =>
    supSession(outletId: mockCkId, name: 'Central kitchen', code: 'CK', permissions: permissions);

Session polSession({Map<String, PermissionGrant>? permissions}) =>
    supSession(outletId: mockPolId, name: 'Pollachi', code: 'POL', permissions: permissions);

/// The app theme, English strings from the real ARB layer and the mock Supply
/// and Franchise repositories. Clocks are fixed; PDFs go to [saved] when given.
Widget supTestApp({
  required Widget child,
  required MockSupplyRepository supply,
  MockFranchiseRepository? franchise,
  Session? session,
  List<FrFile>? saved,
  List<Override> overrides = const [],
}) {
  final s = session ?? supSession(outletId: supply.currentOutletId);
  return ProviderScope(
    overrides: [
      ...overrides,
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      supplyRepositoryProvider.overrideWithValue(supply),
      franchiseRepositoryProvider.overrideWithValue(franchise ?? MockFranchiseRepository(now: frNow)),
      outletDirectoryProvider.overrideWithValue(MockOutletDirectory(currentOutletId: () => supply.currentOutletId)),
      supplyClockProvider.overrideWithValue(() => supNow),
      franchiseClockProvider.overrideWithValue(() => frNow),
      if (saved != null) franchiseFileSaverProvider.overrideWithValue((f) async => saved.add(f)),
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

/// The text of a keyed field.
String fieldText(WidgetTester tester, String key) => tester.widget<TextField>(fieldIn(key)).controller!.text;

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

/// The data of the Text with this key.
String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';

/// A Dio adapter that records requests and answers each with [respond]'s JSON.
class CaptureAdapter implements HttpClientAdapter {
  CaptureAdapter(this.respond);

  final Object? Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(respond(options)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio captureDio(CaptureAdapter adapter) => Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;
