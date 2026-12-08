import { CatalogService } from './catalog.service';
import { codeOf, fakeAudit, fakeHooks, fakeNotifier, day } from '../platform-test-kit';

const plan = (over: any) => ({ id: 'x', key: 'growth', version: 1, name: 'Growth', priceMonthly: '2999.00', priceYearly: '29990.00', isPublic: true, publishedAt: day('2026-01-01'), notes: null, features: [], limits: [], ...over });

class FakeCatalogRepo {
  plans: any[] = [plan({ id: 'g1' })];
  subs: any[] = [];
  created: any[] = [];
  updated: any[] = [];
  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  features = async () => [{ key: 'pos' }, { key: 'inventory' }, { key: 'queue' }];
  allPlans = async () => [...this.plans];
  plansByKey = async (key: string) => this.plans.filter((p) => p.key === key).sort((a, b) => b.version - a.version);
  addons = async () => [];
  subscriberCounts = async () => new Map<string, number>();
  createDraft = async (_tx: unknown, key: string, version: number, data: any) => {
    this.created.push({ key, version, data });
    this.plans.push(plan({ id: `d${version}`, key, version, publishedAt: null, name: data.name, priceMonthly: String(data.priceMonthly) }));
    return `d${version}`;
  };
  updateDraft = async (_tx: unknown, id: string, data: any) => {
    this.updated.push({ id, data });
    Object.assign(this.plans.find((p) => p.id === id), { name: data.name, priceMonthly: String(data.priceMonthly) });
  };
  publish = async (_tx: unknown, id: string, _u: string, now: Date) => Object.assign(this.plans.find((p) => p.id === id), { publishedAt: now });
  subscriptionsOnOtherVersions = async (_tx: unknown, key: string, except: string) =>
    this.subs.filter((s) => s.planKey === key && s.planId !== except && s.status !== 'CANCELLED').map((s) => ({ ...s, pendingKey: s.pendingKey ?? null }));
  setPendingPlan = async (_tx: unknown, id: string, planId: string) => (this.subs.find((s) => s.id === id).pendingPlanId = planId);
}

const body = { name: 'Growth', priceMonthly: 3499, priceYearly: 34990, features: [{ key: 'pos', mode: 'INCLUDED' as const }], limits: [{ key: 'users', value: 15 }], notes: 'Price rise' };

function setup() {
  const repo = new FakeCatalogRepo();
  const notifier = fakeNotifier();
  const hooks = fakeHooks();
  const svc = new CatalogService(repo as any, notifier, fakeAudit(), hooks);
  return { svc, repo, notifier, hooks };
}

describe('plan draft and publish', () => {
  it('a draft becomes version 2 without touching version 1; saving again updates the same draft', async () => {
    const s = setup();
    const d: any = await s.svc.putDraft('growth', body, { id: 'u1' });
    expect(s.repo.created).toHaveLength(1);
    expect(d).toMatchObject({ version: 2, isDraft: true, priceMonthly: '3499.00' });
    await s.svc.putDraft('growth', { ...body, priceMonthly: 3599 }, { id: 'u1' });
    expect(s.repo.created).toHaveLength(1);
    expect(s.repo.updated).toHaveLength(1);
    expect(s.repo.plans.find((p) => p.id === 'g1').priceMonthly).toBe('2999.00');
  });

  it('rejects unknown features/limits and a missing plan', async () => {
    const s = setup();
    expect((await codeOf(s.svc.putDraft('growth', { ...body, features: [{ key: 'nope', mode: 'INCLUDED' }] }, { id: 'u' }))).code).toBe('UNKNOWN_FEATURE');
    expect((await codeOf(s.svc.putDraft('growth', { ...body, limits: [{ key: 'nope', value: 1 }] }, { id: 'u' }))).code).toBe('UNKNOWN_LIMIT');
    expect((await codeOf(s.svc.putDraft('zzz', body, { id: 'u' }))).code).toBe('PLAN_NOT_FOUND');
    expect((await codeOf(s.svc.publish('growth', { id: 'u' }))).code).toBe('NO_DRAFT');
  });

  it('publish: version 2 goes live, old subscriptions get pendingPlanId and a 30-day notice; one already moving to another plan is left alone', async () => {
    const s = setup();
    s.repo.subs = [
      { id: 's1', tenantId: 't1', planKey: 'growth', planId: 'g1', status: 'ACTIVE', pendingPlanId: null, currentPeriodEnd: day('2027-01-09') },
      { id: 's2', tenantId: 't2', planKey: 'growth', planId: 'g1', status: 'ACTIVE', pendingPlanId: 'starter-1', pendingKey: 'starter', currentPeriodEnd: day('2027-01-20') },
      { id: 's3', tenantId: 't3', planKey: 'growth', planId: 'g1', status: 'CANCELLED', pendingPlanId: null, currentPeriodEnd: day('2027-01-20') },
    ];
    await s.svc.putDraft('growth', body, { id: 'u1' });
    const out = await s.svc.publish('growth', { id: 'u1' });
    expect(out).toMatchObject({ version: 2, affectedSubscriptions: 1 });
    expect(s.repo.plans.find((p) => p.id === 'd2').publishedAt).toBeTruthy();
    expect(s.repo.subs.map((x) => x.pendingPlanId)).toEqual(['d2', 'starter-1', null]);
    expect(s.notifier.notify).toHaveBeenCalledTimes(1);
    expect((s.notifier.notify.mock.calls[0] as any[])[0]).toBe('t1');
    expect((s.notifier.notify.mock.calls[0] as any[])[2]).toContain('30 days');
    expect(s.hooks.invalidate).toHaveBeenCalledWith();
    expect((await s.svc.versions('growth')).map((v: any) => [v.version, v.isDraft])).toEqual([[2, false], [1, false]]);
  });

  it('coupons need exactly one of percentOff and amountOff and a unique code', async () => {
    const s = setup();
    (s.repo as any).findCoupon = async () => null;
    (s.repo as any).createCoupon = async (d: any) => ({ id: 'c', ...d });
    expect((await codeOf(s.svc.createCoupon({ code: 'abc', cycles: 1 } as any, { id: 'u' }))).code).toBe('COUPON_INVALID');
    expect((await codeOf(s.svc.createCoupon({ code: 'abc', cycles: 1, percentOff: 10, amountOff: 5 } as any, { id: 'u' }))).code).toBe('COUPON_INVALID');
    expect(await s.svc.createCoupon({ code: 'abc', cycles: 2, percentOff: 10 } as any, { id: 'u' })).toMatchObject({ code: 'ABC', percentOff: 10 });
  });
});
