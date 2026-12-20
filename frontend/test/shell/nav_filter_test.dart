import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/shell/nav_registry.dart';
import 'package:pos_billing/core/shell/nav_sections.dart';

/// Builds a session whose permissions are the default matrix column (PLAN 1.2)
/// for one persona. Keys not listed are NONE.
Session sessionWith(Map<String, PermissionGrant> grants, {String role = 'USER'}) {
  return Session(
    user: const SessionUser(id: 'u', username: 'tester', displayName: 'Tester'),
    tenant: const NamedRef(id: 't', name: 'Default venue'),
    outlet: const OutletRef(id: 'o', name: 'Main outlet', code: 'MAIN'),
    persona: const PersonaRef(id: 'p', key: 'x', name: 'X', homeRoute: '/pos'),
    permissions: grants,
    outlets: const [],
    role: role,
  );
}

PermissionGrant g(AccessLevel level, [num? limit]) => PermissionGrant(level: level, limit: limit);

List<String> visibleIds(Map<String, PermissionGrant> grants, {String role = 'USER'}) =>
    [for (final i in visibleNavItems(sessionWith(grants, role: role))) i.id];

/// Bartender column from the catalog (backend/src/common/permissions/catalog.ts,
/// with kds.bump EDIT per PLAN 1.6).
Map<String, PermissionGrant> bartenderMatrix() => {
      Perm.salesOrdersTake: g(AccessLevel.edit),
      Perm.salesPaymentsTake: g(AccessLevel.edit),
      Perm.salesDiscountGive: g(AccessLevel.limited, 5),
      Perm.salesVoid: g(AccessLevel.request),
      Perm.salesTabOpen: g(AccessLevel.limited, 10000),
      Perm.menuEdit: g(AccessLevel.view),
      Perm.menuMark86: g(AccessLevel.edit),
      Perm.stockCount: g(AccessLevel.edit),
      Perm.guestsQueue: g(AccessLevel.view),
      Perm.crmCustomers: g(AccessLevel.view),
      Perm.reservations: g(AccessLevel.view),
      Perm.kdsBump: g(AccessLevel.edit),
    };

/// Chef column: menu view, 86 and count edit, POs request, kitchen display edit.
Map<String, PermissionGrant> chefMatrix() => {
      Perm.menuEdit: g(AccessLevel.view),
      Perm.menuMark86: g(AccessLevel.edit),
      Perm.stockCount: g(AccessLevel.edit),
      Perm.stockPurchaseOrders: g(AccessLevel.request),
      Perm.kdsBump: g(AccessLevel.edit),
    };

/// Storekeeper column: no kitchen display, reports limited (Phase 7 adds
/// accounting.view VIEW and accounting.payables VIEW).
Map<String, PermissionGrant> storekeeperMatrix() => {
      Perm.menuEdit: g(AccessLevel.view),
      Perm.menuMark86: g(AccessLevel.edit),
      Perm.stockCount: g(AccessLevel.edit),
      Perm.stockPurchaseOrders: g(AccessLevel.edit),
      Perm.reportsView: g(AccessLevel.limited),
      Perm.accountingView: g(AccessLevel.view),
      Perm.accountingPayables: g(AccessLevel.view),
    };

/// Cashier column (Phase 7): accounting.view VIEW, expenses and receivables
/// LIMITED, reports LIMITED.
Map<String, PermissionGrant> cashierAccountingMatrix() => {
      Perm.salesOrdersTake: g(AccessLevel.edit),
      Perm.salesPaymentsTake: g(AccessLevel.edit),
      Perm.reportsView: g(AccessLevel.limited),
      Perm.accountingView: g(AccessLevel.view),
      Perm.accountingExpenses: g(AccessLevel.limited),
      Perm.accountingReceivables: g(AccessLevel.limited),
    };

/// Accountant column (Phase 7): every accounting key EDIT, reports VIEW.
Map<String, PermissionGrant> accountantMatrix() => {
      Perm.accountingView: g(AccessLevel.edit),
      Perm.accountingExpenses: g(AccessLevel.edit),
      Perm.accountingPayables: g(AccessLevel.edit),
      Perm.accountingReceivables: g(AccessLevel.edit),
      Perm.accountingLedger: g(AccessLevel.edit),
      Perm.reportsView: g(AccessLevel.view),
      Perm.stockPurchaseOrders: g(AccessLevel.view),
      Perm.crmCustomers: g(AccessLevel.view),
    };

/// HR column (Phase 8): the five hr keys EDIT, users and accounting VIEW. No sales, reports or stock keys.
Map<String, PermissionGrant> hrMatrix() => {
      Perm.hrRoster: g(AccessLevel.edit),
      Perm.hrAttendance: g(AccessLevel.edit),
      Perm.hrLeave: g(AccessLevel.edit),
      Perm.hrTips: g(AccessLevel.edit),
      Perm.hrPayroll: g(AccessLevel.edit),
      Perm.adminUsers: g(AccessLevel.view),
      Perm.accountingView: g(AccessLevel.view),
    };

/// Waiter column: orders, menu view, kitchen display view.
Map<String, PermissionGrant> waiterMatrix() => {
      Perm.salesOrdersTake: g(AccessLevel.edit),
      Perm.salesVoid: g(AccessLevel.request),
      Perm.menuEdit: g(AccessLevel.view),
      Perm.guestsQueue: g(AccessLevel.view),
      Perm.crmCustomers: g(AccessLevel.view),
      Perm.reservations: g(AccessLevel.view),
      Perm.kdsBump: g(AccessLevel.view),
    };

/// Admin column from the default matrix: EDIT on every key.
Map<String, PermissionGrant> adminMatrix() => {
      for (final key in [
        Perm.salesOrdersTake,
        Perm.salesPaymentsTake,
        Perm.salesDiscountGive,
        Perm.salesVoid,
        Perm.salesTabOpen,
        Perm.menuEdit,
        Perm.menuMark86,
        Perm.stockCount,
        Perm.stockPurchaseOrders,
        Perm.guestsQueue,
        Perm.crmCustomers,
        Perm.crmLoyalty,
        Perm.reservations,
        Perm.displaysControl,
        Perm.guestsOrdersConfirm,
        Perm.accountingView,
        Perm.accountingExpenses,
        Perm.accountingPayables,
        Perm.accountingReceivables,
        Perm.accountingLedger,
        Perm.reportsView,
        Perm.adminUsers,
        Perm.adminSettings,
        Perm.adminThemes,
        Perm.kdsBump,
        // Phase 7 (A-F): Accounting settings.
        Perm.accountingLedger,
        // phase 9 M-F: Supply and Franchise.
        Perm.supplyIndent,
        Perm.supplyDispatch,
        Perm.supplyProduction,
        Perm.franchiseManage,
        // phase 11 S-G: Subscription and Monitoring.
        Perm.subscriptionView,
        Perm.supportManage,
        // Phase 8 (H-D): Staff & shifts and HR settings.
        Perm.hrRoster,
        Perm.hrAttendance,
        Perm.hrLeave,
        Perm.hrTips,
        Perm.hrPayroll,
        // Phase 9 (M-E): head office.
        Perm.hoView,
        // Phase 10 (N-F): online orders, channel menu and settings, settlements.
        Perm.onlineOrders,
        Perm.onlineManage,
        Perm.onlineSettlements,
        // Phase 11 (S-H): AI Assistant.
        Perm.aiUse,
      ])
        key: g(AccessLevel.edit),
    };

void main() {
  test('Bartender sees exactly the 13 POS, bar and back-office items', () {
    // Phase 2 showed 6. Phase 3 adds bar tabs, kitchen display, ready to
    // serve, availability and inventory (procurement needs purchaseOrders).
    // Phase 5 adds the walk-in queue (guests.queue VIEW). Phase 6 adds
    // Customers & bookings (crm.customers or reservations VIEW).
    final items = visibleNavItems(sessionWith(bartenderMatrix()));
    expect(items.map((i) => i.id).toList(), [
      'pos',
      'orders',
      'floor',
      'bar-tabs',
      'kds',
      'ready',
      'queue',
      'customers',
      'menu',
      'availability',
      'stock-count',
      'inventory',
      'my-shifts',
    ]);
    expect(items.length, 13);
  });

  test('Bartender does not see day close, procurement or hardware', () {
    final ids = visibleNavItems(sessionWith(bartenderMatrix())).map((i) => i.id).toSet();
    expect(ids.contains('day-close'), isFalse);
    expect(ids.contains('procurement'), isFalse);
    expect(ids.contains('dashboard'), isFalse);
    expect(ids.contains('hardware'), isFalse);
    expect(ids.contains('floor-setup'), isFalse);
  });

  test('Chef sees menu, stock count, kitchen display, ready list, inventory, procurement and availability', () {
    expect(visibleIds(chefMatrix()), [
      'kds',
      'ready',
      'menu',
      'availability',
      'stock-count',
      'inventory',
      'procurement',
    ]);
  });

  test('Storekeeper sees dashboard, day close and the stock pages, but no kitchen display', () {
    expect(visibleIds(storekeeperMatrix()), [
      'dashboard',
      'day-close',
      'menu',
      'availability',
      'stock-count',
      'inventory',
      'procurement',
      'accounting',
    ]);
  });

  test('Waiter sees orders, the kitchen display, the ready list, the queue and customers, but not stock', () {
    expect(visibleIds(waiterMatrix()), [
      'pos',
      'orders',
      'floor',
      'kds',
      'ready',
      'queue',
      'customers',
      'menu',
      'my-shifts',
    ]);
  });

  test('Admin sees every nav item', () {
    final items = visibleNavItems(sessionWith(adminMatrix(), role: 'ADMIN'));
    expect(items.map((i) => i.id).toSet(), navItems.map((i) => i.id).toSet());
    expect(items.length, navItems.length);
  });

  test('no session means no nav items', () {
    expect(visibleNavItems(null), isEmpty);
  });

  test('walk-in queue: VIEW on guests.queue sees the desk, only admin.settings sees its settings', () {
    final queue = navItems.firstWhere((i) => i.id == 'queue');
    expect(queue.route, '/queue');
    expect(queue.permission, Perm.guestsQueue);
    expect(queue.min, AccessLevel.view);
    expect(queue.section, 'guests');
    expect(visibleIds(bartenderMatrix()), contains('queue'));
    expect(visibleIds(bartenderMatrix()), isNot(contains('queue-settings')));
    expect(visibleIds(chefMatrix()), isNot(contains('queue')));
    expect(visibleIds(adminMatrix(), role: 'ADMIN'), containsAll(['queue', 'queue-settings']));
  });

  test('Customers & bookings shows for crm.customers or reservations VIEW, and for no one else', () {
    final item = navItems.firstWhere((i) => i.id == 'customers');
    expect(item.route, '/customers');
    expect(item.section, 'guests');
    expect(item.permission, Perm.crmCustomers);
    expect(item.alsoPermissions, [Perm.reservations]);
    expect(visibleIds({Perm.crmCustomers: g(AccessLevel.view)}), contains('customers'));
    expect(visibleIds({Perm.reservations: g(AccessLevel.view)}), contains('customers'));
    expect(visibleIds({Perm.reservations: g(AccessLevel.none)}), isNot(contains('customers')));
    expect(visibleIds(chefMatrix()), isNot(contains('customers')));
    expect(visibleIds(storekeeperMatrix()), isNot(contains('customers')));
  });

  test('Accounting shows for accounting.view or reports.view VIEW, under Money', () {
    final item = navItems.firstWhere((i) => i.id == 'accounting');
    expect(item.route, '/accounting');
    expect(item.section, 'money');
    expect(item.permission, Perm.accountingView);
    expect(item.alsoPermissions, [Perm.reportsView]);
    expect(item.min, AccessLevel.view);
    expect(item.placeholder, isFalse);
    expect(visibleIds({Perm.accountingView: g(AccessLevel.view)}), contains('accounting'));
    expect(visibleIds({Perm.reportsView: g(AccessLevel.view)}), contains('accounting'));
    expect(visibleIds({Perm.accountingView: g(AccessLevel.none)}), isNot(contains('accounting')));
    expect(visibleIds(storekeeperMatrix()), contains('accounting'));
    expect(visibleIds(cashierAccountingMatrix()), contains('accounting'));
    expect(visibleIds(accountantMatrix()), contains('accounting'));
    expect(visibleIds(adminMatrix(), role: 'ADMIN'), contains('accounting'));
    for (final none in [bartenderMatrix(), chefMatrix(), waiterMatrix()]) {
      expect(visibleIds(none), isNot(contains('accounting')));
    }
  });

  test('the accountant gets Money first in the phone bottom bar', () {
    final session = Session(
      user: const SessionUser(id: 'u', username: 'riya', displayName: 'Riya'),
      tenant: const NamedRef(id: 't', name: 'Default venue'),
      outlet: const OutletRef(id: 'o', name: 'Main outlet', code: 'MAIN'),
      persona: const PersonaRef(id: 'p', key: 'accountant', name: 'Accountant', homeRoute: '/accounting'),
      permissions: accountantMatrix(),
      outlets: const [],
      role: 'USER',
    );
    final sections = visibleSections(visibleNavItems(session));
    final tabs = bottomBarEntries(session, sections).map((e) => e.section.id).toList();
    expect(tabs.first, 'money');
    // No hr.* key, so no Team section.
    expect(tabs, ['money', 'stock', 'guests']);
  });

  test('the hr persona bottom bar opens Team first, then the sections it can open', () {
    final session = Session(
      user: const SessionUser(id: 'u', username: 'lena', displayName: 'Lena'),
      tenant: const NamedRef(id: 't', name: 'Default venue'),
      outlet: const OutletRef(id: 'o', name: 'Main outlet', code: 'MAIN'),
      persona: const PersonaRef(id: 'p', key: 'hr', name: 'HR', homeRoute: '/staff'),
      permissions: hrMatrix(),
      outlets: const [],
      role: 'USER',
    );
    final sections = visibleSections(visibleNavItems(session));
    final tabs = bottomBarEntries(session, sections).map((e) => e.section.id).toList();
    expect(tabs, ['team', 'money', 'settings']);
    expect(tabs, isNot(contains('home')));
    expect(tabs, isNot(contains('sell')));
  });

  test('Staff & shifts shows for any hr.* key at VIEW, under Team', () {
    final item = navItems.firstWhere((i) => i.id == 'staff');
    expect(item.route, '/staff');
    expect(item.section, 'team');
    expect(item.placeholder, isFalse);
    expect(item.min, AccessLevel.view);
    for (final key in [Perm.hrRoster, Perm.hrAttendance, Perm.hrLeave, Perm.hrTips, Perm.hrPayroll]) {
      expect(visibleIds({key: g(AccessLevel.view)}), contains('staff'), reason: key);
      expect(visibleIds({key: g(AccessLevel.none)}), isNot(contains('staff')), reason: key);
    }
    expect(visibleIds(hrMatrix()), contains('staff'));
    // The accountant's catalog grants: hr.tips VIEW and hr.payroll EDIT.
    expect(visibleIds({Perm.hrTips: g(AccessLevel.view), Perm.hrPayroll: g(AccessLevel.edit)}), contains('staff'));
    expect(visibleIds(adminMatrix(), role: 'ADMIN'), contains('staff'));
    for (final none in [bartenderMatrix(), chefMatrix(), waiterMatrix(), storekeeperMatrix()]) {
      expect(visibleIds(none), isNot(contains('staff')));
    }
    expect(navItemForPath('/staff')?.id, 'staff');
  });

  test('HR settings needs hr.roster and has its own route', () {
    final item = navItems.firstWhere((i) => i.id == 'hr-settings');
    expect(item.route, '/settings/hr');
    expect(item.section, 'settings');
    expect(item.area, 'people');
    expect(item.permission, Perm.hrRoster);
    expect(visibleIds({Perm.hrRoster: g(AccessLevel.view)}), contains('hr-settings'));
    expect(visibleIds({Perm.hrTips: g(AccessLevel.edit)}), isNot(contains('hr-settings')));
    expect(visibleIds(hrMatrix()), contains('hr-settings'));
    expect(visibleIds(waiterMatrix()), isNot(contains('hr-settings')));
    expect(navItemForPath('/settings/hr')?.id, 'hr-settings');
  });

  test('Accounting settings needs accounting.ledger and has its own route', () {
    final item = navItems.firstWhere((i) => i.id == 'accounting-settings');
    expect(item.route, '/settings/accounting');
    expect(item.permission, Perm.accountingLedger);
    expect(visibleIds({Perm.accountingLedger: g(AccessLevel.view)}), contains('accounting-settings'));
    expect(visibleIds({Perm.accountingView: g(AccessLevel.edit)}), isNot(contains('accounting-settings')));
    expect(visibleIds(waiterMatrix()), isNot(contains('accounting-settings')));
    expect(navItemForPath('/settings/accounting')?.id, 'accounting-settings');
  });

  // Phase 8 (H-E): My shifts is the staff app, no longer a placeholder.
  test('My shifts is a real page for anyone who can take orders', () {
    final item = navItems.firstWhere((i) => i.id == 'my-shifts');
    expect(item.route, '/my-shifts');
    expect(item.section, 'team');
    expect(item.placeholder, isFalse);
    // The nav model can't say "has a staff profile", so it follows sales.orders.take.
    expect(item.permission, Perm.salesOrdersTake);
    expect(visibleIds(waiterMatrix()), contains('my-shifts'));
    expect(visibleIds(bartenderMatrix()), contains('my-shifts'));
    expect(visibleIds(chefMatrix()), isNot(contains('my-shifts')));
    expect(navItemForPath('/my-shifts')?.id, 'my-shifts');
  });

  test('stock count is a real page now, not a placeholder', () {
    final item = navItems.firstWhere((i) => i.id == 'stock-count');
    expect(item.placeholder, isFalse);
    expect(item.route, '/stock-count');
  });

  test('pages without a nav entry of their own inherit their parent permission', () {
    expect(navItemForPath('/settings/appearance/themes/abc')?.id, 'appearance');
    expect(navItemForPath('/pos')?.id, 'pos');
    expect(navItemForPath('/pos/abc/pay')?.id, 'pos');
    expect(navItemForPath('/menu/products/abc')?.id, 'menu');
    expect(navItemForPath('/menu/happy-hours')?.id, 'menu');
    expect(navItemForPath('/menu/availability')?.id, 'availability');
    expect(navItemForPath('/settings/hardware')?.id, 'hardware');
    expect(navItemForPath('/inventory/items/abc')?.id, 'inventory');
    expect(navItemForPath('/procurement/po/abc')?.id, 'procurement');
    expect(navItemForPath('/procurement/grn/abc')?.id, 'procurement');
    expect(navItemForPath('/procurement/reorder')?.id, 'procurement');
    expect(navItemForPath('/tabs')?.id, 'bar-tabs');
    expect(navItemForPath('/kds')?.id, 'kds');
    expect(navItemForPath('/queue')?.id, 'queue');
    expect(navItemForPath('/customers')?.id, 'customers');
    expect(navItemForPath('/customers/abc')?.id, 'customers');
    expect(navItemForPath('/accounting')?.id, 'accounting');
    expect(navItemForPath('/settings/queue')?.id, 'queue-settings');
    expect(navItemForPath('/service/ready')?.id, 'ready');
    expect(navItemForPath('/posts'), isNull);
  });

  test('bartender is blocked from admin pages', () {
    final s = sessionWith(bartenderMatrix());
    for (final route in [
      '/users',
      '/settings/tax',
      '/settings/devices',
      '/settings/appearance',
      '/settings/hardware',
      '/settings/floor',
      '/reports/day-close',
      '/procurement',
      '/procurement/po/abc',
    ]) {
      final item = navItemForPath(route)!;
      expect(s.levelOf(item.permission).atLeast(item.min), isFalse, reason: route);
    }
  });

  test('bartender may open the bar tabs, kitchen display and inventory pages', () {
    final s = sessionWith(bartenderMatrix());
    for (final route in ['/tabs', '/kds', '/service/ready', '/inventory', '/menu/availability']) {
      final item = navItemForPath(route)!;
      expect(s.levelOf(item.permission).atLeast(item.min), isTrue, reason: route);
    }
  });

  // Phase 9 (M-E): head office.
  test('head office needs ho.view and sits under Home', () {
    final item = navItems.firstWhere((i) => i.id == 'ho');
    expect(item.route, '/ho');
    expect(item.section, 'home');
    expect(item.permission, Perm.hoView);
    expect(item.min, AccessLevel.view);
    expect(visibleIds({Perm.hoView: g(AccessLevel.view)}), contains('ho'));
    expect(visibleIds({Perm.hoView: g(AccessLevel.none)}), isNot(contains('ho')));
    expect(visibleIds(bartenderMatrix()), isNot(contains('ho')));
    expect(visibleIds(storekeeperMatrix()), isNot(contains('ho')));
    expect(visibleIds(adminMatrix(), role: 'ADMIN'), contains('ho'));
    // The route guard maps /ho to the same item.
    expect(navItemForPath('/ho')!.id, 'ho');
  });
}
