import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/entitlements/feature_nav.dart';
import 'package:pos_billing/core/entitlements/subscription_banner.dart' show entitledNavProvider;
import 'package:pos_billing/core/shell/nav_registry.dart';
import 'package:pos_billing/core/shell/nav_sections.dart';
import 'package:pos_billing/features/settings/presentation/settings_home_screen.dart';

import '../ui/test_harness.dart';

NavItem byId(String id) => navItems.firstWhere((i) => i.id == id);
List<NavItem> pages(List<String> ids) => [for (final id in ids) byId(id)];
List<String> ids(Iterable<NavItem> items) => [for (final i in items) i.id];

Session personaSession(String persona) => Session(
      user: const SessionUser(id: 'u', username: 'tester', displayName: 'Tester'),
      tenant: const NamedRef(id: 't', name: 'Default venue'),
      outlet: const OutletRef(id: 'o', name: 'Main outlet', code: 'MAIN'),
      persona: PersonaRef(id: 'p', key: persona, name: persona, homeRoute: '/pos'),
      permissions: const {},
      outlets: const [],
      role: 'USER',
    );

final sellPages = pages(['pos', 'floor', 'orders', 'bar-tabs', 'guest-orders', 'online']);
final stockPages = pages(['menu', 'availability', 'online-menu', 'inventory', 'stock-count', 'procurement', 'supply']);

void main() {
  group('Sections', () {
    test('every nav page is in exactly one section, settings card, or the top bar', () {
      final placed = <String>[
        for (final s in navSections) ...s.pageIds,
        for (final a in settingsAreas) ...a.pageIds,
        'ai',
      ];
      expect(placed.toSet().length, placed.length, reason: 'a page is listed twice');
      expect(placed.toSet(), navItems.map((i) => i.id).toSet());
      for (final item in navItems) {
        if (item.section == settingsSectionId) {
          expect(settingsAreas.firstWhere((a) => a.id == item.area).pageIds, contains(item.id), reason: item.id);
        } else if (item.section != assistantSectionId) {
          expect(sectionById(item.section)!.pageIds, contains(item.id), reason: item.id);
        }
      }
    });

    test('seven work sections, and 19 settings in 6 cards', () {
      expect(navSections.map((s) => s.label), ['Home', 'Sell', 'Kitchen', 'Guests', 'Menu & stock', 'Money', 'Team']);
      expect(settingsAreas.length, 6);
      expect(settingsAreas.expand((a) => a.pageIds).length, 19);
    });

    test('label renames: QR orders and Purchasing (routes unchanged)', () {
      expect(byId('guest-orders').label, 'QR orders');
      expect(byId('guest-orders').route, '/service/guest-orders');
      expect(byId('procurement').label, 'Purchasing');
      expect(byId('procurement').route, '/procurement');
    });

    test('a section with no visible pages is hidden; Settings comes last', () {
      final entries = visibleSections(pages(['pos', 'orders', 'kds', 'tax']));
      expect(entries.map((e) => e.section.id), ['sell', 'kitchen', 'settings']);
      expect(ids(entries.first.pages), ['pos', 'orders']);
    });

    test('a section whose pages are all locked shows as one locked item', () {
      final entries = visibleSections(pages(['pos', 'kds', 'ready']), lockedIds: {'kds', 'ready'});
      expect(entries.firstWhere((e) => e.section.id == 'kitchen').locked, isTrue);
      expect(entries.firstWhere((e) => e.section.id == 'sell').locked, isFalse);
    });

    test('Head office shows only with the multi-outlet module', () {
      final locked = visibleSections(pages(['dashboard', 'ho']), lockedIds: {'ho'});
      expect(ids(locked.first.pages), ['dashboard']);
      final owned = visibleSections(pages(['dashboard', 'ho']));
      expect(ids(owned.first.pages), ['dashboard', 'ho']);
    });

    test('section for a path, including settings pages and sub-pages', () {
      expect(sectionIdForPath('/pos/abc/pay'), 'sell');
      expect(sectionIdForPath('/menu/availability'), 'stock');
      expect(sectionIdForPath('/procurement/po/1'), 'stock');
      expect(sectionIdForPath('/settings'), 'settings');
      expect(sectionIdForPath('/settings/tax'), 'settings');
      expect(sectionIdForPath('/settings/guest-ordering'), 'settings');
      expect(sectionIdForPath('/users'), 'settings');
      expect(sectionIdForPath('/ai'), 'assistant');
      expect(sectionIdForPath('/nowhere'), isNull);
    });

    test('a section tap returns to the last page used in it, else its first unlocked page', () {
      final entry = visibleSections(sellPages).first;
      expect(sectionLandingRoute(entry), '/pos');
      expect(sectionLandingRoute(entry, lastRoute: '/tabs'), '/tabs');
      expect(sectionLandingRoute(entry, lastRoute: '/kds'), '/pos');
      final kitchen = visibleSections(pages(['kds', 'ready'])).first;
      expect(sectionLandingRoute(kitchen, lockedIds: {'kds'}), '/service/ready');
      final settings = visibleSections(pages(['tax'])).first;
      expect(sectionLandingRoute(settings), '/settings');
    });
  });

  group('Phone bottom bar', () {
    test('4 sections per role, skipping what the role cannot see', () {
      final all = visibleSections(navItems.where((i) => i.section != assistantSectionId).toList());
      String bar(String persona) =>
          bottomBarEntries(personaSession(persona), all).map((e) => e.section.id).join(',');
      expect(bar('admin'), 'home,sell,stock,money');
      expect(bar('manager'), 'home,sell,kitchen,stock');
      expect(bar('chef'), 'kitchen,stock,sell,team');
      expect(bar('hr'), 'team,money,home,settings');
      final noHome = visibleSections(pages(['pos', 'kds', 'menu', 'accounting', 'staff']));
      expect(bottomBarEntries(personaSession('admin'), noHome).map((e) => e.section.id),
          ['sell', 'stock', 'money', 'kitchen']);
    });
  });

  group('Phone page tabs', () {
    test('4 pages or fewer all show, with no "more"', () {
      final t = phoneTabs(
          sectionId: 'money',
          pages: pages(['accounting', 'day-close', 'online-settlements', 'franchise']),
          location: '/accounting',
          persona: 'admin');
      expect(ids(t.tabs), ['accounting', 'day-close', 'online-settlements', 'franchise']);
      expect(t.hidden, isEmpty);
    });

    test('5 or more show the persona\'s 3 and the rest behind "N more"', () {
      final t = phoneTabs(sectionId: 'sell', pages: sellPages, location: '/pos', persona: 'manager');
      expect(ids(t.tabs), ['pos', 'floor', 'orders']);
      expect(ids(t.hidden), ['bar-tabs', 'guest-orders', 'online']);
      expect(t.swapped, isNull);
      final bar = phoneTabs(sectionId: 'stock', pages: stockPages, location: '/inventory', persona: 'bartender');
      expect(ids(bar.tabs), ['availability', 'stock-count', 'inventory']);
      expect(bar.hidden.length, 4);
    });

    test('an opened hidden page takes the 3rd tab while you are on it', () {
      final t = phoneTabs(sectionId: 'stock', pages: stockPages, location: '/procurement/po/9', persona: 'admin');
      expect(ids(t.tabs), ['menu', 'inventory', 'procurement']);
      expect(t.swapped?.id, 'stock-count');
      expect(ids(t.hidden), ['availability', 'online-menu', 'stock-count', 'supply']);
    });

    test('the longest matching route wins (Availability is under /menu)', () {
      final t = phoneTabs(sectionId: 'stock', pages: stockPages, location: '/menu/availability', persona: 'admin');
      expect(t.tabs.last.id, 'availability');
    });

    test('pins win over persona defaults; pages the role cannot open are skipped', () {
      final pinned = chosenTabs(sectionId: 'sell', pages: sellPages, persona: 'admin', pins: ['online', 'bar-tabs', 'pos']);
      expect(ids(pinned), ['online', 'bar-tabs', 'pos']);
      final noFloor = chosenTabs(
          sectionId: 'sell', pages: [for (final p in sellPages) if (p.id != 'floor') p], persona: 'captain');
      expect(ids(noFloor), ['pos', 'guest-orders', 'orders']);
      final unknown = chosenTabs(sectionId: 'sell', pages: sellPages, persona: 'nobody');
      expect(ids(unknown), ['pos', 'floor', 'orders']);
    });
  });

  group('Settings home', () {
    test('search matches labels and keywords', () {
      final tax = settingsAreas.firstWhere((a) => a.id == 'tax');
      final venue = settingsAreas.firstWhere((a) => a.id == 'venue');
      final look = settingsAreas.firstWhere((a) => a.id == 'look');
      expect(ids(settingsRowsFor(tax, navItems, 'GST')), ['tax']);
      expect(ids(settingsRowsFor(venue, navItems, 'printer')), ['hardware']);
      expect(ids(settingsRowsFor(look, navItems, 'logo')), ['branding']);
      expect(settingsRowsFor(venue, navItems, 'logo'), isEmpty);
    });

    Widget home(List<NavItem> items) => ProviderScope(
          overrides: [entitledNavProvider.overrideWithValue(NavEntitlementView(items: items))],
          child: testApp(child: const SettingsHomeScreen()),
        );

    testWidgets('shows only cards with allowed rows', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(home(pages(['tax', 'accounting-settings', 'users'])));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-card-tax')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-card-people')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-card-venue')), findsNothing);
      expect(find.text('3 settings in 2 areas · search finds any setting'), findsOneWidget);
    });

    testWidgets('a search with no match shows the empty state', (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(home(pages(['tax', 'hardware'])));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'printer');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('setting-hardware')), findsOneWidget);
      expect(find.byKey(const ValueKey('setting-tax')), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No setting called "zzz"'), findsOneWidget);
    });
  });
}
