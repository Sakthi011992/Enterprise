import { DEFAULT_PERSONAS, PERMISSION_CATALOG, levelAtLeast } from './catalog';

const persona = (key: string) => DEFAULT_PERSONAS.find((p) => p.key === key)!;
const level = (key: string, perm: string) => (persona(key).matrix as Record<string, { level: string } | undefined>)[perm]?.level ?? 'NONE';

describe('permission catalog (Phase 9)', () => {
  it('has unique keys and sort orders', () => {
    const keys = PERMISSION_CATALOG.map((p) => p.key);
    expect(new Set(keys).size).toBe(keys.length);
    const orders = PERMISSION_CATALOG.map((p) => p.sortOrder);
    expect(new Set(orders).size).toBe(orders.length);
  });

  it('has the seven multi-outlet keys in their groups', () => {
    const group = (k: string) => PERMISSION_CATALOG.find((p) => p.key === k)?.group;
    expect(group('outlets.manage')).toBe('Admin');
    expect(group('menu.central')).toBe('Menu & stock');
    expect(group('ho.view')).toBe('Reports');
    expect(group('supply.indent')).toBe('Menu & stock');
    expect(group('supply.dispatch')).toBe('Menu & stock');
    expect(group('supply.production')).toBe('Menu & stock');
    expect(group('franchise.manage')).toBe('People & money');
  });

  it('only grants keys that exist', () => {
    const keys = new Set<string>(PERMISSION_CATALOG.map((p) => p.key));
    for (const p of DEFAULT_PERSONAS) for (const k of Object.keys(p.matrix)) expect(keys.has(k)).toBe(true);
  });

  it('grants the defaults of PLAN 2.2', () => {
    expect(level('admin', 'outlets.manage')).toBe('EDIT');
    expect(level('manager', 'outlets.manage')).toBe('NONE');
    expect(level('admin', 'ho.view')).toBe('EDIT');
    expect(level('accountant', 'ho.view')).toBe('VIEW');
    expect(level('manager', 'ho.view')).toBe('NONE');
    for (const k of ['admin', 'manager', 'storekeeper']) {
      expect(level(k, 'supply.indent')).toBe('EDIT');
      expect(level(k, 'supply.dispatch')).toBe('EDIT');
    }
    expect(level('chef', 'supply.indent')).toBe('VIEW');
    expect(level('chef', 'supply.dispatch')).toBe('NONE');
    for (const k of ['admin', 'manager', 'storekeeper', 'chef']) expect(level(k, 'supply.production')).toBe('EDIT');
    expect(level('cashier', 'supply.production')).toBe('NONE');
    expect(level('admin', 'franchise.manage')).toBe('EDIT');
    expect(level('accountant', 'franchise.manage')).toBe('EDIT');
    expect(level('manager', 'franchise.manage')).toBe('NONE');
  });

  it('menu.central goes to every persona that has menu.edit at EDIT, and nobody else', () => {
    for (const p of DEFAULT_PERSONAS) {
      if (p.key === 'outletadmin') continue;
      const hasEdit = levelAtLeast(level(p.key, 'menu.edit') as any, 'EDIT');
      expect(level(p.key, 'menu.central') === 'EDIT').toBe(hasEdit);
    }
  });

  it('outletadmin is the admin minus outlets.manage, ho.view, franchise.manage, menu.central and accounting.*', () => {
    const admin = Object.keys(persona('admin').matrix);
    const outlet = Object.keys(persona('outletadmin').matrix);
    const removed = admin.filter((k) => !outlet.includes(k)).sort();
    expect(removed).toEqual(
      ['accounting.expenses', 'accounting.ledger', 'accounting.payables', 'accounting.receivables', 'accounting.view', 'franchise.manage', 'ho.view', 'menu.central', 'online.settlements', 'outlets.manage'],
    );
    expect(outlet.filter((k) => !admin.includes(k))).toEqual([]);
    expect(persona('outletadmin')).toMatchObject({ name: 'Outlet admin', loginMethod: 'PASSWORD', homeRoute: '/dashboard', isSystem: false });
    expect(level('outletadmin', 'admin.settings')).toBe('EDIT');
    expect(level('outletadmin', 'supply.indent')).toBe('EDIT');
  });

  it('has the three online-channel keys in their groups (Phase 10)', () => {
    const find = (k: string) => PERMISSION_CATALOG.find((p) => p.key === k);
    expect(find('online.orders')).toMatchObject({ group: 'Sales', sortOrder: 38 });
    expect(find('online.manage')).toMatchObject({ group: 'Admin', sortOrder: 39 });
    expect(find('online.settlements')).toMatchObject({ group: 'People & money', sortOrder: 40 });
  });

  it('grants the online defaults of PLAN 3 (N-A)', () => {
    for (const k of ['admin', 'manager', 'cashier', 'outletadmin']) expect(level(k, 'online.orders')).toBe('EDIT');
    for (const k of ['captain', 'chef', 'bartender']) expect(level(k, 'online.orders')).toBe('VIEW');
    for (const k of ['waiter', 'storekeeper', 'accountant', 'hr']) expect(level(k, 'online.orders')).toBe('NONE');
    for (const k of ['admin', 'manager', 'outletadmin']) expect(level(k, 'online.manage')).toBe('EDIT');
    for (const k of ['cashier', 'accountant', 'chef']) expect(level(k, 'online.manage')).toBe('NONE');
    expect(level('admin', 'online.settlements')).toBe('EDIT');
    expect(level('accountant', 'online.settlements')).toBe('EDIT');
    expect(level('manager', 'online.settlements')).toBe('VIEW');
    expect(level('outletadmin', 'online.settlements')).toBe('NONE');
    expect(level('cashier', 'online.settlements')).toBe('NONE');
  });

  it('has the three Phase 11 keys in the Admin group (sort 41-43)', () => {
    const find = (k: string) => PERMISSION_CATALOG.find((p) => p.key === k);
    expect(find('subscription.view')).toMatchObject({ group: 'Admin', sortOrder: 41, limitUnit: null });
    expect(find('support.manage')).toMatchObject({ group: 'Admin', sortOrder: 42, limitUnit: null });
    expect(find('ai.use')).toMatchObject({ group: 'Admin', sortOrder: 43, limitUnit: null });
  });

  it('grants the Phase 11 defaults of PLAN 3 (S-A)', () => {
    expect(level('admin', 'subscription.view')).toBe('EDIT');
    expect(level('outletadmin', 'subscription.view')).toBe('VIEW');
    expect(level('manager', 'subscription.view')).toBe('NONE');
    expect(level('admin', 'support.manage')).toBe('EDIT');
    for (const k of ['manager', 'outletadmin']) expect(level(k, 'support.manage')).toBe('VIEW');
    for (const k of ['admin', 'outletadmin', 'manager']) expect(level(k, 'ai.use')).toBe('EDIT');
    for (const k of ['cashier', 'captain', 'chef', 'bartender', 'waiter', 'storekeeper', 'accountant', 'hr']) {
      for (const perm of ['subscription.view', 'support.manage', 'ai.use']) expect(level(k, perm)).toBe('NONE');
    }
  });
});
