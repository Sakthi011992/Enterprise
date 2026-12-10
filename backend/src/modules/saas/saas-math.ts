import { createHash } from 'node:crypto';
import { Prisma } from '@prisma/client';
import { gstSplit } from '../multi-outlet/multi-outlet-math';

/**
 * Pure SaaS maths (docs/phase-11/PLAN.md 2.3): entitlements, subscription lifecycle, billing, usage, monitoring
 * consent, incident detection and the statistical forecast. Money is Decimal, rounded half-up to 2 dp per line. No I/O
 * and no Nest imports, so everything here is unit-tested to 100 %.
 */
type Dec = Prisma.Decimal;
type Num = Dec | number | string;

const D = (v: Num): Dec => new Prisma.Decimal(v);
const ZERO = D(0);
const HALF_UP = Prisma.Decimal.ROUND_HALF_UP;
const round2 = (v: Dec): Dec => v.toDecimalPlaces(2, HALF_UP);
const DAY_MS = 86_400_000;

// ---------------------------------------------------------------------------------------------------------------------
// Entitlements
// ---------------------------------------------------------------------------------------------------------------------

export type FeatureMode = 'INCLUDED' | 'ADDON';

export interface EntitlementInput {
  plan: {
    features: { key: string; mode: FeatureMode }[];
    /** value null = unlimited. */
    limits: { key: string; value: number | null }[];
  };
  addons: { featureKeys: string[]; limitDeltas: Record<string, number> | null; quantity: number }[];
  /** `until` null = no end date; an override stops counting at `until`. */
  overrides: { featureKey: string; enabled: boolean; until: Date | null }[];
  limitOverrides: { key: string; value: number | null }[];
  catalog: { key: string; core: boolean; dependsOn: string[] }[];
  now: Date;
}

export interface Entitlements {
  features: Record<string, boolean>;
  /** null = unlimited. */
  limits: Record<string, number | null>;
}

/**
 * What a tenant may use. Core features are always on. A plan feature in ADDON mode is off unless an add-on lists it
 * (an add-on that lists a feature the plan does not have turns it on too). An override wins until its `until`, but never
 * switches a core feature off. A feature whose dependency is off is off (checked until stable). Limits: the plan value,
 * plus every add-on delta times its quantity (unlimited stays unlimited; a key the plan lacks starts at 0), then a limit
 * override replaces the result (null = unlimited). Only catalog features appear in `features`.
 */
export function resolveEntitlements(i: EntitlementInput): Entitlements {
  const planMode = new Map(i.plan.features.map((f) => [f.key, f.mode] as const));
  const addonKeys = new Set(i.addons.flatMap((a) => a.featureKeys));
  const features: Record<string, boolean> = {};
  for (const f of i.catalog) {
    const mode = planMode.get(f.key);
    features[f.key] = f.core || addonKeys.has(f.key) || mode === 'INCLUDED';
  }
  for (const o of i.overrides) {
    const def = i.catalog.find((f) => f.key === o.featureKey);
    if (!def) continue;
    const active = o.until === null || o.until.getTime() > i.now.getTime();
    if (active) features[o.featureKey] = def.core ? true : o.enabled;
  }
  for (let pass = 0; pass < i.catalog.length; pass++) {
    let changed = false;
    for (const f of i.catalog) {
      if (f.core || !features[f.key]) continue;
      if (f.dependsOn.some((dep) => features[dep] !== true)) {
        features[f.key] = false;
        changed = true;
      }
    }
    if (!changed) break;
  }

  const limits: Record<string, number | null> = {};
  for (const l of i.plan.limits) limits[l.key] = l.value;
  for (const a of i.addons) {
    for (const [key, delta] of Object.entries(a.limitDeltas ?? {})) {
      const base = key in limits ? limits[key] : 0;
      limits[key] = base === null ? null : base + delta * a.quantity;
    }
  }
  for (const o of i.limitOverrides) limits[o.key] = o.value;
  return { features, limits };
}

export type OutletDecision = 'ok' | 'NOT_IN_PLAN' | 'OFF_AT_OUTLET';

/** The plan decides first (NOT_IN_PLAN, also for an unknown key), then the outlet toggle (only an explicit false). */
export function outletAllowed(features: Record<string, boolean>, outletToggles: Record<string, boolean>, key: string): OutletDecision {
  if (features[key] !== true) return 'NOT_IN_PLAN';
  if (outletToggles[key] === false) return 'OFF_AT_OUTLET';
  return 'ok';
}

export type FlagStageName = 'OFF' | 'INTERNAL' | 'BETA' | 'PERCENT_25' | 'ALL';

/** FNV-1a 32-bit over the UTF-8 bytes of `tenantId + flagKey`, modulo 100. Stable across runs and machines. */
export function flagBucket(tenantId: string, flagKey: string): number {
  let hash = 0x811c9dc5;
  for (const byte of Buffer.from(tenantId + flagKey, 'utf8')) {
    hash ^= byte;
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash % 100;
}

/**
 * Whether a release flag is on for a tenant. The kill switch beats everything. Then a per-tenant override (true or
 * false) beats the stage. Stages widen step by step: INTERNAL = internal tenants, BETA = beta tenants and internal,
 * PERCENT_25 = also 25 % of tenants (stable hash of tenantId + flag key), ALL = everyone, OFF = nobody.
 * `flag.key` is needed for PERCENT_25 (an empty key hashes the tenant id alone).
 */
export function flagOn(
  flag: { key?: string; stage: FlagStageName; killed: boolean },
  tenant: { id: string; isBeta: boolean; override: boolean | null },
  isInternal: boolean,
): boolean {
  if (flag.killed) return false;
  if (tenant.override !== null) return tenant.override;
  switch (flag.stage) {
    case 'ALL':
      return true;
    case 'PERCENT_25':
      return isInternal || tenant.isBeta || flagBucket(tenant.id, flag.key ?? '') < 25;
    case 'BETA':
      return isInternal || tenant.isBeta;
    case 'INTERNAL':
      return isInternal;
    default:
      return false;
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Subscription lifecycle
// ---------------------------------------------------------------------------------------------------------------------

export type SubscriptionStatusName = 'TRIAL' | 'ACTIVE' | 'PAST_DUE' | 'GRACE' | 'READ_ONLY' | 'SUSPENDED' | 'CANCELLED';

/** Days after the earliest unpaid invoice's due date at which each step starts. */
export const DUNNING = { pastDue: 1, grace: 7, readOnly: 14, suspend: 30 };

const DUNNING_STATES: readonly SubscriptionStatusName[] = ['PAST_DUE', 'GRACE', 'READ_ONLY', 'SUSPENDED'];

/**
 * The status the dunning job moves a subscription to. CANCELLED never changes. With the oldest unpaid invoice `days`
 * (whole days, floor) past its due date: >= suspend gives SUSPENDED, >= readOnly READ_ONLY, >= grace GRACE,
 * >= pastDue PAST_DUE. Before that (or with nothing unpaid) a dunning status goes back to ACTIVE and any other status
 * (TRIAL, ACTIVE) stays as it is.
 */
export function dunningStatus(
  current: SubscriptionStatusName,
  oldestUnpaidDueAt: Date | null,
  now: Date,
  cfg: typeof DUNNING = DUNNING,
): SubscriptionStatusName {
  if (current === 'CANCELLED') return current;
  if (oldestUnpaidDueAt) {
    const days = Math.floor((now.getTime() - oldestUnpaidDueAt.getTime()) / DAY_MS);
    if (days >= cfg.suspend) return 'SUSPENDED';
    if (days >= cfg.readOnly) return 'READ_ONLY';
    if (days >= cfg.grace) return 'GRACE';
    if (days >= cfg.pastDue) return 'PAST_DUE';
  }
  return DUNNING_STATES.includes(current) ? 'ACTIVE' : current;
}

/** A trial runs until `trialEndsAt` (exclusive); after that, unpaid, the tenant is read-only. No end date = TRIAL. */
export function trialStatus(trialEndsAt: Date | null, now: Date): 'TRIAL' | 'READ_ONLY' {
  if (trialEndsAt === null) return 'TRIAL';
  return now.getTime() < trialEndsAt.getTime() ? 'TRIAL' : 'READ_ONLY';
}

export type AppMode = 'NORMAL' | 'BANNER' | 'READ_ONLY' | 'SUSPENDED';

/** TRIAL and ACTIVE are normal, PAST_DUE and GRACE show a banner, READ_ONLY blocks writes, SUSPENDED and CANCELLED keep sign-in, billing and export only. */
export function modeFor(status: SubscriptionStatusName): AppMode {
  switch (status) {
    case 'PAST_DUE':
    case 'GRACE':
      return 'BANNER';
    case 'READ_ONLY':
      return 'READ_ONLY';
    case 'SUSPENDED':
    case 'CANCELLED':
      return 'SUSPENDED';
    default:
      return 'NORMAL';
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Billing
// ---------------------------------------------------------------------------------------------------------------------

export type BillingCycleName = 'MONTHLY' | 'YEARLY';

const ISO_DATE = /^(\d{4})-(\d{2})-(\d{2})$/;

function parseIso(date: string): number {
  const m = ISO_DATE.exec(date);
  if (!m) throw new Error(`Invalid date "${date}", expected YYYY-MM-DD`);
  return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
}

const toIso = (ms: number): string => new Date(ms).toISOString().slice(0, 10);

function daysInMonth(year: number, month0: number): number {
  return new Date(Date.UTC(year, month0 + 1, 0)).getUTCDate();
}

/** `start` plus `months` calendar months, the day clamped to the length of the target month (31 Jan + 1 = 28 Feb). */
function addMonths(startMs: number, months: number): number {
  const s = new Date(startMs);
  const total = s.getUTCFullYear() * 12 + s.getUTCMonth() + months;
  const year = Math.floor(total / 12);
  const month0 = total - year * 12;
  return Date.UTC(year, month0, Math.min(s.getUTCDate(), daysInMonth(year, month0)));
}

/** A billing period from `start` ('YYYY-MM-DD'): monthly ends the day before the same day next month, yearly the day before the same day next year. */
export function periodFor(cycle: BillingCycleName, start: string): { start: string; end: string } {
  const startMs = parseIso(start);
  const nextMs = addMonths(startMs, cycle === 'YEARLY' ? 12 : 1);
  return { start, end: toIso(nextMs - DAY_MS) };
}

export type InvoiceLineKind = 'PLAN' | 'ADDON' | 'PRORATION_CREDIT' | 'PRORATION_CHARGE' | 'COUPON';

export interface InvoiceLine {
  kind: InvoiceLineKind;
  description: string;
  /** Negative for credits and coupons. */
  amount: Dec;
}

export interface InvoiceCoupon {
  code: string;
  percentOff?: Num | null;
  amountOff?: Num | null;
}

const cycleWord = (cycle: BillingCycleName): string => (cycle === 'YEARLY' ? 'yearly' : 'monthly');

/**
 * The lines of a renewal invoice. `plan.price` and every add-on `price` are the price for `cycle` (the caller picks the
 * monthly or yearly column), add-ons are price x quantity (default 1), each rounded half-up to 2 dp. A coupon adds one
 * negative line: percentOff of the lines above (rounded) or amountOff, never more than those lines add up to. A coupon
 * with neither value, or a zero discount, adds no line. A plan price of null (custom, nothing set) gives no plan line.
 */
export function invoiceLines(
  plan: { name: string; price: Num | null },
  addons: { name: string; price: Num; quantity?: number }[],
  coupon: InvoiceCoupon | null,
  cycle: BillingCycleName,
): InvoiceLine[] {
  const lines: InvoiceLine[] = [];
  if (plan.price !== null) {
    lines.push({ kind: 'PLAN', description: `${plan.name} plan (${cycleWord(cycle)})`, amount: round2(D(plan.price)) });
  }
  for (const a of addons) {
    const qty = a.quantity ?? 1;
    lines.push({
      kind: 'ADDON',
      description: qty === 1 ? `${a.name} add-on (${cycleWord(cycle)})` : `${a.name} add-on x ${qty} (${cycleWord(cycle)})`,
      amount: round2(D(a.price).mul(qty)),
    });
  }
  if (coupon) {
    const gross = lines.reduce((sum, l) => sum.add(l.amount), ZERO);
    let off = ZERO;
    if (coupon.percentOff !== null && coupon.percentOff !== undefined) off = round2(gross.mul(D(coupon.percentOff)).div(100));
    else if (coupon.amountOff !== null && coupon.amountOff !== undefined) off = round2(D(coupon.amountOff));
    if (off.gt(gross)) off = gross;
    if (off.gt(0)) lines.push({ kind: 'COUPON', description: `Coupon ${coupon.code}`, amount: off.neg() });
  }
  return lines;
}

/** Sum of the line amounts, 2 dp. */
export function invoiceSubtotal(lines: { amount: Dec }[]): Dec {
  return round2(lines.reduce((sum, l) => sum.add(l.amount), ZERO));
}

const asDay = (d: Date | string): number => (typeof d === 'string' ? parseIso(d) : Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));

/**
 * A mid-cycle plan change. `oldPrice` and `newPrice` are the full-period prices. The days left in the period count
 * the change day (period 10 Dec to 9 Jan, change on 20 Dec: 21 of 31 days). `credit` = oldPrice x left / total and
 * `charge` = newPrice x left / total, each rounded half-up to 2 dp; `net` = charge - credit. A change date before the
 * period uses the whole period, one after it uses none.
 */
export function proration(
  oldPrice: Num,
  newPrice: Num,
  periodStart: Date | string,
  periodEnd: Date | string,
  changeDate: Date | string,
): { credit: Dec; charge: Dec; net: Dec } {
  const start = asDay(periodStart);
  const end = asDay(periodEnd);
  const change = asDay(changeDate);
  const total = Math.round((end - start) / DAY_MS) + 1;
  const left = Math.min(total, Math.max(0, Math.round((end - change) / DAY_MS) + 1));
  const credit = round2(D(oldPrice).mul(left).div(total));
  const charge = round2(D(newPrice).mul(left).div(total));
  return { credit, charge, net: charge.sub(credit) };
}

export const SAAS_GST_PERCENT = 18;

/**
 * GST at 18 % on a SaaS invoice. Same state as the platform (or no tenant state) splits into CGST and SGST (the odd
 * paisa to SGST, as `gstSplit` does), another state is all IGST. `total` = subtotal + tax.
 */
export function saasTax(
  subtotal: Num,
  platformState: string,
  tenantState: string | null,
): { cgst: Dec; sgst: Dec; igst: Dec; total: Dec } {
  const base = round2(D(subtotal));
  const split = gstSplit(base, SAAS_GST_PERCENT, platformState, tenantState);
  return { ...split, total: base.add(split.cgst).add(split.sgst).add(split.igst) };
}

/** The Indian financial year (April to March) of a date: '2026-27'. A Date is read in IST, a string as YYYY-MM-DD. */
export function financialYear(date: Date | string): string {
  const ms = typeof date === 'string' ? parseIso(date) : date.getTime() + 330 * 60_000;
  const d = new Date(ms);
  const year = d.getUTCFullYear();
  const startYear = d.getUTCMonth() >= 3 ? year : year - 1;
  return `${startYear}-${String((startYear + 1) % 100).padStart(2, '0')}`;
}

/** Monthly recurring revenue: monthly prices as they are, yearly prices divided by 12, rounded half-up to 2 dp once at the end. */
export function mrr(subs: { cycle: BillingCycleName; price: Num }[]): Dec {
  const total = subs.reduce((sum, s) => sum.add(s.cycle === 'YEARLY' ? D(s.price).div(12) : D(s.price)), ZERO);
  return round2(total);
}

// ---------------------------------------------------------------------------------------------------------------------
// Usage
// ---------------------------------------------------------------------------------------------------------------------

/** Used as a whole percent of the limit (rounded, not capped). null = unlimited. A limit of 0 is 100 % once anything is used, else 0. */
export function usagePercent(used: number, limit: number | null): number | null {
  if (limit === null) return null;
  if (limit <= 0) return used > 0 ? 100 : 0;
  return Math.round((used / limit) * 100);
}

/** AI credits for a call: one per started 2,000 input tokens plus one per started 500 output tokens, at least 1. */
export function creditsFor(inputTokens: number, outputTokens: number): number {
  const inp = Math.max(0, Math.ceil(inputTokens / 2000)) || 0;
  const out = Math.max(0, Math.ceil(outputTokens / 500)) || 0;
  return Math.max(1, inp + out);
}

// ---------------------------------------------------------------------------------------------------------------------
// Monitoring
// ---------------------------------------------------------------------------------------------------------------------

export type DiagLevelName = 'OFF' | 'ERRORS_ONLY' | 'STANDARD' | 'FULL_DIAGNOSTIC';
export type DiagSeverityName = 'DEBUG' | 'INFO' | 'WARN' | 'ERROR';
export type DiagSourceName = 'API' | 'CLIENT' | 'DEVICE' | 'PRINT' | 'PAYMENT' | 'WHATSAPP' | 'CHANNEL' | 'CHECK';

const STANDARD_INFO_SOURCES: readonly DiagSourceName[] = ['DEVICE', 'CHECK'];

/**
 * Whether an event may be stored. OFF: nothing. ERRORS_ONLY: errors. STANDARD: errors and warnings from any source,
 * plus device-health and check results (sources DEVICE and CHECK) at INFO. FULL_DIAGNOSTIC: everything, but only
 * while `fullUntil` is in the future; with no `fullUntil` or after it the level counts as STANDARD (the 24 h window
 * falls back to Standard). A live support session is applied by the caller (it passes FULL_DIAGNOSTIC with its end).
 */
export function consentAllows(
  level: DiagLevelName,
  fullUntil: Date | null,
  now: Date,
  severity: DiagSeverityName,
  source: DiagSourceName,
): boolean {
  let effective = level;
  if (effective === 'FULL_DIAGNOSTIC' && !(fullUntil && fullUntil.getTime() > now.getTime())) effective = 'STANDARD';
  switch (effective) {
    case 'OFF':
      return false;
    case 'ERRORS_ONLY':
      return severity === 'ERROR';
    case 'STANDARD':
      return severity === 'ERROR' || severity === 'WARN' || (severity === 'INFO' && STANDARD_INFO_SOURCES.includes(source));
    default:
      return true;
  }
}

/**
 * A short stable key that groups repeats of the same problem: the source, the code and the message with UUIDs, long
 * hex ids and every number replaced by '#', lower-cased and whitespace collapsed; SHA-1, first 12 hex characters.
 */
export function fingerprint(source: string, code: string | null | undefined, message: string): string {
  const normalised = message
    .replace(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi, '#')
    .replace(/\b[0-9a-f]{8,}\b/gi, '#')
    .replace(/\d+/g, '#')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();
  return createHash('sha1').update(`${source}|${code ?? ''}|${normalised}`).digest('hex').slice(0, 12);
}

export const INCIDENT_MIN_REQUESTS = 20;
export const INCIDENT_ERROR_RATE = 0.1;
export const INCIDENT_FAILED_PAYMENTS = 5;

/** P1 when more than 10 % of at least 20 requests failed in the window, or 5 or more payments failed; else null. */
export function incidentFor(window: { requests: number; errors: number; failedPayments: number }): 'P1' | null {
  if (window.failedPayments >= INCIDENT_FAILED_PAYMENTS) return 'P1';
  if (window.requests >= INCIDENT_MIN_REQUESTS && window.errors / window.requests > INCIDENT_ERROR_RATE) return 'P1';
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------
// Forecast
// ---------------------------------------------------------------------------------------------------------------------

export interface ForecastDay {
  /** 'YYYY-MM-DD' (business date). */
  date: string;
  net: number;
  covers: number;
  items: Record<string, number>;
}

export interface ForecastResult {
  days: { date: string; net: number; covers: number }[];
  topItems: { productId: string; qty: number }[];
}

export const FORECAST_WEEKS = 8;
export const FORECAST_TREND_MIN = 0.8;
export const FORECAST_TREND_MAX = 1.2;
export const FORECAST_TOP_ITEMS = 5;

const round2n = (v: number): number => Math.round(v * 100) / 100;

/**
 * A statistical forecast from the history before `from` (`from` is a business date: pass 'YYYY-MM-DD' or a Date read
 * in UTC). Each forecast day is the mean of the same weekday over the last 8 weeks (days with no history are skipped;
 * none gives 0) times a trend factor: net sales of the last 4 weeks over the 4 weeks before them, clamped to 0.8 to 1.2
 * (1 when the earlier 4 weeks had no sales). Net is rounded to 2 dp, covers to whole numbers. `topItems` are the
 * products with the largest expected quantity over the forecast days (8-week total / 8 per week, x days / 7, x trend,
 * rounded), top 5, ties by product id; items that round to 0 are left out.
 */
export function forecast(history: ForecastDay[], from: Date | string, days = 7): ForecastResult {
  const fromMs = asDay(from);
  const windowStart = fromMs - FORECAST_WEEKS * 7 * DAY_MS;
  const midMs = fromMs - 28 * DAY_MS;
  const inWindow = history.filter((h) => {
    const ms = parseIso(h.date);
    return ms >= windowStart && ms < fromMs;
  });
  const recent = inWindow.filter((h) => parseIso(h.date) >= midMs).reduce((s, h) => s + h.net, 0);
  const earlier = inWindow.filter((h) => parseIso(h.date) < midMs).reduce((s, h) => s + h.net, 0);
  const trend = earlier > 0 ? Math.min(FORECAST_TREND_MAX, Math.max(FORECAST_TREND_MIN, recent / earlier)) : 1;

  const out: ForecastResult['days'] = [];
  for (let n = 0; n < days; n++) {
    const ms = fromMs + n * DAY_MS;
    const weekday = new Date(ms).getUTCDay();
    const same = inWindow.filter((h) => new Date(parseIso(h.date)).getUTCDay() === weekday);
    const mean = (pick: (h: ForecastDay) => number) => (same.length ? same.reduce((s, h) => s + pick(h), 0) / same.length : 0);
    out.push({ date: toIso(ms), net: round2n(mean((h) => h.net) * trend), covers: Math.round(mean((h) => h.covers) * trend) });
  }

  const totals = new Map<string, number>();
  for (const h of inWindow) for (const [id, qty] of Object.entries(h.items)) totals.set(id, (totals.get(id) ?? 0) + qty);
  const topItems = [...totals.entries()]
    .map(([productId, total]) => ({ productId, qty: Math.round(((total / FORECAST_WEEKS) * (days / 7)) * trend) }))
    .filter((t) => t.qty > 0)
    .sort((a, b) => b.qty - a.qty || (a.productId < b.productId ? -1 : 1))
    .slice(0, FORECAST_TOP_ITEMS);
  return { days: out, topItems };
}
