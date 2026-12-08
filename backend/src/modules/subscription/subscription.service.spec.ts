import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { AuthUser } from '../../common/decorators/current-user.decorator';
import { FakeState, makeServices } from '../entitlements/entitlements-test-kit';
import { SubscriptionService } from './subscription.service';

const auth = { userId: 'u1', tenantId: 't1', outletId: 'main', permissions: {} } as unknown as AuthUser;

async function failure(p: Promise<unknown>): Promise<HttpException> {
  try {
    await p;
  } catch (e) {
    return e as HttpException;
  }
  throw new Error('expected a failure');
}
const body = (e: HttpException) => e.getResponse() as { code: string; details?: Record<string, unknown> };

function setup(over: Partial<FakeState> = {}, opts: { pdf?: boolean; alerts?: boolean } = {}) {
  const k = makeServices(over);
  const toggles: { outletId: string; featureKey: string; enabled: boolean }[] = [];
  const requests: Record<string, unknown>[] = [];
  const repo = {
    transaction: jest.fn(async (fn: (tx: unknown) => unknown) => fn({})),
    addons: async () => [
      { id: 'a1', key: 'signage', name: 'Digital signage', priceMonthly: new Prisma.Decimal('499'), priceYearly: new Prisma.Decimal('4990'), isActive: true },
    ],
    addonByKey: async (key: string) => (key === 'signage' ? { key, isActive: true } : null),
    subscriptionInfo: async () => ({
      cycle: 'MONTHLY',
      customPrice: null,
      currentPeriodEnd: new Date('2026-12-31T00:00:00Z'),
      addons: k.state.addonKeys.map((a) => ({ quantity: a.quantity, addon: { key: a.key } })),
    }),
    findActiveOutlet: async (_t: string, id: string) => (id === 'main' || id === 'rooftop' ? { id } : null),
    tenantName: async () => 'Hop House',
    upsertToggle: jest.fn(async (_tx: unknown, _t: string, outletId: string, featureKey: string, enabled: boolean) => {
      const row = k.state.toggles.find((x) => x.outletId === outletId && x.featureKey === featureKey);
      if (row) row.enabled = enabled;
      else k.state.toggles.push({ outletId, featureKey, enabled });
      toggles.push({ outletId, featureKey, enabled });
    }),
    pendingRequests: async () =>
      requests.map((r) => ({ id: 'r1', kind: r.kind, planKey: r.planKey, addonKey: r.addonKey, cycle: r.cycle, note: r.note, status: 'PENDING', createdAt: new Date('2026-12-08T00:00:00Z') })),
    hasPendingRequest: async (_t: string, w: { kind: string; planKey: string | null; addonKey: string | null; cycle: string | null }) =>
      requests.some((r) => r.kind === w.kind && r.planKey === w.planKey && r.addonKey === w.addonKey && r.cycle === w.cycle),
    createRequest: jest.fn(async (data: Record<string, unknown>) => {
      requests.push(data);
      return { id: 'r1', kind: data.kind, planKey: data.planKey, addonKey: data.addonKey, cycle: data.cycle, note: data.note, status: 'PENDING', createdAt: new Date('2026-12-08T00:00:00Z') };
    }),
    listInvoices: async () => [
      { id: 'i1', number: 'SAAS/2026-27/0001', periodStart: new Date('2026-12-10T00:00:00Z'), periodEnd: new Date('2027-01-09T00:00:00Z'), subtotal: new Prisma.Decimal('3798'), cgst: new Prisma.Decimal('341.82'), sgst: new Prisma.Decimal('341.82'), igst: new Prisma.Decimal(0), total: new Prisma.Decimal('4481.64'), status: 'ISSUED', issuedAt: new Date('2026-12-10T00:00:00Z'), dueAt: new Date('2026-12-17T00:00:00Z'), paidAt: null },
    ],
    findInvoice: async (_t: string, id: string) => (id === 'i1' ? { id, number: 'SAAS/2026-27/0001' } : null),
  };
  const audit = { record: jest.fn(async () => undefined) };
  const alerts = { raise: jest.fn(async () => undefined) };
  const pdf = { render: jest.fn(async () => Buffer.from('%PDF-1.4')) };
  const svc = new SubscriptionService(
    repo as never,
    k.entitlements,
    k.limits,
    audit as never,
    opts.alerts === false ? undefined : (alerts as never),
    opts.pdf === false ? undefined : (pdf as never),
  );
  return { ...k, svc, repo, audit, alerts, pdf, toggles, requests };
}

describe('SubscriptionService.overview', () => {
  it('returns plan, plans on offer, features, usage, add-ons and pending requests', async () => {
    const { svc } = setup({ users: 4, usage: { whatsapp_messages: 10 } });
    const out = await svc.overview(auth);
    expect(out.plan).toMatchObject({ key: 'growth', name: 'Growth', version: 1, cycle: 'MONTHLY', price: '2999.00', renewsOn: '2027-01-01', status: 'ACTIVE', trialEndsAt: null });
    expect(out.plans.map((p) => p.key)).toEqual(['starter', 'growth', 'pro', 'enterprise']);
    expect(out.plans[1]).toMatchObject({ priceMonthly: '2999.00', priceYearly: '29990.00', limits: { users: 15, screens: 5, outlets: 1 } });
    expect(out.plans[3].priceMonthly).toBeNull();
    const byKey = Object.fromEntries(out.features.map((f) => [f.key, f]));
    expect(byKey.inventory).toMatchObject({ status: 'INCLUDED', includedIn: ['growth', 'pro', 'enterprise'], needs: [], outletEnabled: true });
    expect(byKey.procurement.needs).toEqual(['inventory']);
    expect(byKey.accounting.status).toBe('NOT_IN_PLAN');
    expect(out.usage).toContainEqual({ key: 'users', used: 4, limit: 15 });
    expect(out.usage).toContainEqual({ key: 'whatsapp_messages', used: 10, limit: 5000 });
    expect(out.addons).toEqual([{ key: 'signage', name: 'Digital signage', active: false, quantity: 0, price: '499.00' }]);
    expect(out.pendingRequests).toEqual([]);
  });

  it('marks an add-on feature ADDON_ACTIVE and an override OVERRIDE, and reports outlet toggles', async () => {
    const { svc } = setup({
      addonKeys: [{ key: 'signage', quantity: 1 }],
      overrides: [{ featureKey: 'hr', enabled: true, until: null }],
      toggles: [{ outletId: 'main', featureKey: 'queue', enabled: false }],
    });
    const out = await svc.overview(auth);
    const byKey = Object.fromEntries(out.features.map((f) => [f.key, f]));
    expect(byKey.signage.status).toBe('ADDON_ACTIVE');
    expect(byKey.hr.status).toBe('OVERRIDE');
    expect(byKey.queue.outletEnabled).toBe(false);
    expect(out.addons[0]).toMatchObject({ active: true, quantity: 1 });
  });
});

describe('SubscriptionService.setOutletFeature', () => {
  it('turns a feature off at one outlet, audits it and invalidates the cache', async () => {
    const { svc, entitlements, audit, calls, toggles } = setup();
    await entitlements.forTenant('t1');
    const out = await svc.setOutletFeature({ outletId: 'main', featureKey: 'queue', enabled: false }, auth);
    expect(out).toEqual({ outletId: 'main', featureKey: 'queue', enabled: false });
    expect(toggles).toEqual([{ outletId: 'main', featureKey: 'queue', enabled: false }]);
    expect(audit.record).toHaveBeenCalledTimes(1);
    expect(await entitlements.check('t1', 'main', 'queue')).toBe('OFF_AT_OUTLET');
    expect(calls.loadTenant).toBe(2); // invalidated, then reloaded
  });

  it('turns it back on', async () => {
    const { svc, entitlements } = setup({ toggles: [{ outletId: 'main', featureKey: 'queue', enabled: false }] });
    await svc.setOutletFeature({ outletId: 'main', featureKey: 'queue', enabled: true }, auth);
    expect(await entitlements.check('t1', 'main', 'queue')).toBe('ok');
  });

  it('refuses to turn off a feature others depend on: 409 FEATURE_DEPENDENCY with dependents', async () => {
    const { svc } = setup(); // Growth: procurement needs inventory
    const e = await failure(svc.setOutletFeature({ outletId: 'main', featureKey: 'inventory', enabled: false }, auth));
    expect(e.getStatus()).toBe(409);
    expect(body(e)).toMatchObject({ code: 'FEATURE_DEPENDENCY', details: { feature: 'inventory', dependents: ['procurement'] } });
  });

  it('allows turning inventory off once its dependents are off at that outlet', async () => {
    const { svc } = setup({ toggles: [{ outletId: 'main', featureKey: 'procurement', enabled: false }] });
    await expect(svc.setOutletFeature({ outletId: 'main', featureKey: 'inventory', enabled: false }, auth)).resolves.toMatchObject({ enabled: false });
  });

  it('refuses to turn on a feature whose dependency is off there: 409 FEATURE_DEPENDENCY with needs', async () => {
    const { svc } = setup({ toggles: [{ outletId: 'main', featureKey: 'inventory', enabled: false }, { outletId: 'main', featureKey: 'procurement', enabled: false }] });
    const e = await failure(svc.setOutletFeature({ outletId: 'main', featureKey: 'procurement', enabled: true }, auth));
    expect(body(e)).toMatchObject({ code: 'FEATURE_DEPENDENCY', details: { feature: 'procurement', needs: ['inventory'] } });
  });

  it('refuses features outside the plan, core and unknown features, and unknown outlets', async () => {
    const { svc } = setup();
    expect(body(await failure(svc.setOutletFeature({ outletId: 'main', featureKey: 'accounting', enabled: true }, auth))).code).toBe('FEATURE_NOT_IN_PLAN');
    expect(body(await failure(svc.setOutletFeature({ outletId: 'main', featureKey: 'pos', enabled: false }, auth))).code).toBe('FEATURE_CORE');
    expect(body(await failure(svc.setOutletFeature({ outletId: 'main', featureKey: 'nope', enabled: false }, auth))).code).toBe('UNKNOWN_FEATURE');
    expect((await failure(svc.setOutletFeature({ outletId: 'elsewhere', featureKey: 'queue', enabled: false }, auth))).getStatus()).toBe(404);
  });
});

describe('SubscriptionService.request', () => {
  it('stores an upgrade request and raises a P3 PLAN_REQUEST alert', async () => {
    const { svc, repo, alerts } = setup();
    const out = await svc.request({ kind: 'UPGRADE', planKey: 'pro', note: 'Need accounting' }, auth);
    expect(out).toMatchObject({ kind: 'UPGRADE', planKey: 'pro', status: 'PENDING' });
    expect(repo.createRequest).toHaveBeenCalledWith(expect.objectContaining({ tenantId: 't1', requestedById: 'u1', kind: 'UPGRADE', planKey: 'pro', note: 'Need accounting' }));
    expect(alerts.raise).toHaveBeenCalledWith(expect.objectContaining({ tenantId: 't1', kind: 'PLAN_REQUEST', severity: 'P3' }));
    const arg = (alerts.raise.mock.calls[0] as unknown as [{ title: string }])[0];
    expect(arg.title).toContain('Hop House');
    expect(arg.title).toContain('pro');
  });

  it('accepts add-on and cycle requests', async () => {
    const { svc } = setup();
    await expect(svc.request({ kind: 'ADD_ADDON', addonKey: 'signage' }, auth)).resolves.toMatchObject({ addonKey: 'signage' });
    await expect(svc.request({ kind: 'CHANGE_CYCLE', cycle: 'YEARLY' }, auth)).resolves.toMatchObject({ cycle: 'YEARLY' });
  });

  it('validates the target of each kind', async () => {
    const { svc } = setup();
    expect(body(await failure(svc.request({ kind: 'UPGRADE' }, auth))).code).toBe('UNKNOWN_PLAN');
    expect(body(await failure(svc.request({ kind: 'DOWNGRADE', planKey: 'platinum' }, auth))).code).toBe('UNKNOWN_PLAN');
    expect(body(await failure(svc.request({ kind: 'ADD_ADDON', addonKey: 'unknown' }, auth))).code).toBe('UNKNOWN_ADDON');
    expect(body(await failure(svc.request({ kind: 'REMOVE_ADDON' }, auth))).code).toBe('UNKNOWN_ADDON');
    expect(body(await failure(svc.request({ kind: 'CHANGE_CYCLE' }, auth))).code).toBe('CYCLE_REQUIRED');
  });

  it('refuses the same request twice while one is pending', async () => {
    const { svc } = setup();
    await svc.request({ kind: 'UPGRADE', planKey: 'pro' }, auth);
    const e = await failure(svc.request({ kind: 'UPGRADE', planKey: 'pro' }, auth));
    expect(e.getStatus()).toBe(409);
    expect(body(e).code).toBe('REQUEST_PENDING');
    await expect(svc.request({ kind: 'UPGRADE', planKey: 'enterprise' }, auth)).resolves.toBeDefined();
  });

  it('works without the alert service', async () => {
    const { svc } = setup({}, { alerts: false });
    await expect(svc.request({ kind: 'UPGRADE', planKey: 'pro' }, auth)).resolves.toBeDefined();
  });
});

describe('SubscriptionService invoices', () => {
  it('lists invoices with money as 2 dp strings', async () => {
    const { svc } = setup();
    const [inv] = await svc.invoices(auth);
    expect(inv).toMatchObject({ number: 'SAAS/2026-27/0001', periodStart: '2026-12-10', periodEnd: '2027-01-09', total: '4481.64', igst: '0.00', status: 'ISSUED', paidAt: null });
  });

  it('renders the PDF through the platform service, 404 for another tenant, 501 without the service', async () => {
    const ok = setup();
    const file = await ok.svc.invoicePdfFor('i1', auth);
    expect(file.filename).toBe('SAAS-2026-27-0001.pdf');
    expect(file.body.toString()).toBe('%PDF-1.4');
    expect(ok.pdf.render).toHaveBeenCalledWith('i1');
    expect((await failure(ok.svc.invoicePdfFor('other', auth))).getStatus()).toBe(404);
    const none = setup({}, { pdf: false });
    expect((await failure(none.svc.invoicePdfFor('i1', auth))).getStatus()).toBe(501);
  });
});
