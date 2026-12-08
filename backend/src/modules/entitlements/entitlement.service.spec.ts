import { makeServices } from './entitlements-test-kit';
import { ENTITLEMENT_CACHE_MS } from './entitlement.service';
import { EntitlementsService } from './entitlements.service';

function endpoint(over: Parameters<typeof makeServices>[0] = {}) {
  const k = makeServices(over);
  const svc = new EntitlementsService(k.entitlements, k.limits, k.repo);
  return { ...k, svc, get: (outletId = 'main') => svc.forUser({ tenantId: 't1', outletId }) };
}

describe('EntitlementService', () => {
  it('check() returns ok, NOT_IN_PLAN and OFF_AT_OUTLET', async () => {
    const { entitlements } = makeServices({ toggles: [{ outletId: 'main', featureKey: 'queue', enabled: false }] });
    expect(await entitlements.check('t1', 'main', 'inventory')).toBe('ok');
    expect(await entitlements.check('t1', 'main', 'accounting')).toBe('NOT_IN_PLAN');
    expect(await entitlements.check('t1', 'main', 'queue')).toBe('OFF_AT_OUTLET');
    expect(await entitlements.check('t1', 'rooftop', 'queue')).toBe('ok');
    expect(await entitlements.check('t1', null, 'queue')).toBe('ok');
    expect(await entitlements.check('t1', 'main', 'pos')).toBe('ok'); // core
    expect(await entitlements.check('t1', 'main', 'unknown_feature')).toBe('NOT_IN_PLAN');
  });

  it('forTenant caches for 60 s, then reloads; invalidate(tenantId) and invalidate() clear it', async () => {
    const { entitlements, calls, advance } = makeServices();
    await entitlements.forTenant('t1');
    await entitlements.forTenant('t1');
    expect(calls.loadTenant).toBe(1);
    advance(ENTITLEMENT_CACHE_MS - 1);
    await entitlements.forTenant('t1');
    expect(calls.loadTenant).toBe(1);
    advance(2);
    await entitlements.forTenant('t1');
    expect(calls.loadTenant).toBe(2);
    entitlements.invalidate('t1');
    await entitlements.forTenant('t1');
    expect(calls.loadTenant).toBe(3);
    await entitlements.forTenant('t2');
    expect(calls.loadTenant).toBe(4);
    entitlements.invalidate(); // everything
    await entitlements.forTenant('t1');
    await entitlements.forTenant('t2');
    expect(calls.loadTenant).toBe(6);
  });

  it('shares one load between concurrent callers', async () => {
    const { entitlements, calls } = makeServices();
    await Promise.all([entitlements.forTenant('t1'), entitlements.forTenant('t1'), entitlements.forTenant('t1')]);
    expect(calls.loadTenant).toBe(1);
  });

  it('does not keep a failed load', async () => {
    const { entitlements, repo } = makeServices();
    let fail = true;
    const original = repo.loadTenant.bind(repo);
    repo.loadTenant = async (tenantId: string) => {
      if (fail) throw new Error('db down');
      return original(tenantId);
    };
    await expect(entitlements.forTenant('t1')).rejects.toThrow('db down');
    fail = false;
    await expect((await entitlements.forTenant('t1')).features.pos).toBe(true);
  });

  it('limit() is null for unlimited, the plan value otherwise, and 0 for a key the plan lacks', async () => {
    const growth = makeServices();
    expect(await growth.entitlements.limit('t1', 'users')).toBe(15);
    expect(await growth.entitlements.limit('t1', 'nothing')).toBe(0);
    const ent = makeServices({ planKey: 'enterprise' });
    expect(await ent.entitlements.limit('t1', 'users')).toBeNull();
    const none = makeServices({ noSubscription: true });
    expect(await none.entitlements.limit('t1', 'users')).toBeNull();
  });

  it('flagsFor applies stage, beta, tenant override and the kill switch, and is invalidated with the tenant', async () => {
    const k = makeServices({
      beta: true,
      flags: [
        { key: 'qr_ordering.v2', stage: 'BETA', killed: false },
        { key: 'printing.retry_v2', stage: 'ALL', killed: false },
        { key: 'x.internal', stage: 'INTERNAL', killed: false },
        { key: 'x.forced', stage: 'INTERNAL', killed: false },
        { key: 'x.killed', stage: 'ALL', killed: true },
      ],
      tenantFlags: [{ flagKey: 'x.forced', enabled: true }],
    });
    expect(await k.entitlements.flagsFor('t1')).toEqual({
      'qr_ordering.v2': true,
      'printing.retry_v2': true,
      'x.internal': false,
      'x.forced': true,
      'x.killed': false,
    });
    k.state.flags[0].killed = true;
    await k.entitlements.flagsFor('t1');
    expect(k.calls.flags).toBe(1); // cached
    k.entitlements.invalidate('t1');
    expect((await k.entitlements.flagsFor('t1'))['qr_ordering.v2']).toBe(false);
  });

  it('treats the default tenant as internal', async () => {
    const k = makeServices({ slug: 'default', flags: [{ key: 'x.internal', stage: 'INTERNAL', killed: false }] });
    expect((await k.entitlements.flagsFor('t1'))['x.internal']).toBe(true);
  });
});

describe('GET /entitlements', () => {
  it('returns status, mode, features with reason / inPlan / upgradeTo, limits and flags (Growth)', async () => {
    const { get } = endpoint({ users: 3, screens: 1, outlets: 1, usage: { whatsapp_messages: 120 }, flags: [{ key: 'printing.retry_v2', stage: 'ALL', killed: false }] });
    const out = await get();
    expect(out.status).toBe('ACTIVE');
    expect(out.mode).toBe('NORMAL');
    expect(out.banner).toBeNull();
    expect(out.features.pos).toEqual({ allowed: true, reason: null, inPlan: 'INCLUDED', upgradeTo: null });
    expect(out.features.inventory).toEqual({ allowed: true, reason: null, inPlan: 'INCLUDED', upgradeTo: null });
    expect(out.features.accounting).toEqual({ allowed: false, reason: 'NOT_IN_PLAN', inPlan: 'NONE', upgradeTo: 'pro' });
    expect(out.features.hr.upgradeTo).toBe('pro');
    expect(out.features.signage).toEqual({ allowed: false, reason: 'NOT_IN_PLAN', inPlan: 'ADDON', upgradeTo: 'pro' });
    expect(out.features.aggregators).toEqual({ allowed: false, reason: 'NOT_IN_PLAN', inPlan: 'ADDON', upgradeTo: 'enterprise' });
    expect(out.features.campaigns.upgradeTo).toBe('enterprise');
    expect(out.limits.users).toEqual({ limit: 15, used: 3 });
    expect(out.limits.screens).toEqual({ limit: 5, used: 1 });
    expect(out.limits.outlets).toEqual({ limit: 1, used: 1 });
    expect(out.limits.whatsapp_messages).toEqual({ limit: 5000, used: 120 });
    expect(out.flags).toEqual({ 'printing.retry_v2': true });
  });

  it('upgradeTo points at growth for a Starter tenant asking for inventory', async () => {
    const { get } = endpoint({ planKey: 'starter' });
    const out = await get();
    expect(out.features.inventory.upgradeTo).toBe('growth');
    expect(out.features.accounting.upgradeTo).toBe('pro');
    expect(out.features.pos.allowed).toBe(true);
  });

  it('shows an outlet-off feature as OFF_AT_OUTLET with no upgrade, only for that outlet', async () => {
    const { get } = endpoint({ toggles: [{ outletId: 'main', featureKey: 'queue', enabled: false }] });
    expect((await get('main')).features.queue).toEqual({ allowed: false, reason: 'OFF_AT_OUTLET', inPlan: 'INCLUDED', upgradeTo: null });
    expect((await get('rooftop')).features.queue.allowed).toBe(true);
  });

  it('an add-on makes the feature allowed (inPlan ADDON) and adds its limit delta', async () => {
    const { get } = endpoint({ addonKeys: [{ key: 'ai_assistant', quantity: 1 }] });
    const out = await get();
    expect(out.features.ai_assistant).toEqual({ allowed: true, reason: null, inPlan: 'ADDON', upgradeTo: null });
    expect(out.limits.ai_credits.limit).toBe(500);
  });

  it('unlimited plans report a null limit', async () => {
    const out = await endpoint({ planKey: 'enterprise', users: 40 }).get();
    expect(out.limits.users).toEqual({ limit: null, used: 40 });
    expect(Object.values(out.features).every((f) => f.allowed)).toBe(true);
  });

  it.each([
    ['PAST_DUE', 'NORMAL'],
    ['GRACE', 'NORMAL'],
    ['READ_ONLY', 'READ_ONLY'],
    ['SUSPENDED', 'SUSPENDED'],
  ] as const)('%s: mode %s with a banner carrying the oldest unpaid due date', async (status, mode) => {
    const due = new Date('2026-12-01T00:00:00Z');
    const out = await endpoint({ status, unpaidDueAt: due }).get();
    expect(out.status).toBe(status);
    expect(out.banner).toMatchObject({ kind: status, dueAt: due.toISOString() });
    expect(out.banner?.text.length).toBeGreaterThan(10);
    expect(out.mode).toBe(status === 'PAST_DUE' || status === 'GRACE' ? 'BANNER' : mode);
  });

  it('has no banner while trialling or active, and a CANCELLED tenant gets the suspended banner', async () => {
    expect((await endpoint({ status: 'TRIAL' }).get()).banner).toBeNull();
    const cancelled = await endpoint({ status: 'CANCELLED' }).get();
    expect(cancelled.mode).toBe('SUSPENDED');
    expect(cancelled.banner?.kind).toBe('SUSPENDED');
  });

  it('a new plan shows after invalidate (Growth to Pro unlocks accounting)', async () => {
    const k = endpoint();
    expect((await k.get()).features.accounting.allowed).toBe(false);
    k.state.planKey = 'pro';
    k.entitlements.invalidate('t1');
    const out = await k.get();
    expect(out.features.accounting).toEqual({ allowed: true, reason: null, inPlan: 'INCLUDED', upgradeTo: null });
  });

  it('reports a tenant without a subscription row as active with everything allowed', async () => {
    const out = await endpoint({ noSubscription: true }).get();
    expect(out.status).toBe('ACTIVE');
    expect(out.mode).toBe('NORMAL');
    expect(out.features.accounting.allowed).toBe(true);
    expect(out.limits).toEqual({});
  });
});
