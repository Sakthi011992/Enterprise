import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../auth/session_controller.dart';
import '../providers.dart';
import '../storage/session_store.dart';
import 'nav_registry.dart';

/// One work section in the rail (tablet, web) or bottom bar (phone). Its pages
/// show as a tab row at the top of the content while you are inside it.
///
/// See agents/designer/designs/navigation/HANDOFF.md.
class NavSection {
  const NavSection({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.pageIds,
    String? shortLabel,
  }) : shortLabel = shortLabel ?? label;

  final String id;
  final String label;

  /// Label in the rail and the phone bottom bar.
  final String shortLabel;
  final IconData icon;
  final IconData selectedIcon;

  /// Nav item ids in tab order.
  final List<String> pageIds;
}

const settingsSectionId = 'settings';
const assistantSectionId = 'assistant';
const settingsHomeRoute = '/settings';

/// The seven work sections, in rail order.
const navSections = <NavSection>[
  NavSection(
    id: 'home',
    label: 'Home',
    icon: Icons.space_dashboard_outlined,
    selectedIcon: Icons.space_dashboard,
    pageIds: ['dashboard', 'ho'],
  ),
  NavSection(
    id: 'sell',
    label: 'Sell',
    icon: Icons.point_of_sale_outlined,
    selectedIcon: Icons.point_of_sale,
    pageIds: ['pos', 'floor', 'orders', 'bar-tabs', 'guest-orders', 'online'],
  ),
  NavSection(
    id: 'kitchen',
    label: 'Kitchen',
    icon: Icons.soup_kitchen_outlined,
    selectedIcon: Icons.soup_kitchen,
    pageIds: ['kds', 'ready'],
  ),
  NavSection(
    id: 'guests',
    label: 'Guests',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups,
    pageIds: ['customers', 'queue'],
  ),
  NavSection(
    id: 'stock',
    label: 'Menu & stock',
    shortLabel: 'Stock',
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
    pageIds: ['menu', 'availability', 'online-menu', 'inventory', 'stock-count', 'procurement', 'supply'],
  ),
  NavSection(
    id: 'money',
    label: 'Money',
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet,
    pageIds: ['accounting', 'day-close', 'online-settlements', 'franchise'],
  ),
  NavSection(
    id: 'team',
    label: 'Team',
    icon: Icons.badge_outlined,
    selectedIcon: Icons.badge,
    pageIds: ['staff', 'my-shifts'],
  ),
];

/// Settings sits at the bottom of the rail and opens Settings home.
const settingsSection = NavSection(
  id: settingsSectionId,
  label: 'Settings',
  icon: Icons.settings_outlined,
  selectedIcon: Icons.settings,
  pageIds: [],
);

NavSection? sectionById(String id) {
  if (id == settingsSectionId) return settingsSection;
  for (final s in navSections) {
    if (s.id == id) return s;
  }
  return null;
}

/// One card on Settings home.
class SettingsArea {
  const SettingsArea({required this.id, required this.label, required this.icon, required this.pageIds});

  final String id;
  final String label;
  final IconData icon;

  /// Nav item ids in row order.
  final List<String> pageIds;
}

const settingsAreas = <SettingsArea>[
  SettingsArea(
    id: 'venue',
    label: 'Venue',
    icon: Icons.storefront_outlined,
    pageIds: ['outlets', 'floor-setup', 'devices', 'hardware', 'kiosk'],
  ),
  SettingsArea(
    id: 'tax',
    label: 'Tax & accounts',
    icon: Icons.percent,
    pageIds: ['tax', 'accounting-settings'],
  ),
  SettingsArea(
    id: 'look',
    label: 'Look & language',
    icon: Icons.palette_outlined,
    pageIds: ['appearance', 'branding', 'localisation', 'general'],
  ),
  SettingsArea(
    id: 'guests',
    label: 'Guests & channels',
    icon: Icons.groups_outlined,
    pageIds: ['queue-settings', 'reservation-settings', 'online-settings'],
  ),
  SettingsArea(
    id: 'people',
    label: 'People & access',
    icon: Icons.admin_panel_settings_outlined,
    pageIds: ['users', 'personas', 'hr-settings'],
  ),
  SettingsArea(
    id: 'plan',
    label: 'Plan & support',
    icon: Icons.workspace_premium_outlined,
    pageIds: ['subscription', 'monitoring'],
  ),
];

bool isOnRoute(String location, String route) => location == route || location.startsWith('$route/');

/// Section id for [location]: a rail section, `settings` or `assistant`, or
/// null for pages outside the nav.
String? sectionIdForPath(String location) {
  if (isOnRoute(location, settingsHomeRoute)) {
    // Pages under /settings, and the few settings pages with other routes.
    return settingsSectionId;
  }
  return navItemForPath(location)?.section;
}

/// The pages of [section] that are in [visible], in tab order.
List<NavItem> sectionPages(NavSection section, List<NavItem> visible) {
  final byId = {for (final i in visible) i.id: i};
  return [
    for (final id in section.pageIds)
      if (byId[id] != null) byId[id]!,
  ];
}

/// One rail or bottom-bar entry: a section with the pages the user can see.
class SectionEntry {
  const SectionEntry({required this.section, required this.pages, this.locked = false});

  final NavSection section;
  final List<NavItem> pages;

  /// Every page is an add-on outside the plan: show one locked item.
  final bool locked;
}

/// Sections the user can see, in rail order, followed by Settings when any
/// setting is visible. A section with no visible pages is left out.
///
/// [lockedIds] are pages outside the plan (admins see them with an Add-on
/// chip). Head office shows only with the multi-outlet module, so a locked
/// `ho` is dropped instead of shown locked.
List<SectionEntry> visibleSections(List<NavItem> visible, {Set<String> lockedIds = const {}}) {
  final shown = [
    for (final i in visible)
      if (!(i.id == 'ho' && lockedIds.contains('ho'))) i,
  ];
  final entries = <SectionEntry>[];
  for (final section in navSections) {
    final pages = sectionPages(section, shown);
    if (pages.isEmpty) continue;
    final locked = pages.every((p) => lockedIds.contains(p.id));
    entries.add(SectionEntry(section: section, pages: pages, locked: locked));
  }
  final settings = settingsPages(shown);
  if (settings.isNotEmpty) {
    entries.add(SectionEntry(section: settingsSection, pages: settings));
  }
  return entries;
}

/// Every visible settings page, in Settings home order.
List<NavItem> settingsPages(List<NavItem> visible) {
  final byId = {for (final i in visible) i.id: i};
  return [
    for (final area in settingsAreas)
      for (final id in area.pageIds)
        if (byId[id] != null) byId[id]!,
  ];
}

/// Where a tap on [entry] goes: the last page used in it this session if still
/// visible, else its first unlocked page, else its first page.
String sectionLandingRoute(SectionEntry entry, {String? lastRoute, Set<String> lockedIds = const {}}) {
  if (entry.section.id == settingsSectionId) return settingsHomeRoute;
  if (lastRoute != null && entry.pages.any((p) => isOnRoute(lastRoute, p.route))) return lastRoute;
  for (final p in entry.pages) {
    if (!lockedIds.contains(p.id)) return p.route;
  }
  return entry.pages.first.route;
}

// --- Phone bottom bar ------------------------------------------------------

/// The four sections each persona gets in the phone bottom bar. Sections the
/// persona can't see are skipped and the gap is filled in rail order.
const personaBottomSections = <String, List<String>>{
  'admin': ['home', 'sell', 'stock', 'money'],
  'manager': ['home', 'sell', 'kitchen', 'stock'],
  'cashier': ['sell', 'money', 'guests', 'team'],
  'bartender': ['sell', 'stock', 'kitchen', 'team'],
  'captain': ['sell', 'kitchen', 'guests', 'team'],
  'waiter': ['sell', 'kitchen', 'guests', 'team'],
  'chef': ['kitchen', 'stock', 'sell', 'team'],
  'storekeeper': ['stock', 'money', 'kitchen', 'team'],
  'accountant': ['money', 'stock', 'guests', 'team'],
  'hr': ['team', 'money', 'home', 'settings'],
};

const bottomBarSections = 4;

/// The sections in the phone bottom bar for [session], before "More".
List<SectionEntry> bottomBarEntries(Session? session, List<SectionEntry> entries) {
  final byId = {for (final e in entries) e.section.id: e};
  final picked = <SectionEntry>[
    for (final id in personaBottomSections[session?.persona.key] ?? const <String>[])
      if (byId[id] != null && !byId[id]!.locked) byId[id]!,
  ];
  for (final e in entries) {
    if (picked.length >= bottomBarSections) break;
    if (!e.locked && e.section.id != settingsSectionId && !picked.contains(e)) picked.add(e);
  }
  return picked.take(bottomBarSections).toList();
}

// --- Phone page tabs ("3 + N more") ----------------------------------------

/// Sections with this many pages or fewer show every tab on a phone.
const phoneTabsShowAll = 4;

/// Tabs shown before "N more" when a section has more pages.
const phoneTabSlots = 3;

/// Default first three tabs per persona, for sections with more than four
/// pages. Pages the persona can't open are skipped and filled in tab order.
const personaDefaultTabs = <String, Map<String, List<String>>>{
  'admin': {
    'sell': ['pos', 'floor', 'orders'],
    'stock': ['menu', 'inventory', 'stock-count'],
  },
  'manager': {
    'sell': ['pos', 'floor', 'orders'],
    'stock': ['menu', 'inventory', 'stock-count'],
  },
  'cashier': {
    'sell': ['pos', 'orders', 'bar-tabs'],
    'stock': ['availability', 'menu', 'inventory'],
  },
  'bartender': {
    'sell': ['bar-tabs', 'pos', 'orders'],
    'stock': ['availability', 'stock-count', 'inventory'],
  },
  'captain': {
    'sell': ['floor', 'pos', 'guest-orders'],
    'stock': ['availability', 'menu', 'inventory'],
  },
  'waiter': {
    'sell': ['floor', 'pos', 'guest-orders'],
    'stock': ['availability', 'menu', 'inventory'],
  },
  'chef': {
    'sell': ['pos', 'orders', 'floor'],
    'stock': ['availability', 'stock-count', 'inventory'],
  },
  'storekeeper': {
    'sell': ['orders', 'pos', 'floor'],
    'stock': ['stock-count', 'inventory', 'procurement'],
  },
  'accountant': {
    'sell': ['orders', 'online', 'pos'],
    'stock': ['procurement', 'inventory', 'online-menu'],
  },
};

/// The phone tab row for one section.
class PhoneTabs {
  const PhoneTabs({required this.tabs, required this.hidden, this.swapped});

  /// Tabs shown in the row, in order (at most four).
  final List<NavItem> tabs;

  /// Pages behind "N more" (empty when every page shows).
  final List<NavItem> hidden;

  /// When the current page was hidden and took the 3rd slot: the page it
  /// pushed into "N more".
  final NavItem? swapped;
}

/// The user's three tabs for [pages]: their pins if they set any, else the
/// persona defaults, filled in tab order.
List<NavItem> chosenTabs({
  required String sectionId,
  required List<NavItem> pages,
  required String? persona,
  List<String> pins = const [],
}) {
  final byId = {for (final p in pages) p.id: p};
  final wanted = pins.isNotEmpty ? pins : (personaDefaultTabs[persona]?[sectionId] ?? const <String>[]);
  final chosen = <NavItem>[
    for (final id in wanted)
      if (byId[id] != null) byId[id]!,
  ];
  for (final p in pages) {
    if (chosen.length >= phoneTabSlots) break;
    if (!chosen.contains(p)) chosen.add(p);
  }
  return chosen.take(phoneTabSlots).toList();
}

/// Applies the phone rules: four pages or fewer all show; five or more show
/// three tabs and "N more", and the page you are on takes the 3rd slot while
/// you are on it.
PhoneTabs phoneTabs({
  required String sectionId,
  required List<NavItem> pages,
  required String location,
  required String? persona,
  List<String> pins = const [],
}) {
  if (pages.length <= phoneTabsShowAll) return PhoneTabs(tabs: pages, hidden: const []);
  final chosen = chosenTabs(sectionId: sectionId, pages: pages, persona: persona, pins: pins);
  NavItem? current;
  for (final p in pages) {
    if (isOnRoute(location, p.route) && (current == null || p.route.length > current.route.length)) current = p;
  }
  NavItem? swapped;
  var tabs = chosen;
  if (current != null && !chosen.contains(current)) {
    swapped = chosen.last;
    tabs = [...chosen.take(phoneTabSlots - 1), current];
  }
  // Hidden pages keep tab order.
  final hidden = [
    for (final p in pages)
      if (!tabs.contains(p)) p,
  ];
  return PhoneTabs(tabs: tabs, hidden: hidden, swapped: swapped);
}

// --- State ------------------------------------------------------------------

/// "Choose my 3 tabs" pins: section id to page ids, per signed-in user.
class SectionTabPinsController extends StateNotifier<Map<String, List<String>>> {
  SectionTabPinsController(this._store, this._userId)
      : super(_userId == null ? const {} : _store.sectionTabPins(_userId));

  final SessionStore _store;
  final String? _userId;

  void setPins(String sectionId, List<String> ids) {
    final next = {...state};
    if (ids.isEmpty) {
      next.remove(sectionId);
    } else {
      next[sectionId] = ids.take(phoneTabSlots).toList();
    }
    state = next;
    final user = _userId;
    if (user != null) _store.setSectionTabPins(user, next);
  }
}

final sectionTabPinsProvider =
    StateNotifierProvider<SectionTabPinsController, Map<String, List<String>>>((ref) {
  final userId = ref.watch(sessionProvider.select((s) => s.session?.user.id));
  return SectionTabPinsController(ref.watch(sessionStoreProvider), userId);
});

/// Last page opened in each section this session, so a section tap returns
/// you where you were.
final lastSectionRouteProvider = StateProvider<Map<String, String>>((ref) => const {});
