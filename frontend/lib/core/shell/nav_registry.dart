import 'package:flutter/material.dart';

import '../auth/permission_keys.dart';
import '../auth/session.dart';

/// One entry in the side nav, command palette and route guard.
class NavItem {
  const NavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.route,
    required this.group,
    required this.permission,
    this.min = AccessLevel.view,
    this.placeholder = false,
    this.alsoPermissions = const [],
  });

  final String id;
  final String label;
  final IconData icon;
  final String route;
  final String group;
  final String permission;
  final AccessLevel min;
  final bool placeholder;

  /// Phase 6: further permission keys that also open this item, each at [min].
  /// "Customers & bookings" shows for `crm.customers` or `reservations`.
  final List<String> alsoPermissions;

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

/// Nav groups in display order. "Pinned" is built at runtime from pinned ids.
const navGroups = <String>[
  'Sales',
  'Menu & stock',
  'Guests & displays',
  'People & money',
  'Settings',
];

const navItems = <NavItem>[
  NavItem(
    id: 'dashboard',
    label: 'Dashboard',
    icon: Icons.dashboard_outlined,
    route: '/dashboard',
    group: 'Sales',
    permission: Perm.reportsView,
    min: AccessLevel.limited,
  ),
  NavItem(
    id: 'pos',
    label: 'POS billing',
    icon: Icons.point_of_sale,
    route: '/pos',
    group: 'Sales',
    permission: Perm.salesOrdersTake,
    min: AccessLevel.edit,
  ),
  NavItem(
    id: 'orders',
    label: 'Orders',
    icon: Icons.receipt_long_outlined,
    route: '/orders',
    group: 'Sales',
    permission: Perm.salesOrdersTake,
  ),
  NavItem(
    id: 'guest-orders',
    label: 'Guest orders',
    icon: Icons.qr_code_2,
    route: '/service/guest-orders',
    group: 'Sales',
    permission: Perm.guestsOrdersConfirm,
  ),
  NavItem(
    id: 'floor',
    label: 'Floor plan',
    icon: Icons.table_restaurant_outlined,
    route: '/floor',
    group: 'Sales',
    permission: Perm.salesOrdersTake,
  ),
  NavItem(
    id: 'bar-tabs',
    label: 'Bar tabs',
    icon: Icons.local_bar_outlined,
    route: '/tabs',
    group: 'Sales',
    permission: Perm.salesTabOpen,
  ),
  NavItem(
    id: 'kds',
    label: 'Kitchen display',
    icon: Icons.soup_kitchen_outlined,
    route: '/kds',
    group: 'Sales',
    permission: Perm.kdsBump,
  ),
  NavItem(
    id: 'ready',
    label: 'Ready to serve',
    icon: Icons.room_service_outlined,
    route: '/service/ready',
    group: 'Sales',
    permission: Perm.kdsBump,
  ),
  NavItem(
    id: 'day-close',
    label: 'Day close',
    icon: Icons.event_available_outlined,
    route: '/reports/day-close',
    group: 'Sales',
    permission: Perm.reportsView,
    min: AccessLevel.limited,
  ),
  // Phase 5 (Q-D): walk-in queue, shown under Guests & displays.
  NavItem(
    id: 'queue',
    label: 'Walk-in queue',
    icon: Icons.groups_2_outlined,
    route: '/queue',
    group: 'Guests & displays',
    permission: Perm.guestsQueue,
  ),
  // Phase 6 (R-D): customers, loyalty and bookings in one screen.
  NavItem(
    id: 'customers',
    label: 'Customers & bookings',
    icon: Icons.contacts_outlined,
    route: '/customers',
    group: 'Guests & displays',
    permission: Perm.crmCustomers,
    alsoPermissions: [Perm.reservations],
  ),
  NavItem(
    id: 'menu',
    label: 'Menu & products',
    icon: Icons.inventory_2_outlined,
    route: '/menu',
    group: 'Menu & stock',
    permission: Perm.menuEdit,
  ),
  NavItem(
    id: 'availability',
    label: 'Availability',
    icon: Icons.toggle_on_outlined,
    route: '/menu/availability',
    group: 'Menu & stock',
    permission: Perm.menuMark86,
    min: AccessLevel.edit,
  ),
  NavItem(
    id: 'stock-count',
    label: 'Stock count',
    icon: Icons.fact_check_outlined,
    route: '/stock-count',
    group: 'Menu & stock',
    permission: Perm.stockCount,
    min: AccessLevel.edit,
  ),
  NavItem(
    id: 'inventory',
    label: 'Inventory',
    icon: Icons.warehouse_outlined,
    route: '/inventory',
    group: 'Menu & stock',
    permission: Perm.stockCount,
  ),
  NavItem(
    id: 'procurement',
    label: 'Procurement',
    icon: Icons.local_shipping_outlined,
    route: '/procurement',
    group: 'Menu & stock',
    permission: Perm.stockPurchaseOrders,
  ),
  // phase 9 M-F: Supply (requests, incoming, dispatch board, production) and
  // Franchise (royalty statements, receipts, statement of account).
  NavItem(
    id: 'supply',
    label: 'Supply',
    icon: Icons.hub_outlined,
    route: '/supply',
    group: 'Menu & stock',
    permission: Perm.supplyIndent,
    alsoPermissions: [Perm.supplyDispatch, Perm.supplyProduction],
  ),
  NavItem(
    id: 'franchise',
    label: 'Franchise',
    icon: Icons.handshake_outlined,
    route: '/franchise',
    group: 'People & money',
    permission: Perm.franchiseManage,
  ),
  // end phase 9 M-F
  // phase 10 N-F: online channels (orders board, channel menu, settlements) and their settings.
  NavItem(
    id: 'online',
    label: 'Online orders',
    icon: Icons.delivery_dining_outlined,
    route: '/online',
    group: 'Sales',
    permission: Perm.onlineOrders,
  ),
  NavItem(
    id: 'online-menu',
    label: 'Channel menu',
    icon: Icons.storefront_outlined,
    route: '/online/menu',
    group: 'Menu & stock',
    permission: Perm.onlineManage,
  ),
  NavItem(
    id: 'online-settlements',
    label: 'Settlements',
    icon: Icons.payments_outlined,
    route: '/online/settlements',
    group: 'People & money',
    permission: Perm.onlineSettlements,
  ),
  NavItem(
    id: 'online-settings',
    label: 'Online channels',
    icon: Icons.delivery_dining_outlined,
    route: '/settings/online',
    group: 'Settings',
    permission: Perm.onlineManage,
  ),
  // end phase 10 N-F
  NavItem(
    id: 'my-shifts',
    label: 'My shifts',
    icon: Icons.schedule_outlined,
    route: '/my-shifts',
    group: 'People & money',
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
    group: 'People & money',
    permission: Perm.adminUsers,
  ),
  NavItem(
    id: 'personas',
    label: 'Personas & permissions',
    icon: Icons.admin_panel_settings_outlined,
    route: '/settings/personas',
    group: 'People & money',
    permission: Perm.adminUsers,
  ),
  // Phase 7 (A-E): accounting and day close. Opens with accounting.view or
  // reports.view (the X/Z key).
  NavItem(
    id: 'accounting',
    label: 'Accounting',
    icon: Icons.account_balance_outlined,
    route: '/accounting',
    group: 'People & money',
    permission: Perm.accountingView,
    alsoPermissions: [Perm.reportsView],
  ),
  // Phase 8 (H-D): Staff & shifts. Opens with any hr.* key at VIEW.
  NavItem(
    id: 'staff',
    label: 'Staff & shifts',
    icon: Icons.groups_outlined,
    route: '/staff',
    group: 'People & money',
    permission: Perm.hrRoster,
    alsoPermissions: [Perm.hrAttendance, Perm.hrLeave, Perm.hrTips, Perm.hrPayroll],
  ),
  NavItem(
    id: 'outlets',
    label: 'Outlets',
    icon: Icons.storefront_outlined,
    route: '/settings/outlets',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'devices',
    label: 'Devices',
    icon: Icons.tablet_mac_outlined,
    route: '/settings/devices',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'tax',
    label: 'Tax',
    icon: Icons.percent,
    route: '/settings/tax',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'appearance',
    label: 'Appearance',
    icon: Icons.palette_outlined,
    route: '/settings/appearance',
    group: 'Settings',
    permission: Perm.adminThemes,
  ),
  NavItem(
    id: 'general',
    label: 'General settings',
    icon: Icons.settings_outlined,
    route: '/settings/general',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'branding',
    label: 'Branding & logos',
    icon: Icons.brush_outlined,
    route: '/settings/branding',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'localisation',
    label: 'Localisation',
    icon: Icons.translate,
    route: '/settings/localisation',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'hardware',
    label: 'Hardware',
    icon: Icons.print_outlined,
    route: '/settings/hardware',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'floor-setup',
    label: 'Floor setup',
    icon: Icons.dashboard_customize_outlined,
    route: '/settings/floor',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'kiosk',
    label: 'Kiosk',
    icon: Icons.tv_outlined,
    route: '/settings/kiosk',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  NavItem(
    id: 'queue-settings',
    label: 'Queue settings',
    icon: Icons.groups_2_outlined,
    route: '/settings/queue',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  // Phase 6 (R-E): reservation rules and opening hours.
  NavItem(
    id: 'reservation-settings',
    label: 'Reservation settings',
    icon: Icons.event_seat_outlined,
    route: '/settings/reservations',
    group: 'Settings',
    permission: Perm.adminSettings,
  ),
  // Phase 7 (A-F): tax class to revenue account mapping, expense categories, Tally names.
  NavItem(
    id: 'accounting-settings',
    label: 'Accounting settings',
    icon: Icons.account_balance_outlined,
    route: '/settings/accounting',
    group: 'Settings',
    permission: Perm.accountingLedger,
  ),
  // Phase 8 (H-D): roles, leave types, attendance rules, tips split.
  NavItem(
    id: 'hr-settings',
    label: 'HR settings',
    icon: Icons.badge_outlined,
    route: '/settings/hr',
    group: 'Settings',
    permission: Perm.hrRoster,
  ),
  // phase 11 S-G: Settings -> Subscription & features, and Monitoring & support.
  NavItem(
    id: 'subscription',
    label: 'Subscription',
    icon: Icons.workspace_premium_outlined,
    route: '/settings/subscription',
    group: 'Settings',
    permission: Perm.subscriptionView,
  ),
  NavItem(
    id: 'monitoring',
    label: 'Monitoring',
    icon: Icons.monitor_heart_outlined,
    route: '/settings/monitoring',
    group: 'Settings',
    permission: Perm.supportManage,
  ),
  // end phase 11 S-G
  // phase 9 M-E: head office dashboard (ho.view).
  NavItem(
    id: 'ho',
    label: 'Head office',
    icon: Icons.domain_outlined,
    route: '/ho',
    group: 'Sales',
    permission: Perm.hoView,
  ),
  // phase 11 S-H: AI Assistant (`ai.use`; S-G maps the id `ai` to the feature `ai_assistant`).
  NavItem(
    id: 'ai',
    label: 'AI Assistant',
    icon: Icons.auto_awesome_outlined,
    route: '/ai',
    group: 'Settings',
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
