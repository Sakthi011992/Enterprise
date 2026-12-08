import { PlatformConfig } from './platform-config';

/** Shared fakes for the platform specs (in-memory stand-ins that mirror the real repository filters). */
export const day = (iso: string): Date => new Date(`${iso}T00:00:00.000Z`);

export const GROWTH_1: any = { id: 'p-g1', key: 'growth', version: 1, name: 'Growth', priceMonthly: '2999.00', priceYearly: '29990.00', publishedAt: new Date('2026-01-01') };
export const PRO_1: any = { id: 'p-p1', key: 'pro', version: 1, name: 'Pro', priceMonthly: '5999.00', priceYearly: '59990.00', publishedAt: new Date('2026-01-01') };
export const ENT_1: any = { id: 'p-e1', key: 'enterprise', version: 1, name: 'Enterprise', priceMonthly: null, priceYearly: null, publishedAt: new Date('2026-01-01') };
export const AI_ADDON: any = { id: 'a-ai', key: 'ai_assistant', name: 'AI Assistant', featureKeys: ['ai_assistant'], limitDeltas: { ai_credits: 500 }, priceMonthly: '799.00', priceYearly: '7990.00', stackable: false, isActive: true };

export function config(env: Record<string, string> = {}): PlatformConfig {
  return new PlatformConfig({ get: (k: string) => env[k] } as any);
}

export function subscription(over: Record<string, any> = {}): any {
  return {
    id: 's1',
    tenantId: 't1',
    planId: GROWTH_1.id,
    plan: GROWTH_1,
    cycle: 'MONTHLY',
    status: 'ACTIVE',
    trialEndsAt: null,
    currentPeriodStart: day('2026-12-10'),
    currentPeriodEnd: day('2027-01-09'),
    customPrice: null,
    couponId: null,
    couponCyclesLeft: null,
    pendingPlanId: null,
    pendingCycle: null,
    statusChangedAt: day('2026-12-10'),
    cancelledAt: null,
    addons: [],
    ...over,
  };
}

export class Store {
  subs: any[] = [];
  plans: any[] = [GROWTH_1, PRO_1, ENT_1];
  invoices: any[] = [];
  coupons: any[] = [];
  addons: any[] = [AI_ADDON];
  private seq = 0;
  nextId = (p: string) => `${p}${++this.seq}`;
}

export class FakeTenantsRepo {
  constructor(private s: Store) {}
  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  subscriptions = async () => this.s.subs.map((x) => ({ ...x }));
  subscriptionFor = async (tenantId: string) => {
    const r = this.s.subs.find((x) => x.tenantId === tenantId);
    return r ? { ...r } : null;
  };
  updateSubscription = async (_tx: unknown, id: string, data: any) => Object.assign(this.s.subs.find((x) => x.id === id), data);
  replaceAddons = async (_tx: unknown, id: string, rows: { addonId: string; quantity: number }[]) => {
    const sub = this.s.subs.find((x) => x.id === id);
    sub.addons = rows.map((r) => ({ quantity: r.quantity, addon: this.s.addons.find((a) => a.id === r.addonId) }));
  };
  findPlanById = async (id: string) => this.s.plans.find((p) => p.id === id) ?? null;
  findPlanByKeyLatestPublished = async (key: string) =>
    this.s.plans.filter((p) => p.key === key && p.publishedAt).sort((a, b) => b.version - a.version)[0] ?? null;
  findAddonByKey = async (key: string) => this.s.addons.find((a) => a.key === key) ?? null;
  findCouponByCode = async (code: string) => this.s.coupons.find((c) => c.code === code) ?? null;
  findCouponById = async (id: string) => this.s.coupons.find((c) => c.id === id) ?? null;
  profileFor = async () => ({ stateCode: '33', gstin: null });
  tenantNames = async () => [];
}

export class FakeBillingRepo {
  constructor(private s: Store) {}
  numbersInYear = async (_tx: unknown, fy: string) => this.s.invoices.filter((i) => i.number.startsWith(`SAAS/${fy}/`)).map((i) => i.number);
  createInvoice = async (_tx: unknown, data: any) => {
    const row = { id: this.s.nextId('inv'), paidAt: null, paymentRef: null, paymentMethod: null, ...data };
    this.s.invoices.push(row);
    return row;
  };
  find = async (id: string) => this.s.invoices.find((i) => i.id === id) ?? null;
  markPaid = async (id: string, d: any) => {
    const i = this.s.invoices.find((x) => x.id === id && ['ISSUED', 'OVERDUE'].includes(x.status));
    if (!i) return 0;
    Object.assign(i, { status: 'PAID', ...d });
    return 1;
  };
  markVoid = async (id: string) => {
    const i = this.s.invoices.find((x) => x.id === id && ['ISSUED', 'OVERDUE'].includes(x.status));
    if (!i) return 0;
    i.status = 'VOID';
    return 1;
  };
  oldestUnpaidDue = async (tenantId: string) => {
    const due = this.s.invoices.filter((i) => i.tenantId === tenantId && ['ISSUED', 'OVERDUE'].includes(i.status)).map((i) => i.dueAt.getTime());
    return due.length ? new Date(Math.min(...due)) : null;
  };
  markOverdue = async (tenantId: string, now: Date) => {
    let n = 0;
    for (const i of this.s.invoices) if (i.tenantId === tenantId && i.status === 'ISSUED' && i.dueAt < now) (i.status = 'OVERDUE'), n++;
    return n;
  };
  rollPeriod = async (_tx: unknown, id: string, from: Date, data: any) => {
    const sub = this.s.subs.find((x) => x.id === id && x.currentPeriodEnd.getTime() === from.getTime());
    if (!sub) return 0;
    Object.assign(sub, data);
    return 1;
  };
}

export const fakeNotifier = () => ({ notify: jest.fn(async () => undefined) }) as any;
export const fakeAudit = () => ({ log: jest.fn(async () => undefined) }) as any;
export const fakeHooks = () => ({ invalidate: jest.fn(async () => undefined), raiseAlert: jest.fn(async () => undefined) }) as any;

export async function codeOf(p: Promise<unknown>): Promise<{ status: number; code?: string }> {
  try {
    await p;
  } catch (e) {
    const ex = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: ex.getStatus?.() ?? 0, code: ex.getResponse?.()?.code };
  }
  throw new Error('expected the call to fail');
}
