// Phone top bar: the title never runs under the header icons.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/shell/app_shell.dart';
import 'package:pos_billing/core/shell/nav_registry.dart';
import 'package:pos_billing/core/shell/nav_sections.dart';
import 'package:pos_billing/core/shell/notifications.dart';
import 'package:pos_billing/core/theme/theme_providers.dart';

import '../crm/crm_test_helpers.dart' show useSurface;
import '../mo/mo_test_helpers.dart';

class _FakeModeStore implements ThemeModeStore {
  @override
  ThemeMode read() => ThemeMode.light;

  @override
  Future<void> write(ThemeMode mode) async {}
}

class _FakeNotifications extends NotificationsRepository {
  _FakeNotifications() : super(Dio());

  @override
  Future<({List<AppNotification> items, int unreadCount})> list({bool unreadOnly = false}) async =>
      (items: const <AppNotification>[], unreadCount: 0);
}

Future<void> _pump(WidgetTester tester, double width, String location) async {
  useSurface(tester, Size(width, 800));
  final base = moSession();
  final session = Session(
    user: base.user,
    tenant: base.tenant,
    outlet: const OutletRef(id: 'o-main', name: 'A very long outlet name', code: 'MAIN'),
    persona: base.persona,
    permissions: base.permissions,
    outlets: base.outlets,
    role: base.role,
  );
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(path: '/settings', builder: (_, __) => const Scaffold(body: Text('SETTINGS HOME'))),
      GoRoute(
        path: location,
        builder: (_, __) => Scaffold(
          body: Column(children: [
            AppTopBar(
              session: session,
              narrow: true,
              visible: navItems,
              location: location,
              section: sectionById(sectionIdForPath(location) ?? ''),
            ),
          ]),
        ),
      ),
    ],
  );
  await tester.pumpWidget(moTestApp(
    router: router,
    session: session,
    overrides: [
      themeModeProvider.overrideWith((ref) => ThemeModeController(_FakeModeStore())),
      notificationsRepositoryProvider.overrideWithValue(_FakeNotifications()),
    ],
  ));
  await tester.pumpAndSettle();
}

void main() {
  final back = find.byKey(const ValueKey('crumb-settings'));
  final switcher = find.byKey(const ValueKey('mo-switcher'));

  for (final width in [320.0, 360.0, 412.0, 600.0]) {
    testWidgets('settings page at $width px: back arrow clear of the outlet switcher', (tester) async {
      await _pump(tester, width, '/settings/floor');

      expect(tester.takeException(), isNull);
      expect(tester.getRect(back).right, lessThanOrEqualTo(tester.getRect(switcher).left));
      expect(find.byTooltip('Search pages'), width >= 520 ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('the back arrow opens Settings home', (tester) async {
    await _pump(tester, 360, '/settings/floor');
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('SETTINGS HOME'), findsOneWidget);
  });
}
