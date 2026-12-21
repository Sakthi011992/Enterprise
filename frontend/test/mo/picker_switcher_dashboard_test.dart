import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/auth/session_controller.dart';
import 'package:pos_billing/core/shell/outlet_switcher.dart';
import 'package:pos_billing/core/theme/theme_providers.dart';
import 'package:pos_billing/features/auth/presentation/outlet_picker_screen.dart';
import 'package:pos_billing/features/reports/data/overview_models.dart';
import 'package:pos_billing/features/reports/presentation/dashboard_overview.dart';
import 'package:pos_billing/features/reports/presentation/dashboard_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';
import 'mo_test_helpers.dart';

/// Stands in for the Hive-backed light/dark store the sign-in screens read.
class _FakeModeStore implements ThemeModeStore {
  @override
  ThemeMode read() => ThemeMode.light;

  @override
  Future<void> write(ThemeMode mode) async {}
}

Override _fakeThemeMode() => themeModeProvider.overrideWith((ref) => ThemeModeController(_FakeModeStore()));

OutletChoice _choice(List<OutletAccess> outlets) => OutletChoice(selectionToken: 'sel', outlets: outlets);

Future<List<String>> _openPicker(
  WidgetTester tester,
  List<OutletAccess> outlets,
) async {
  final log = <String>[];
  tester.view.physicalSize = const Size(700, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(moTestApp(
    child: const OutletPickerScreen(),
    session: moSession(),
    overrides: [
      _fakeThemeMode(),
      recordingSession(SessionState(pendingOutletChoice: _choice(outlets)), log),
    ],
  ));
  await tester.pumpAndSettle();
  return log;
}

void main() {
  group('outlet picker', () {
    testWidgets('an admin sees the All outlets (head office) card above the outlets', (tester) async {
      await _openPicker(tester, moOutlets());
      expect(find.byKey(const ValueKey('mo-picker-ho')), findsOneWidget);
      expect(find.text('All outlets (head office)'), findsOneWidget);
      expect(find.text('Rooftop bar'), findsOneWidget);
    });

    testWidgets('a waiter does not see it', (tester) async {
      await _openPicker(tester, moOutlets(persona: 'waiter'));
      expect(find.byKey(const ValueKey('mo-picker-ho')), findsNothing);
      expect(find.text('Rooftop bar'), findsOneWidget);
    });

    testWidgets('the server flag decides when it is sent', (tester) async {
      await _openPicker(tester, moOutlets(persona: 'admin', hoView: false));
      expect(find.byKey(const ValueKey('mo-picker-ho')), findsNothing);
    });

    testWidgets('a custom persona with ho.view sees it when the server says so', (tester) async {
      await _openPicker(tester, moOutlets(persona: 'owner', hoView: true));
      expect(find.byKey(const ValueKey('mo-picker-ho')), findsOneWidget);
    });

    testWidgets('tapping it opens head office through the default outlet', (tester) async {
      final log = await _openPicker(tester, moOutlets());
      await tapKey(tester, 'mo-picker-ho');
      expect(log, ['ho:o-main']);
    });

    testWidgets('an outlet card still picks that outlet and shows its live line', (tester) async {
      final outlets = [
        for (final o in moOutlets())
          OutletAccess(
            id: o.id,
            name: o.name,
            code: o.code,
            persona: o.persona,
            isDefault: o.isDefault,
            live: o.id == 'o-roof' ? const OutletLive(dayStatus: 'OPEN', occupiedTables: 8) : null,
          ),
      ];
      final log = await _openPicker(tester, outlets);
      expect(moText(tester, 'mo-picker-live-o-roof'), 'Open · 8 tables occupied');
      expect(find.byKey(const ValueKey('mo-picker-live-o-main')), findsNothing);
      await tester.tap(find.text('Rooftop bar'));
      await tester.pump();
      expect(log, ['select:o-roof']);
    });
  });

  group('session outlet access', () {
    test('canHeadOffice falls back to the personas that hold ho.view by default', () {
      OutletAccess a(String persona, {bool? hoView}) => OutletAccess(
            id: 'o',
            name: 'O',
            code: 'O',
            persona: OutletPersona(key: persona, name: persona),
            isDefault: false,
            hoView: hoView,
          );
      expect(a('admin').canHeadOffice, isTrue);
      expect(a('accountant').canHeadOffice, isTrue);
      expect(a('manager').canHeadOffice, isFalse);
      expect(a('manager', hoView: true).canHeadOffice, isTrue);
      expect(a('admin', hoView: false).canHeadOffice, isFalse);
    });

    test('hoView and live survive the JSON round trip', () {
      final json = OutletAccess(
        id: 'o',
        name: 'O',
        code: 'O',
        persona: const OutletPersona(key: 'admin', name: 'Admin'),
        isDefault: true,
        hoView: true,
        live: const OutletLive(dayStatus: 'OPEN', occupiedTables: 3, openOrders: 2),
      ).toJson();
      final back = OutletAccess.fromJson(json);
      expect(back.hoView, isTrue);
      expect(back.live!.dayStatus, 'OPEN');
      expect(back.live!.occupiedTables, 3);
      // Old payloads without the new keys still parse.
      final old = OutletAccess.fromJson({
        'id': 'o',
        'name': 'O',
        'code': 'O',
        'persona': {'key': 'manager', 'name': 'Manager'},
        'isDefault': false,
      });
      expect(old.hoView, isNull);
      expect(old.live, isNull);
    });
  });

  group('header switcher', () {
    GoRouter router(Session s) => GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, __) => Scaffold(
                body: Center(child: OutletSwitcher(session: s, narrow: false)),
              ),
            ),
            GoRoute(path: '/ho', builder: (_, __) => const Scaffold(body: Text('HEAD OFFICE PAGE'))),
            GoRoute(path: '/dashboard', builder: (_, __) => const Scaffold(body: Text('HOME'))),
          ],
        );

    testWidgets('All outlets opens /ho and marks the head office view', (tester) async {
      final s = moSession();
      await tester.pumpWidget(moTestApp(router: router(s), session: s));
      await tester.pumpAndSettle();
      expect(moText(tester, 'mo-switcher-label'), 'Main outlet');

      await tester.tap(find.byKey(const ValueKey('mo-switcher')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mo-switcher-ho')), findsOneWidget);
      // Live lines come from /ho/outlets.
      expect(find.text('Open · 22 tables occupied'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('mo-switcher-ho')));
      await tester.pumpAndSettle();

      expect(find.text('HEAD OFFICE PAGE'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.text('HEAD OFFICE PAGE')));
      expect(container.read(headOfficeProvider), isTrue);
    });

    testWidgets('without ho.view there is no All outlets item', (tester) async {
      final s = moSession(permissions: {});
      await tester.pumpWidget(moTestApp(router: router(s), session: s));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mo-switcher')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mo-switcher-ho')), findsNothing);
      expect(find.byKey(const ValueKey('mo-switcher-o-roof')), findsOneWidget);
    });

    testWidgets('the label reads All outlets while head office is showing', (tester) async {
      final s = moSession();
      final r = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
              body: Center(child: OutletSwitcher(session: s, narrow: false, headOfficeActive: true)),
            ),
          ),
        ],
      );
      await tester.pumpWidget(moTestApp(router: r, session: s));
      await tester.pumpAndSettle();
      expect(moText(tester, 'mo-switcher-label'), 'All outlets');
    });

    testWidgets('picking an outlet switches to it and clears the head office view', (tester) async {
      final s = moSession();
      final log = <String>[];
      await tester.pumpWidget(moTestApp(
        router: router(s),
        session: s,
        overrides: [recordingSession(SessionState(session: s), log)],
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mo-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mo-switcher-o-roof')));
      await tester.pumpAndSettle();
      expect(log, ['switch:o-roof']);
    });
  });

  group('dashboard chips', () {
    Override dashData() => dashboardOverviewProvider.overrideWith((ref, period) async => Overview.fromJson({
          'period': period,
          'compareLabel': 'same day last week',
          'kpis': {
            'netSales': {'value': 12000, 'previous': 10000, 'changePct': 20, 'spark': [0, 5000, 7000]},
            'bills': {'value': 40, 'previous': 40, 'changePct': 0, 'spark': []},
            'avgBill': {'value': 315, 'previous': 300, 'changePct': 5, 'spark': []},
            'guests': {'value': 90, 'previous': 0, 'changePct': null, 'spark': []},
          },
          'sales': {'bucket': 'hour', 'startsAt': '2026-12-20T05:00:00Z', 'current': [0, 5000, 7000], 'previous': [0, 4000, 6000]},
          'topItems': [],
          'payments': {'total': 0, 'rows': []},
          'rightNow': {'openTables': 3, 'totalTables': 12},
        }));

    Future<List<String>> openDashboard(WidgetTester tester, {Session? session, Size size = const Size(700, 1600)}) async {
      final s = session ?? moSession();
      final log = <String>[];
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(moTestApp(
        child: const DashboardScreen(),
        session: s,
        overrides: [dashData(), recordingSession(SessionState(session: s), log)],
      ));
      await tester.pumpAndSettle();
      return log;
    }

    testWidgets('one chip per outlet plus All', (tester) async {
      await openDashboard(tester);
      for (final id in ['o-main', 'o-roof', 'o-pol']) {
        expect(find.byKey(ValueKey('mo-dash-chip-$id')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('mo-dash-chip-all')), findsOneWidget);
      // The outlet's own figures show until All is picked.
      expect(find.byKey(const ValueKey('mo-dash-all-panel')), findsNothing);
      expect(find.byKey(const ValueKey('dash-kpi-net')), findsOneWidget);
    });

    testWidgets('All shows today across outlets from /ho/summary', (tester) async {
      await openDashboard(tester);
      await tapKey(tester, 'mo-dash-chip-all');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mo-dash-all-panel')), findsOneWidget);
      expect(moText(tester, 'mo-dash-all-net'), '₹1,75,500');
      expect(moText(tester, 'mo-dash-all-line'), '301 orders · 590 covers · +8.7% vs yesterday');
      expect(find.byKey(const ValueKey('mo-dash-all-row-o-roof')), findsOneWidget);
      expect(moText(tester, 'mo-dash-all-approvals'), '2 approvals are waiting');
      expect(find.byKey(const ValueKey('dash-kpi-net')), findsNothing);

      // Back to the outlet's own dashboard.
      await tapKey(tester, 'mo-dash-chip-o-main');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mo-dash-all-panel')), findsNothing);
      expect(find.byKey(const ValueKey('dash-kpi-net')), findsOneWidget);
    });

    testWidgets('narrow phone: outlets that do not fit become a dropdown, with a gap above', (tester) async {
      final log = await openDashboard(tester, size: const Size(320, 1600));
      expect(find.byKey(const ValueKey('segmented-bar-select')), findsOneWidget, reason: 'no clipped bar');
      expect(find.byKey(const ValueKey('mo-dash-chip-o-roof')), findsNothing);
      expect(tester.getRect(find.byKey(const ValueKey('mo-dash-chips'))).top, greaterThan(0), reason: 'gap above the bar');
      await tester.tap(find.byKey(const ValueKey('segmented-bar-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rooftop bar').last);
      await tester.pumpAndSettle();
      expect(log, ['switch:o-roof']);
    });

    testWidgets('another outlet chip switches to that outlet', (tester) async {
      final log = await openDashboard(tester);
      await tapKey(tester, 'mo-dash-chip-o-roof');
      expect(log, ['switch:o-roof']);
    });

    testWidgets('without ho.view there is no All chip', (tester) async {
      await openDashboard(tester, session: moSession(permissions: {Perm.reportsView: grant(AccessLevel.edit)}));
      expect(find.byKey(const ValueKey('mo-dash-chip-o-roof')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-dash-chip-all')), findsNothing);
    });

    testWidgets('a person with one outlet and no head office sees no chips', (tester) async {
      await openDashboard(
        tester,
        session: moSession(
          permissions: {Perm.reportsView: grant(AccessLevel.edit)},
          outlets: [moOutlets().first],
        ),
      );
      expect(find.byKey(const ValueKey('mo-dash-chips')), findsNothing);
    });
  });
}
