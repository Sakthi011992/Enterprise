import 'package:flutter/material.dart';

import '../auth/permission_keys.dart';
import '../auth/session.dart';

/// One page in the nav: a tab in its section, a row in the command palette
/// and the route guard's permission rule.
class NavItem {
  const NavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.route,
    required this.section,
    required this.permission,
    this.min = AccessLevel.view,
    this.placeholder = false,
    this.alsoPermissions = const [],
    this.shortLabel,
    this.area,
    this.keywords = '',
  });

  final String id;
  final String label;
  final IconData icon;
  final String route;

  /// Id of the [NavSection] this page belongs to (see `nav_sections.dart`):
  /// one of the rail sections, `settings`, or `assistant` (top bar only).
  final String section;
  final String permission;
  final AccessLevel min;
  final bool placeholder;

  /// Phase 6: further permission keys that also open this item, each at [min].
  /// "Customers & bookings" shows for `crm.customers` or `reservations`.
  final List<String> alsoPermissions;

  /// Label for the narrow phone tab row. Falls back to [label].
  final String? shortLabel;

  /// Settings only: the Settings home card the row sits on.
  final String? area;

  /// Extra words the Settings search and the command palette match
  /// (for example "gst" finds Tax).
  final String keywords;

  String get tabLabel => shortLabel ?? label;

  /// True when [session] holds [permission], or any of [alsoPermissions],
  /// at [min] or above.
  bool allows(Session? session) {
    if (session == null) return false;
    for (final key in [permission, ...alsoPermissions]) {
      if (session.levelOf(key).atLeast(min)) return true;
    }
    return false;
  }
}

const navItems = <NavItem>[
  NavItem(
    id: 'dashboard',
    label: 'Dashboard',
    icon: Icons.dashboard_outlined,
    route: '/dashboard',
    section: 'home',
    shortLabel: 'Dashboard',
    permission: Perm.reportsView,
    min: AccessLevel.limited,
  ),
  NavItem(
    id: 'pos',
    label: 'POS billing',
    icon: Icons.point_of_sale,
    route: '/pos',
    section: 'sell',
    shortLabel: 'POS',
    permission: Perm.salesOrdersTake,
    min: AccessLevel.edit,
  ),
  NavItem(
    id: 'orders',
    label: 'Orders',
    icon: Icons.receipt_long_outlined,
    route: '/orders',
    section: 'sell',
    shortLabel: 'Orders',
    permission: Perm.salesOrdersTake,
  ),
  NavItem(
    id: 'guest-orders',
    label: 'QR orders',
    icon: Icons.qr_code_2,
    route: '/service/guest-orders',
    section: 'sell',
    shortLabel: 'QR orders',
    permission: Perm.guestsOrdersConfirm,
  ),
  NavItem(
    id: 'floor',
    label: 'Floor plan',
    icon: Icons.table_restaurant_outlined,
    route: '/floor',
    section: 'sell',
    shortLabel: 'Floor',
    permission: Perm.salesOrdersTake,
  ),
  NavItem(
    id: 'bar-tabs',
    label: 'Bar tabs',
    icon: Icons.local_bar_outlined,
    route: '/tabs',
    section: 'sell',
    shortLabel: 'Bar tabs',
    permission: Perm.salesTabOpen,
  ),
  NavItem(
    id: 'kds',
    label: 'Kitchen display',
    icon: Icons.soup_kitchen_outlined,
    route: '/kds',
    section: 'kitchen',
    shortLabel: 'Kitchen',
    permission: Perm.kdsBump,
  ),
  NavItem(
    id: 'ready',
    label: 'Ready to serve',
    icon: Icons.room_service_outlined,
    route: '/service/ready',
    section: 'kitchen',
    shortLabel: 'Ready',
    permission: Perm.kdsBump,
  ),
  NavItem(
    id: 'day-close',
    label: 'Day close',
    icon: Icons.event_available_outlined,
    route: '/reports/day-close',
    section: 'money',
    shortLabel: 'Day close',
    permission: Perm.reportsView,
    min: AccessLevel.limited,
  ),
  // Phase 5 (Q-D): walk-in queue, shown under Guests & displays.
  NavItem(
    id: 'queue',
    label: 'Walk-in queue',
    icon: Icons.groups_2_outlined,
    route: '/queue',
    section: 'guests',
    shortLabel: 'Queue',
    permission: Perm.guestsQueue,
  ),
  // Phase 6 (R-D): customers, loyalty and bookings in one screen.
  NavItem(
    id: 'customers',
    label: 'Customers & bookings',
    icon: Icons.contacts_outlined,
    route: '/customers',
    section: 'guests',
    shortLabel: 'Customers',
    permission: Perm.crmCustomers,
    alsoPermissions: [Perm.reservations],
  ),
  NavItem(
    id: 'menu',
    label: 'Menu & products',
    icon: Icons.inventory_2_outlined,
    route: '/menu',
    section: 'stock',
    shortLabel: 'Menu',
    permission: Perm.menuEdit,
  ),
  NavItem(
    id: 'availability',
    label: 'Availability',
    icon: Icons.toggle_on_outlined,
    route: '/menu/availability',
    section: 'stock',
    shortLabel: 'Availability',
    permission: Perm.menuMark86,
    min: AccessLevel.edit,
  ),
  NavItem(
    id: 'stock-count',
    label: 'Stock count',
    icon: Icons.fact_check_outlined,
    route: '/stock-count',
    section: 'stock',
    shortLabel: 'Count',
    permission: Perm.stockCount,
    min: AccessLevel.edit,
  ),
  NavItem(
    id: 'inventory',
    label: 'Inventory',
    icon: Icons.warehouse_outlined,
    route: '/inventory',
    section: 'stock',
    shortLabel: 'Inventory',
    permission: Perm.stockCount,
  ),
  NavItem(
    id: 'procurement',
    label: 'Purchasing',
    icon: Icons.local_shipping_outlined,
    route: '/procurement',
    section: 'stock',
    shortLabel: 'Purchasing',
    permission: Perm.stockPurchaseOrders,
  ),
  // phase 9 M-F: Supply (requests, incoming, dispatch board, production) and
  // Franchise (royalty statements, receipts, statement of account).
  NavItem(
    id: 'supply',
    label: 'Supply',
    icon: Icons.hub_outlined,
    route: '/supply',
    section: 'stock',
    shortLabel: 'Supply',
    permission: Perm.supplyIndent,
    alsoPermissions: [Perm.supplyDispatch, Perm.supplyProduction],
  ),
  NavItem(
    id: 'franchise',
    label: 'Franchise',
    icon: Icons.handshake_outlined,
    route: '/franchise',
    section: 'money',
    shortLabel: 'Franchise',
    permission: Perm.franchiseManage,
  ),
  // end phase 9 M-F
  // phase 10 N-F: online channels (orders board, channel menu, settlements) and their settings.
  NavItem(
    id: 'online',
    label: 'Online orders',
    icon: Icons.delivery_dining_outlined,
    route: '/online',
    section: 'sell',
    shortLabel: 'Online',
    permission: Perm.onlineOrders,
  ),
  NavItem(
    id: 'online-menu',
    label: 'Channel menu',
    icon: Icons.storefront_outlined,
    route: '/online/menu',
    section: 'stock',
    shortLabel: 'Channel',
    permission: Perm.onlineManage,
  ),
  NavItem(
    id: 'online-settlements',
    label: 'Settlements',
    icon: Icons.payments_outlined,
    route: '/online/settlements',
    section: 'money',
    shortLabel: 'Settle',
    permission: Perm.onlineSettlements,
  ),
  NavItem(
    id: 'online-settings',
    label: 'Online channels',
    icon: Icons.delivery_dining_outlined,
    route: '/settings/online',
    section: 'settings',
    area: 'guests',
    keywords: 'swiggy zomato urbanpiper aggregator delivery',
    permission: Perm.onlineManage,
  ),
  // end phase 10 N-F
  NavItem(
    id: 'my-shifts',
    label: 'My shifts',
    icon: Icons.schedule_outlined,
    route: '/my-shifts',
    section: 'team',
    shortLabel: 'My shifts',
    // Phase 8 (H-E): the staff app is real now. The nav model can't say "has a
    // staff profile", so it stays on sales.orders.take; a user without a profile
    // sees an explanation on the page itself.
    permission: Perm.salesOrdersTake,
  ),
  NavItem(
    id: 'users',
    label: 'Users',
    icon: Icons.people_outline,
    route: '/users',
    section: 'settings',
    area: 'people',
    keywords: 'staff login password pin',
    permission: Perm.adminUsers,
  ),
  NavItem(
    id: 'personas',
    label: 'Personas & permissions',
    icon: Icons.admin_panel_settings_outlined,
    route: '/settings/personas',
    section: 'settings',
    area: 'people',
    keywords: 'roles permissions access',
    permission: Perm.adminUsers,
  ),
  // Phase 7 (A-E): accounting and day close. Opens with accounting.view or
  // reports.view (the X/Z key).
  NavItem(
    id: 'accounting',
    label: 'Accounting',
    icon: Icons.account_balance_outlined,
    route: '/accounting',
    section: 'money',
    shortLabel: 'Accounts',
    permission: Perm.accountingView,
    alsoPermissions: [Perm.reportsView],
  ),
  // Phase 8 (H-D): Staff & shifts. Opens with any hr.* key at VIEW.
  NavItem(
    id: 'staff',
    label: 'Staff & shifts',
    icon: Icons.groups_outlined,
    route: '/staff',
    section: 'team',
    shortLabel: 'Staff',
    permission: Perm.hrRoster,
    alsoPermissions: [Perm.hrAttendance, Perm.hrLeave, Perm.hrTips, Perm.hrPayroll],
  ),
  NavItem(
    id: 'outlets',
    label: 'Outlets',
    icon: Icons.storefront_outlined,
    route: '/settings/outlets',
    section: 'settings',
    area: 'venue',
    keywords: 'branch location address gstin',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'devices',
    label: 'Devices',
    icon: Icons.tablet_mac_outlined,
    route: '/settings/devices',
    section: 'settings',
    area: 'venue',
    keywords: 'tablet till kds device key',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'tax',
    label: 'Tax',
    icon: Icons.percent,
    route: '/settings/tax',
    section: 'settings',
    area: 'tax',
    keywords: 'gst vat cess hsn',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'appearance',
    label: 'Appearance',
    icon: Icons.palette_outlined,
    route: '/settings/appearance',
    section: 'settings',
    area: 'look',
    keywords: 'theme dark light colours glass',
    permission: Perm.adminThemes,
  ),
  NavItem(
    id: 'general',
    label: 'General settings',
    icon: Icons.settings_outlined,
    route: '/settings/general',
    section: 'settings',
    area: 'look',
    keywords: 'business day rounding',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'branding',
    label: 'Branding & logos',
    icon: Icons.brush_outlined,
    route: '/settings/branding',
    section: 'settings',
    area: 'look',
    keywords: 'logo brand colours',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'localisation',
    label: 'Localisation',
    icon: Icons.translate,
    route: '/settings/localisation',
    section: 'settings',
    area: 'look',
    keywords: 'language currency date format tamil hindi',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'hardware',
    label: 'Hardware & printers',
    icon: Icons.print_outlined,
    route: '/settings/hardware',
    section: 'settings',
    area: 'venue',
    keywords: 'printer kot receipt cash drawer scale',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'floor-setup',
    label: 'Floor setup',
    icon: Icons.dashboard_customize_outlined,
    route: '/settings/floor',
    section: 'settings',
    area: 'venue',
    keywords: 'tables areas sections',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'kiosk',
    label: 'Kiosk',
    icon: Icons.tv_outlined,
    route: '/settings/kiosk',
    section: 'settings',
    area: 'venue',
    keywords: 'self order screen',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'queue-settings',
    label: 'Queue settings',
    icon: Icons.groups_2_outlined,
    route: '/settings/queue',
    section: 'settings',
    area: 'guests',
    keywords: 'walk-in waitlist sms',
    permission: Perm.adminSettings,
  ),
  // Phase 6 (R-E): reservation rules and opening hours.
  NavItem(
    id: 'reservation-settings',
    label: 'Reservation settings',
    icon: Icons.event_seat_outlined,
    route: '/settings/reservations',
    section: 'settings',
    area: 'guests',
    keywords: 'booking opening hours deposit',
    permission: Perm.adminSettings,
  ),
  // Phase 7 (A-F): tax class to revenue account mapping, expense categories, Tally names.
  NavItem(
    id: 'accounting-settings',
    label: 'Accounting settings',
    icon: Icons.account_balance_outlined,
    route: '/settings/accounting',
    section: 'settings',
    area: 'tax',
    keywords: 'ledger tally expense revenue accounts',
    permission: Perm.accountingLedger,
  ),
  // Phase 8 (H-D): roles, leave types, attendance rules, tips split.
  NavItem(
    id: 'hr-settings',
    label: 'HR settings',
    icon: Icons.badge_outlined,
    route: '/settings/hr',
    section: 'settings',
    area: 'people',
    keywords: 'leave attendance tips payroll',
    permission: Perm.hrRoster,
  ),
  // phase 11 S-G: Settings -> Subscription & features, and Monitoring & support.
  NavItem(
    id: 'subscription',
    label: 'Subscription',
    icon: Icons.workspace_premium_outlined,
    route: '/settings/subscription',
    section: 'settings',
    area: 'plan',
    keywords: 'plan billing upgrade add-on features',
    permission: Perm.subscriptionView,
  ),
  NavItem(
    id: 'monitoring',
    label: 'Monitoring',
    icon: Icons.monitor_heart_outlined,
    route: '/settings/monitoring',
    section: 'settings',
    area: 'plan',
    keywords: 'support logs diagnostics health',
    permission: Perm.supportManage,
  ),
  // end phase 11 S-G
  // phase 9 M-E: head office dashboard (ho.view).
  NavItem(
    id: 'ho',
    label: 'Head office',
    icon: Icons.domain_outlined,
    route: '/ho',
    section: 'home',
    shortLabel: 'Head office',
    permission: Perm.hoView,
  ),
  // phase 11 S-H: AI Assistant (`ai.use`; S-G maps the id `ai` to the feature `ai_assistant`).
  NavItem(
    id: 'ai',
    label: 'AI Assistant',
    icon: Icons.auto_awesome_outlined,
    route: '/ai',
    section: 'assistant',
    permission: Perm.aiUse,
  ),
  // end phase 11 S-H
];

/// Nav items the session may see, in registry order.
List<NavItem> visibleNavItems(Session? session) {
  if (session == null) return const [];
  return [
    for (final item in navItems)
      if (item.allows(session)) item,
  ];
}

/// Longest nav route that equals [path] or is a parent of it, or null.
/// Used by the router to guard pages that have no nav entry of their own.
NavItem? navItemForPath(String path) {
  NavItem? best;
  for (final item in navItems) {
    final matches = path == item.route || path.startsWith('${item.route}/');
    if (matches && (best == null || item.route.length > best.route.length)) {
      best = item;
    }
  }
  return best;
}
