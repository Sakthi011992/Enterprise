import { Prisma } from '@prisma/client';

/**
 * Pure helpers of the platform module (Phase 11 S-B): prices of a subscription, invoice numbering, flag rollback rules,
 * MRR history from invoices. No I/O. The shared SaaS maths (proration, tax, dunning, periods) stays in
 * `modules/saas/saas-math.ts`.
 */
type Dec = Prisma.Decimal;
type Num = Dec | number | string;

const D = (v: Num): Dec => new Prisma.Decimal(v);
const ZERO = D(0);
const round2 = (v: Dec): Dec => v.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);
const DAY_MS = 86_400_000;

export type CycleName = 'MONTHLY' | 'YEARLY';

export interface PricedSubscription {
  cycle: CycleName;
  customPrice: Num | null;
  plan: { priceMonthly: Num | null; priceYearly: Num | null };
  addons: { quantity: number; addon: { priceMonthly: Num; priceYearly: Num } }[];
}

/** Plan price for the cycle: customPrice when set, else the plan column; null (custom, nothing set) counts as 0. */
export function planPrice(sub: Pick<PricedSubscription, 'cycle' | 'customPrice' | 'plan'>, cycle: CycleName = sub.cycle): Dec {
  if (sub.customPrice !== null && sub.customPrice !== undefined) return round2(D(sub.customPrice));
  const raw = cycle === 'YEARLY' ? sub.plan.priceYearly : sub.plan.priceMonthly;
  return raw === null || raw === undefined ? ZERO : round2(D(raw));
}

/** Add-ons total for the cycle: price x quantity, each line rounded. */
export function addonsPrice(addons: PricedSubscription['addons'], cycle: CycleName): Dec {
  return round2(
    addons.reduce((sum, a) => sum.add(round2(D(cycle === 'YEARLY' ? a.addon.priceYearly : a.addon.priceMonthly).mul(a.quantity))), ZERO),
  );
}

/** What the tenant pays per period of its own cycle: plan (or custom price) + add-ons, before coupon and GST. */
export function subscriptionPrice(sub: PricedSubscription): Dec {
  return round2(planPrice(sub).add(addonsPrice(sub.addons, sub.cycle)));
}

/** Monthly equivalent of a per-cycle price (yearly / 12), 2 dp. */
export function monthlyEquivalent(cycle: CycleName, price: Num): Dec {
  return round2(cycle === 'YEARLY' ? D(price).div(12) : D(price));
}

/** Statuses of a tenant that is billed and still has access (counted as paying when the price is above 0). */
export const PAYING_STATUSES = ['ACTIVE', 'PAST_DUE', 'GRACE', 'READ_ONLY'] as const;
export const isPayingStatus = (status: string): boolean => (PAYING_STATUSES as readonly string[]).includes(status);

/** The next number of a financial year given the numbers already used. Non-numeric tails (demo rows) are ignored. */
export function nextInvoiceSeq(existing: string[], fy: string): number {
  const prefix = `SAAS/${fy}/`;
  let max = 0;
  for (const n of existing) {
    if (!n.startsWith(prefix)) continue;
    const tail = n.slice(prefix.length);
    if (/^\d+$/.test(tail)) max = Math.max(max, Number(tail));
  }
  return max + 1;
}

export const invoiceNumber = (fy: string, seq: number): string => `SAAS/${fy}/${String(seq).padStart(4, '0')}`;

/** Error percentage with 2 dp, or null without events. */
export function errorPct(errors: number, total: number): number | null {
  if (total <= 0) return null;
  return Math.round((errors / total) * 10_000) / 100;
}

export const ROLLBACK_MIN_EVENTS = 50;

/** Roll back when at least `minEvents` events were seen and the error percentage is above the threshold. */
export function shouldRollback(stats: { errors: number; total: number }, thresholdPct: number, minEvents = ROLLBACK_MIN_EVENTS): boolean {
  if (stats.total < minEvents) return false;
  const pct = errorPct(stats.errors, stats.total);
  return pct !== null && pct > thresholdPct;
}

const STAGE_RANK: Record<string, number> = { OFF: 0, INTERNAL: 1, BETA: 2, PERCENT_25: 3, ALL: 4 };

/** The stage a rollback goes to: the previous stage when it is lower than the current one, else INTERNAL. */
export function rollbackStage(current: string, previous: string | null): string {
  if (previous && STAGE_RANK[previous] !== undefined && STAGE_RANK[previous] < STAGE_RANK[current] && previous !== 'OFF') return previous;
  return 'INTERNAL';
}

export const isRollbackCandidate = (stage: string): boolean => stage === 'BETA' || stage === 'PERCENT_25';

/** 'YYYY-MM-DD' plus `n` days (UTC calendar arithmetic). */
export function addDaysIso(iso: string, n: number): string {
  return new Date(Date.parse(`${iso}T00:00:00.000Z`) + n * DAY_MS).toISOString().slice(0, 10);
}

export const isoDay = (d: Date): string => d.toISOString().slice(0, 10);

/** Month keys 'YYYY-MM', oldest first, ending with the month of `today` ('YYYY-MM-DD'). */
export function monthKeys(today: string, months: number): string[] {
  const y = Number(today.slice(0, 4));
  const m = Number(today.slice(5, 7)) - 1;
  const out: string[] = [];
  for (let i = months - 1; i >= 0; i--) {
    const total = y * 12 + m - i;
    const yy = Math.floor(total / 12);
    out.push(`${yy}-${String(total - yy * 12 + 1).padStart(2, '0')}`);
  }
  return out;
}

export interface InvoiceForMrr {
  tenantId: string;
  status: string;
  periodStart: Date;
  periodEnd: Date;
  lines: unknown;
}

const RECURRING = new Set(['PLAN', 'ADDON', 'COUPON']);

/**
 * Recurring revenue per month recognised from invoices: an invoice's PLAN, ADDON and COUPON lines, divided by the
 * months its period covers (a yearly invoice counts 1/12 in each of its 12 months), added to every month it covers.
 * Proration and void invoices are ignored. `payers` is the number of tenants with a positive amount in the month.
 */
export function mrrHistory(invoices: InvoiceForMrr[], keys: string[]): Map<string, { mrr: Dec; payers: number }> {
  const out = new Map<string, { mrr: Dec; tenants: Map<string, Dec> }>();
  for (const k of keys) out.set(k, { mrr: ZERO, tenants: new Map() });
  for (const inv of invoices) {
    if (inv.status === 'VOID' || inv.status === 'DRAFT') continue;
    const lines = Array.isArray(inv.lines) ? (inv.lines as { kind?: string; amount?: string | number }[]) : [];
    const recurring = lines.filter((l) => l.kind && RECURRING.has(l.kind)).reduce((s, l) => s.add(D(l.amount ?? 0)), ZERO);
    if (recurring.lte(0)) continue;
    const days = Math.round((inv.periodEnd.getTime() - inv.periodStart.getTime()) / DAY_MS) + 1;
    const span = Math.max(1, Math.round(days / 30.4375));
    const perMonth = recurring.div(span);
    const startKey = isoDay(inv.periodStart).slice(0, 7);
    const startTotal = Number(startKey.slice(0, 4)) * 12 + Number(startKey.slice(5, 7)) - 1;
    for (let i = 0; i < span; i++) {
      const total = startTotal + i;
      const yy = Math.floor(total / 12);
      const key = `${yy}-${String(total - yy * 12 + 1).padStart(2, '0')}`;
      const slot = out.get(key);
      if (!slot) continue;
      slot.mrr = slot.mrr.add(perMonth);
      slot.tenants.set(inv.tenantId, (slot.tenants.get(inv.tenantId) ?? ZERO).add(perMonth));
    }
  }
  const result = new Map<string, { mrr: Dec; payers: number }>();
  for (const [k, v] of out) result.set(k, { mrr: round2(v.mrr), payers: [...v.tenants.values()].filter((x) => x.gt(0)).length });
  return result;
}

/** Percentage change old -> new, 1 dp; 0 when there is no old value. */
export function pctChange(current: Num, previous: Num): number {
  const p = D(previous);
  if (p.lte(0)) return 0;
  return Math.round(D(current).sub(p).div(p).mul(1000).toNumber()) / 10;
}

/** Upgrade rank of a plan price: custom (null) ranks above every priced plan. */
export const planRank = (priceMonthly: Num | null): number => (priceMonthly === null ? Number.POSITIVE_INFINITY : D(priceMonthly).toNumber());

/** Money as the API sends it: a string with 2 dp. */
export const money = (v: Num): string => round2(D(v)).toFixed(2);

const dayMs = (iso: string): number => Date.parse(`${iso}T00:00:00.000Z`);

/** Days left in a period counting the change day, and the period length (the same rule `proration` prices by). */
export function periodDays(periodStart: string, periodEnd: string, changeDate: string): { left: number; total: number } {
  const total = Math.round((dayMs(periodEnd) - dayMs(periodStart)) / DAY_MS) + 1;
  const left = Math.min(total, Math.max(0, Math.round((dayMs(periodEnd) - dayMs(changeDate)) / DAY_MS) + 1));
  return { left, total };
}

/** Lower-case, dash-separated slug of a name ('Hop House!' -> 'hop-house'); 'tenant' when nothing is left. */
export function slugify(name: string): string {
  const s = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 60);
  return s || 'tenant';
}

/**
 * A limit for display: the tenant override when one exists (null = unlimited), else the plan value plus add-on deltas
 * x quantity (unlimited stays unlimited).
 */
export function limitFor(
  key: string,
  planLimits: { key: string; value: number | null }[],
  addons: { quantity: number; limitDeltas: unknown }[],
  overrides: { key: string; value: number | null }[],
): number | null {
  const o = overrides.find((x) => x.key === key);
  if (o) return o.value;
  const base = planLimits.find((x) => x.key === key);
  if (base && base.value === null) return null;
  let total = base?.value ?? 0;
  for (const a of addons) {
    const deltas = (a.limitDeltas && typeof a.limitDeltas === 'object' ? a.limitDeltas : {}) as Record<string, number>;
    if (typeof deltas[key] === 'number') total += deltas[key] * a.quantity;
  }
  return total;
}
