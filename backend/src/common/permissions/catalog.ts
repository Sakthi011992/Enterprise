// Permission catalog, default personas and their matrix (PLAN.md sections 1.1 and 1.2).
// The Phase 1 migration (20261125100000_phase1_foundation) inserts the same data;
// keep both in sync. prisma/seed.ts upserts from this file.

/** Ordered weakest to strongest. Used for "at least" checks. */
export const ACCESS_LEVELS = ['NONE', 'VIEW', 'REQUEST', 'LIMITED', 'APPROVE', 'EDIT'] as const;

export type AccessLevel = (typeof ACCESS_LEVELS)[number];

/** Returns true when `actual` is at least `required` in the ordering above. */
export function levelAtLeast(actual: AccessLevel, required: AccessLevel): boolean {
  return ACCESS_LEVELS.indexOf(actual) >= ACCESS_LEVELS.indexOf(required);
}

export type LimitUnit = 'percent' | 'inr';

export type PermissionKey =
  | 'sales.orders.take'
  | 'sales.payments.take'
  | 'sales.discount.give'
  | 'sales.void'
  | 'sales.tab.open'
  | 'kds.bump'
  | 'menu.edit'
  | 'menu.mark86'
  | 'stock.count'
  | 'stock.purchaseOrders'
  | 'guests.queue'
  | 'displays.control'
  | 'guests.orders.confirm'
  | 'crm.customers'
  | 'crm.loyalty'
  | 'reservations'
  | 'accounting.view'
  | 'accounting.expenses'
  | 'accounting.payables'
  | 'accounting.receivables'
  | 'accounting.ledger'
  | 'hr.roster'
  | 'hr.attendance'
  | 'hr.leave'
  | 'hr.tips'
  | 'hr.payroll'
  | 'reports.view'
  | 'admin.users'
  | 'admin.settings'
  | 'admin.themes'
  // Phase 9 (multi-outlet)
  | 'outlets.manage'
  | 'menu.central'
  | 'ho.view'
  | 'supply.indent'
  | 'supply.dispatch'
  | 'supply.production'
  | 'franchise.manage'
  // Phase 10 (online channels)
  | 'online.orders'
  | 'online.manage'
  | 'online.settlements'
  // Phase 11 (SaaS, monitoring, AI)
  | 'subscription.view'
  | 'support.manage'
  | 'ai.use';

export interface PermissionDefinition {
  key: PermissionKey;
  group: string;
  label: string;
  limitUnit: LimitUnit | null;
  sortOrder: number;
}

export const PERMISSION_CATALOG: readonly PermissionDefinition[] = [
  { key: 'sales.orders.take', group: 'Sales', label: 'Take orders & send KOT/BOT', limitUnit: null, sortOrder: 1 },
  { key: 'sales.payments.take', group: 'Sales', label: 'Take payment & close bill', limitUnit: null, sortOrder: 2 },
  { key: 'sales.discount.give', group: 'Sales', label: 'Give discount', limitUnit: 'percent', sortOrder: 3 },
  { key: 'sales.void', group: 'Sales', label: 'Void item / bill', limitUnit: null, sortOrder: 4 },
  { key: 'sales.tab.open', group: 'Sales', label: 'Open bar tab', limitUnit: 'inr', sortOrder: 5 },
  { key: 'kds.bump', group: 'Sales', label: 'Kitchen display (start, bump, recall)', limitUnit: null, sortOrder: 6 },
  { key: 'menu.edit', group: 'Menu & stock', label: 'Edit menu & prices', limitUnit: null, sortOrder: 7 },
  { key: 'menu.mark86', group: 'Menu & stock', label: 'Mark item out of stock (86)', limitUnit: null, sortOrder: 8 },
  { key: 'stock.count', group: 'Menu & stock', label: 'Stock count & wastage', limitUnit: null, sortOrder: 9 },
  { key: 'stock.purchaseOrders', group: 'Menu & stock', label: 'Purchase orders', limitUnit: null, sortOrder: 10 },
  { key: 'guests.queue', group: 'Guests & displays', label: 'Walk-in queue', limitUnit: null, sortOrder: 11 },
  { key: 'displays.control', group: 'Guests & displays', label: 'Display Control Center', limitUnit: null, sortOrder: 12 },
  { key: 'guests.orders.confirm', group: 'Guests & displays', label: 'Confirm guest QR orders', limitUnit: null, sortOrder: 13 },
  { key: 'crm.customers', group: 'Guests & displays', label: 'Customers & loyalty', limitUnit: null, sortOrder: 14 },
  { key: 'crm.loyalty', group: 'Guests & displays', label: 'Adjust points & loyalty rules', limitUnit: null, sortOrder: 15 },
  { key: 'reservations', group: 'Guests & displays', label: 'Reservations', limitUnit: null, sortOrder: 16 },
  { key: 'accounting.view', group: 'People & money', label: 'Accounting', limitUnit: null, sortOrder: 17 },
  { key: 'accounting.expenses', group: 'People & money', label: 'Expenses & cash movements', limitUnit: null, sortOrder: 18 },
  { key: 'accounting.payables', group: 'People & money', label: 'Vendor bills & payments', limitUnit: null, sortOrder: 19 },
  { key: 'accounting.receivables', group: 'People & money', label: 'House accounts', limitUnit: null, sortOrder: 20 },
  { key: 'accounting.ledger', group: 'People & money', label: 'Ledger, journals, bank & export', limitUnit: null, sortOrder: 21 },
  { key: 'hr.roster', group: 'People & money', label: 'Roster & shift templates', limitUnit: null, sortOrder: 22 },
  { key: 'hr.attendance', group: 'People & money', label: 'Attendance', limitUnit: null, sortOrder: 23 },
  { key: 'hr.leave', group: 'People & money', label: 'Leave', limitUnit: null, sortOrder: 24 },
  { key: 'hr.tips', group: 'People & money', label: 'Tips & service charge', limitUnit: null, sortOrder: 25 },
  { key: 'hr.payroll', group: 'People & money', label: 'Payroll export', limitUnit: null, sortOrder: 26 },
  { key: 'reports.view', group: 'Reports', label: 'Reports & day close', limitUnit: null, sortOrder: 27 },
  { key: 'admin.users', group: 'Admin', label: 'Users, personas & permissions', limitUnit: null, sortOrder: 28 },
  { key: 'admin.settings', group: 'Admin', label: 'Outlets, tax, devices & settings', limitUnit: null, sortOrder: 29 },
  { key: 'admin.themes', group: 'Admin', label: 'Themes & branding', limitUnit: null, sortOrder: 30 },
  // Phase 9 (multi-outlet). Appended so existing sort orders stay put; the migration inserts the same rows.
  { key: 'outlets.manage', group: 'Admin', label: 'Manage outlets & franchise terms', limitUnit: null, sortOrder: 31 },
  { key: 'menu.central', group: 'Menu & stock', label: 'Edit the central menu', limitUnit: null, sortOrder: 32 },
  { key: 'ho.view', group: 'Reports', label: 'Head office (all outlets)', limitUnit: null, sortOrder: 33 },
  { key: 'supply.indent', group: 'Menu & stock', label: 'Stock requests (indents)', limitUnit: null, sortOrder: 34 },
  { key: 'supply.dispatch', group: 'Menu & stock', label: 'Dispatch & incoming requests', limitUnit: null, sortOrder: 35 },
  { key: 'supply.production', group: 'Menu & stock', label: 'Central kitchen production', limitUnit: null, sortOrder: 36 },
  { key: 'franchise.manage', group: 'People & money', label: 'Franchise statements & receipts', limitUnit: null, sortOrder: 37 },
  // Phase 10 (online channels). Appended; the migration inserts the same rows.
  { key: 'online.orders', group: 'Sales', label: 'Online orders (Swiggy, Zomato, own)', limitUnit: null, sortOrder: 38 },
  { key: 'online.manage', group: 'Admin', label: 'Online channels, menu & sync', limitUnit: null, sortOrder: 39 },
  { key: 'online.settlements', group: 'People & money', label: 'Aggregator settlements', limitUnit: null, sortOrder: 40 },
  // Phase 11 (SaaS subscription, monitoring & support, AI assistant). Appended; the migration inserts the same rows.
  { key: 'subscription.view', group: 'Admin', label: 'Subscription, plan & invoices', limitUnit: null, sortOrder: 41 },
  { key: 'support.manage', group: 'Admin', label: 'Monitoring, tickets & support access', limitUnit: null, sortOrder: 42 },
  { key: 'ai.use', group: 'Admin', label: 'AI Assistant', limitUnit: null, sortOrder: 43 },
];

export type LoginMethodName = 'PASSWORD' | 'PIN';

export interface PersonaGrant {
  level: AccessLevel;
  /** Percent or INR, only for keys with a limitUnit. */
  limit?: number;
}

export interface DefaultPersona {
  key: string;
  name: string;
  loginMethod: LoginMethodName;
  homeRoute: string;
  isSystem: boolean;
  /** Keys not listed are NONE. */
  matrix: Partial<Record<PermissionKey, PersonaGrant>>;
}

const ADMIN_MATRIX: Partial<Record<PermissionKey, PersonaGrant>> = {
  'sales.orders.take': { level: 'EDIT' },
  'sales.payments.take': { level: 'EDIT' },
  'sales.discount.give': { level: 'EDIT' },
  'sales.void': { level: 'EDIT' },
  'sales.tab.open': { level: 'EDIT' },
  'kds.bump': { level: 'EDIT' },
  'menu.edit': { level: 'EDIT' },
  'menu.mark86': { level: 'EDIT' },
  'stock.count': { level: 'EDIT' },
  'stock.purchaseOrders': { level: 'EDIT' },
  'guests.queue': { level: 'EDIT' },
  'displays.control': { level: 'EDIT' },
  'guests.orders.confirm': { level: 'EDIT' },
  'reports.view': { level: 'EDIT' },
  'admin.users': { level: 'EDIT' },
  'admin.settings': { level: 'EDIT' },
  'admin.themes': { level: 'EDIT' },
  'crm.customers': { level: 'EDIT' },
  'crm.loyalty': { level: 'EDIT' },
  'reservations': { level: 'EDIT' },
  'accounting.view': { level: 'EDIT' },
  'accounting.expenses': { level: 'EDIT' },
  'accounting.payables': { level: 'EDIT' },
  'accounting.receivables': { level: 'EDIT' },
  'accounting.ledger': { level: 'EDIT' },
  'hr.roster': { level: 'EDIT' },
  'hr.attendance': { level: 'EDIT' },
  'hr.leave': { level: 'EDIT' },
  'hr.tips': { level: 'EDIT' },
  'hr.payroll': { level: 'EDIT' },
  'outlets.manage': { level: 'EDIT' },
  'menu.central': { level: 'EDIT' },
  'ho.view': { level: 'EDIT' },
  'supply.indent': { level: 'EDIT' },
  'supply.dispatch': { level: 'EDIT' },
  'supply.production': { level: 'EDIT' },
  'franchise.manage': { level: 'EDIT' },
  'online.orders': { level: 'EDIT' },
  'online.manage': { level: 'EDIT' },
  'online.settlements': { level: 'EDIT' },
  'subscription.view': { level: 'EDIT' },
  'support.manage': { level: 'EDIT' },
  'ai.use': { level: 'EDIT' },
};

/** The admin grants minus what only head office holds (PLAN 2.2): the outlet admin runs one outlet. */
const OUTLET_ADMIN_EXCLUDED: readonly PermissionKey[] = ['outlets.manage', 'ho.view', 'franchise.manage', 'menu.central', 'online.settlements'];
const OUTLET_ADMIN_MATRIX: Partial<Record<PermissionKey, PersonaGrant>> = {
  ...Object.fromEntries(
    Object.entries(ADMIN_MATRIX).filter(
      ([k]) => !OUTLET_ADMIN_EXCLUDED.includes(k as PermissionKey) && !k.startsWith('accounting.'),
    ),
  ),
  // Phase 11: the outlet admin can see the plan and the support log, but only the (head-office) admin changes them.
  'subscription.view': { level: 'VIEW' },
  'support.manage': { level: 'VIEW' },
};

export const DEFAULT_PERSONAS: readonly DefaultPersona[] = [
  {
    key: 'admin',
    name: 'Admin',
    loginMethod: 'PASSWORD',
    homeRoute: '/dashboard',
    isSystem: true,
    matrix: ADMIN_MATRIX,
  },
  {
    key: 'manager',
    name: 'Manager',
    loginMethod: 'PASSWORD',
    homeRoute: '/dashboard',
    isSystem: false,
    matrix: {
      'sales.orders.take': { level: 'EDIT' },
      'sales.payments.take': { level: 'EDIT' },
      'sales.discount.give': { level: 'APPROVE' }, // approves staff discount requests by PIN
      'sales.void': { level: 'APPROVE' },
      'sales.tab.open': { level: 'EDIT' },
      'kds.bump': { level: 'EDIT' },
      'menu.edit': { level: 'EDIT' },
      'menu.mark86': { level: 'EDIT' },
      'stock.count': { level: 'EDIT' },
      'stock.purchaseOrders': { level: 'APPROVE' },
      'guests.queue': { level: 'EDIT' },
      'displays.control': { level: 'LIMITED' },
      'guests.orders.confirm': { level: 'EDIT' },
      'reports.view': { level: 'EDIT' },
      'admin.settings': { level: 'VIEW' },
      'admin.themes': { level: 'VIEW' },
      'crm.customers': { level: 'EDIT' },
      'crm.loyalty': { level: 'EDIT' },
      'reservations': { level: 'EDIT' },
      'accounting.view': { level: 'EDIT' },
      'accounting.expenses': { level: 'EDIT' },
      'accounting.payables': { level: 'EDIT' },
      'accounting.receivables': { level: 'EDIT' },
      'accounting.ledger': { level: 'EDIT' },
      'hr.roster': { level: 'EDIT' },
      'hr.attendance': { level: 'EDIT' },
      'hr.leave': { level: 'EDIT' },
      'hr.tips': { level: 'EDIT' },
      'hr.payroll': { level: 'EDIT' },
      'supply.indent': { level: 'EDIT' },
      'supply.dispatch': { level: 'EDIT' },
      'supply.production': { level: 'EDIT' },
      'menu.central': { level: 'EDIT' },
      'online.orders': { level: 'EDIT' },
      'online.manage': { level: 'EDIT' },
      'online.settlements': { level: 'VIEW' },
      'support.manage': { level: 'VIEW' },
      'ai.use': { level: 'EDIT' },
    },
  },
  {
    key: 'outletadmin',
    name: 'Outlet admin',
    loginMethod: 'PASSWORD',
    homeRoute: '/dashboard',
    isSystem: false,
    matrix: OUTLET_ADMIN_MATRIX,
  },
  {
    key: 'cashier',
    name: 'Cashier',
    loginMethod: 'PIN',
    homeRoute: '/pos',
    isSystem: false,
    matrix: {
      'sales.orders.take': { level: 'EDIT' },
      'sales.payments.take': { level: 'EDIT' },
      'sales.discount.give': { level: 'LIMITED', limit: 10 },
      'sales.void': { level: 'REQUEST' },
      'sales.tab.open': { level: 'LIMITED', limit: 5000 },
      'kds.bump': { level: 'VIEW' },
      'menu.edit': { level: 'VIEW' },
      'guests.queue': { level: 'EDIT' },
      'guests.orders.confirm': { level: 'VIEW' },
      'reports.view': { level: 'LIMITED' },
      'crm.customers': { level: 'EDIT' },
      'crm.loyalty': { level: 'VIEW' },
      'reservations': { level: 'EDIT' },
      'accounting.view': { level: 'VIEW' },
      'accounting.expenses': { level: 'LIMITED' }, // paid-in/out and expenses from the drawer only
      'accounting.receivables': { level: 'LIMITED' }, // charge to an existing house account
      'online.orders': { level: 'EDIT' },
    },
  },
  {
    key: 'captain',
    name: 'Captain',
    loginMethod: 'PIN',
    homeRoute: '/pos',
    isSystem: false,
    matrix: {
      'sales.orders.take': { level: 'EDIT' },
      'sales.payments.take': { level: 'VIEW' },
      'sales.discount.give': { level: 'LIMITED', limit: 10 },
      'sales.void': { level: 'REQUEST' },
      'sales.tab.open': { level: 'LIMITED', limit: 5000 },
      'kds.bump': { level: 'VIEW' },
      'menu.edit': { level: 'VIEW' },
      'menu.mark86': { level: 'EDIT' },
      'guests.queue': { level: 'EDIT' },
      'guests.orders.confirm': { level: 'EDIT' },
      'crm.customers': { level: 'EDIT' },
      'crm.loyalty': { level: 'VIEW' },
      'reservations': { level: 'EDIT' },
      'online.orders': { level: 'VIEW' },
    },
  },
  {
    key: 'waiter',
    name: 'Waiter',
    loginMethod: 'PIN',
    homeRoute: '/pos',
    isSystem: false,
    matrix: {
      'kds.bump': { level: 'VIEW' },
      'sales.orders.take': { level: 'EDIT' },
      'sales.void': { level: 'REQUEST' },
      'menu.edit': { level: 'VIEW' },
      'guests.queue': { level: 'VIEW' },
      'guests.orders.confirm': { level: 'EDIT' },
      'crm.customers': { level: 'VIEW' },
      'reservations': { level: 'VIEW' },
    },
  },
  {
    key: 'bartender',
    name: 'Bartender',
    loginMethod: 'PIN',
    homeRoute: '/pos',
    isSystem: false,
    matrix: {
      'sales.orders.take': { level: 'EDIT' },
      'sales.payments.take': { level: 'EDIT' },
      'sales.discount.give': { level: 'LIMITED', limit: 5 },
      'sales.void': { level: 'REQUEST' },
      'sales.tab.open': { level: 'LIMITED', limit: 10000 },
      'kds.bump': { level: 'EDIT' },
      'menu.edit': { level: 'VIEW' },
      'menu.mark86': { level: 'EDIT' },
      'stock.count': { level: 'EDIT' },
      'guests.queue': { level: 'VIEW' },
      'crm.customers': { level: 'VIEW' },
      'reservations': { level: 'VIEW' },
      'online.orders': { level: 'VIEW' },
    },
  },
  {
    key: 'chef',
    name: 'Chef',
    loginMethod: 'PIN',
    homeRoute: '/menu',
    isSystem: false,
    matrix: {
      'kds.bump': { level: 'EDIT' },
      'menu.edit': { level: 'VIEW' },
      'menu.mark86': { level: 'EDIT' },
      'stock.count': { level: 'EDIT' },
      'stock.purchaseOrders': { level: 'REQUEST' },
      'supply.indent': { level: 'VIEW' },
      'supply.production': { level: 'EDIT' },
      'online.orders': { level: 'VIEW' },
    },
  },
  {
    key: 'storekeeper',
    name: 'Storekeeper',
    loginMethod: 'PIN',
    homeRoute: '/menu',
    isSystem: false,
    matrix: {
      'menu.edit': { level: 'VIEW' },
      'menu.mark86': { level: 'EDIT' },
      'stock.count': { level: 'EDIT' },
      'stock.purchaseOrders': { level: 'EDIT' },
      'reports.view': { level: 'LIMITED' },
      'accounting.view': { level: 'VIEW' },
      'accounting.payables': { level: 'VIEW' },
      'supply.indent': { level: 'EDIT' },
      'supply.dispatch': { level: 'EDIT' },
      'supply.production': { level: 'EDIT' },
    },
  },
  {
    key: 'accountant',
    name: 'Accountant',
    loginMethod: 'PASSWORD',
    homeRoute: '/accounting',
    isSystem: false,
    matrix: {
      'accounting.view': { level: 'EDIT' },
      'accounting.expenses': { level: 'EDIT' },
      'accounting.payables': { level: 'EDIT' },
      'accounting.receivables': { level: 'EDIT' },
      'accounting.ledger': { level: 'EDIT' },
      'hr.tips': { level: 'VIEW' },
      'hr.payroll': { level: 'EDIT' },
      'ho.view': { level: 'VIEW' },
      'franchise.manage': { level: 'EDIT' },
      'online.settlements': { level: 'EDIT' },
      'reports.view': { level: 'VIEW' },
      'stock.purchaseOrders': { level: 'VIEW' },
      'crm.customers': { level: 'VIEW' },
    },
  },
  {
    key: 'hr',
    name: 'HR',
    loginMethod: 'PASSWORD',
    homeRoute: '/staff',
    isSystem: false,
    matrix: {
      'hr.roster': { level: 'EDIT' },
      'hr.attendance': { level: 'EDIT' },
      'hr.leave': { level: 'EDIT' },
      'hr.tips': { level: 'EDIT' },
      'hr.payroll': { level: 'EDIT' },
      'admin.users': { level: 'VIEW' },
      'accounting.view': { level: 'VIEW' },
    },
  },
  {
    // Kiosk display device account (main's KIOSK role). Every permission is NONE.
    key: 'kiosk',
    name: 'Kiosk display',
    loginMethod: 'PASSWORD',
    homeRoute: '/kiosk',
    isSystem: true,
    matrix: {},
  },
];
