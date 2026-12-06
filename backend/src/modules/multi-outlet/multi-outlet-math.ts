import { OutletOwnership, Prisma } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';

/**
 * Pure multi-outlet maths (docs/phase-9/PLAN.md 2.3). Money is Decimal, rounded half-up to 2 dp per line.
 * No I/O, no Nest imports apart from the error helper, so everything here is unit-tested to 100 %.
 */
type Dec = Prisma.Decimal;
type Num = Dec | number | string;

const D = (v: Num): Dec => new Prisma.Decimal(v);
const ZERO = D(0);
const HALF_UP = Prisma.Decimal.ROUND_HALF_UP;
const DOWN = Prisma.Decimal.ROUND_DOWN;

const round2 = (v: Dec): Dec => v.toDecimalPlaces(2, HALF_UP);

export type PriceRounding = 'NONE' | 'NEAREST_1' | 'NEAREST_5' | 'NEAREST_10';

const ROUNDING_STEP: Record<Exclude<PriceRounding, 'NONE'>, number> = {
  NEAREST_1: 1,
  NEAREST_5: 5,
  NEAREST_10: 10,
};

export interface GstSplit {
  cgst: Dec;
  sgst: Dec;
  igst: Dec;
}

/** An outlet's price: its override when it has one, else the central (base) price. */
export function effectivePrice(base: Dec, override: Dec | null): Dec {
  return override ?? base;
}

/**
 * `price` changed by `percent` (negative lowers it), then rounded half-up to the step of `rounding`
 * (NONE keeps 2 dp). Never below 0.
 */
export function adjustPrice(price: Dec, percent: Dec, rounding: PriceRounding): Dec {
  const raw = D(price).mul(D(100).add(percent)).div(100);
  const stepped =
    rounding === 'NONE'
      ? round2(raw)
      : raw.div(ROUNDING_STEP[rounding]).toDecimalPlaces(0, HALF_UP).mul(ROUNDING_STEP[rounding]);
  return stepped.lte(0) ? ZERO : stepped;
}

/**
 * GST on `amount` at `percent`. The tax is rounded half-up to 2 dp, then split: same state (or no
 * destination state) gives CGST and SGST halves, the odd paisa going to SGST; another state gives IGST.
 */
export function gstSplit(amount: Num, percent: Num, fromState: string, toState: string | null): GstSplit {
  const tax = round2(D(amount).mul(D(percent)).div(100));
  const sameState = toState == null || toState.trim() === fromState.trim();
  if (!sameState) return { cgst: ZERO, sgst: ZERO, igst: tax };
  const cgst = tax.div(2).toDecimalPlaces(2, DOWN);
  return { cgst, sgst: tax.sub(cgst), igst: ZERO };
}

export interface SupplyLineResult extends GstSplit {
  /** What the supplier's stock cost: qty x unitCost. */
  cost: Dec;
  /** Billed value before GST: qty x unitPrice, 2 dp. */
  price: Dec;
  /** unitCost x (1 + markup %), 6 dp. */
  unitPrice: Dec;
  total: Dec;
}

/** One supply line billed to a franchise: cost + markup, plus GST. */
export function supplyLine(
  qty: Num,
  unitCost: Num,
  markupPercent: Num,
  gstPercent: Num,
  fromState: string,
  toState: string | null,
): SupplyLineResult {
  const q = D(qty);
  const cost = round2(q.mul(D(unitCost)));
  const unitPrice = D(unitCost).mul(D(100).add(D(markupPercent))).div(100).toDecimalPlaces(6, HALF_UP);
  const price = round2(q.mul(unitPrice));
  const gst = gstSplit(price, gstPercent, fromState, toState);
  return { cost, price, unitPrice, ...gst, total: price.add(gst.cgst).add(gst.sgst).add(gst.igst) };
}

/** Dispatched vs received (base units): `short` is missing stock, `excess` is more than was sent. */
export function shortage(dispatched: Num, received: Num): { short: Dec; excess: Dec } {
  const diff = D(dispatched).sub(D(received));
  return diff.gt(0) ? { short: diff, excess: ZERO } : { short: ZERO, excess: diff.neg().abs() };
}

export interface RoyaltyResult extends GstSplit {
  royalty: Dec;
  marketing: Dec;
  /** royalty + marketing fee, the value GST is charged on. */
  base: Dec;
  total: Dec;
}

/** Monthly franchise statement: royalty and marketing fee on net sales, plus GST on both. */
export function royalty(
  netSales: Num,
  royaltyPct: Num,
  marketingPct: Num,
  gstPct: Num,
  fromState: string,
  toState: string | null,
): RoyaltyResult {
  const sales = D(netSales);
  const roy = round2(sales.mul(D(royaltyPct)).div(100));
  const mkt = round2(sales.mul(D(marketingPct)).div(100));
  const base = roy.add(mkt);
  const gst = gstSplit(base, gstPct, fromState, toState);
  return { royalty: roy, marketing: mkt, base, ...gst, total: base.add(gst.cgst).add(gst.sgst).add(gst.igst) };
}

const MONTH_RE = /^(\d{4})-(0[1-9]|1[0-2])$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const DAY_MS = 86_400_000;

const isoDate = (ms: number): string => new Date(ms).toISOString().slice(0, 10);

function dateMs(value: string): number {
  const ms = DATE_RE.test(value) ? Date.parse(`${value}T00:00:00Z`) : NaN;
  if (Number.isNaN(ms)) throw apiError(400, 'DATE_INVALID', `Invalid date: ${value}`);
  return ms;
}

/** First and last business date of a "YYYY-MM" month. */
export function monthRange(month: string): { from: string; to: string } {
  const m = MONTH_RE.exec(month);
  if (!m) throw apiError(400, 'MONTH_INVALID', `Invalid month: ${month}`);
  const year = Number(m[1]);
  const mon = Number(m[2]);
  const last = Date.UTC(year, mon, 0); // day 0 of the next month
  return { from: `${m[1]}-${m[2]}-01`, to: isoDate(last) };
}

/** The period of the same length (in days) that ends the day before `from`. */
export function previousPeriod(from: string, to: string): { from: string; to: string } {
  const f = dateMs(from);
  const t = dateMs(to);
  if (t < f) throw apiError(400, 'DATE_INVALID', 'The period ends before it starts');
  const days = Math.round((t - f) / DAY_MS) + 1;
  const prevTo = f - DAY_MS;
  return { from: isoDate(prevTo - (days - 1) * DAY_MS), to: isoDate(prevTo) };
}

/** Change from `prev` to `cur` as a percentage with 1 dp; null when there is nothing to compare to. */
export function changePercent(cur: Dec, prev: Dec): Dec | null {
  if (D(prev).isZero()) return null;
  return D(cur).sub(prev).div(D(prev).abs()).mul(100).toDecimalPlaces(1, HALF_UP);
}

/**
 * Sums `keys` over `rows`. A key stays a number when every value is a number, else it becomes a Decimal.
 * With no rows every key is a Decimal zero. Keys not listed are left out of the result.
 */
export function consolidate<T extends Record<string, Dec | number>>(rows: T[], keys: (keyof T)[]): T {
  const out: Record<string, Dec | number> = {};
  for (const key of keys) {
    const values = rows.map((r) => r[key] as Dec | number);
    if (values.length > 0 && values.every((v) => typeof v === 'number')) {
      out[key as string] = (values as number[]).reduce((s, v) => s + v, 0);
    } else {
      out[key as string] = values.reduce<Dec>((s, v) => s.add(v), ZERO);
    }
  }
  return out as T;
}

/** Cost of a production batch from its inputs: 2 dp in total, 6 dp per output unit. */
export function productionCost(
  inputs: { qty: Num; unitCost: Num }[],
  outputQty: Num,
): { totalCost: Dec; unitCost: Dec } {
  const raw = inputs.reduce<Dec>((s, i) => s.add(D(i.qty).mul(D(i.unitCost))), ZERO);
  const out = D(outputQty);
  return {
    totalCost: round2(raw),
    unitCost: out.lte(0) ? ZERO : raw.div(out).toDecimalPlaces(6, HALF_UP),
  };
}

/** What to request to get back to par: max(0, par - onHand), and 0 when the item has no par. */
export function suggestFromPar(onHand: Num, par: Num): Dec {
  const p = D(par);
  if (p.lte(0)) return ZERO;
  const gap = p.sub(D(onHand));
  return gap.gt(0) ? gap : ZERO;
}

/** An entry belongs to the company book when it has no outlet or the outlet is company-owned. */
export function isCompanyBook(ownership: OutletOwnership | null): boolean {
  return ownership === null || ownership === OutletOwnership.COMPANY_OWNED;
}
