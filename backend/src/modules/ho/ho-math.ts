import { Prisma } from '@prisma/client';
import { workedFromEvents } from '../hr/hr-math';
import { changePercent, consolidate } from '../multi-outlet/multi-outlet-math';

/**
 * Pure head-office maths (docs/phase-9/PLAN.md 2.6): the dashboard metrics of one outlet and their consolidation.
 * Definitions follow the Z report (docs/phase-2/PLAN.md 1.6, `day-totals.ts`):
 * - a paid order is PAID, CLOSED or REFUNDED (money was taken at some point);
 * - gross = Σ order.subtotal, discounts = Σ order.discountTotal, so net sales = gross - discounts: after discounts,
 *   before tax, excluding service charge and tips;
 * - voids are VOID orders (count and grand total).
 */
type Dec = Prisma.Decimal;
const D = (v: Dec | number | string): Dec => new Prisma.Decimal(v);
const ZERO = D(0);

/** Order statuses that took money at some point (the Z report's PAID_STATUSES). */
export const PAID_STATUSES = ['PAID', 'CLOSED', 'REFUNDED'] as const;
/** Orders still being served. */
export const OPEN_STATUSES = ['OPEN', 'SENT', 'BILLED'] as const;

/** A device that has not been seen for this long is reported offline. */
export const DEVICE_OFFLINE_MS = 10 * 60_000;

/** Everything additive about one outlet over one period (Decimals for money, numbers for counts). */
export type MetricsSum = {
  netSales: Dec;
  grossSales: Dec;
  tax: Dec;
  discounts: Dec;
  serviceCharge: Dec;
  orders: number;
  covers: number;
  voidCount: number;
  voidAmount: Dec;
  foodSales: Dec;
  liquorSales: Dec;
  beverageSales: Dec;
  otherSales: Dec;
  prevNetSales: Dec;
};

export const METRIC_KEYS: (keyof MetricsSum)[] = [
  'netSales', 'grossSales', 'tax', 'discounts', 'serviceCharge', 'orders', 'covers', 'voidCount', 'voidAmount',
  'foodSales', 'liquorSales', 'beverageSales', 'otherSales', 'prevNetSales',
];

/** One outlet's metrics: the additive part plus the labour cost (null without HR data). */
export interface OutletMetrics extends MetricsSum {
  labourCost: Dec | null;
}

/** The `Metrics` object of GET /ho/summary: all money as strings. */
export interface MetricsView {
  netSales: string;
  grossSales: string;
  tax: string;
  discounts: string;
  serviceCharge: string;
  orders: number;
  covers: number;
  perCover: string;
  voidCount: number;
  voidAmount: string;
  foodSales: string;
  liquorSales: string;
  beverageSales: string;
  otherSales: string;
  labourPercent: string | null;
  prevNetSales: string;
  changePercent: string | null;
}

export interface OrderAggregate {
  gross: Dec;
  discounts: Dec;
  serviceCharge: Dec;
  tax: Dec;
  orders: number;
  covers: number;
}

export interface ItemGroup {
  productId: string | null;
  taxClassId: string | null;
  gross: Dec;
  discount: Dec;
}

export type ItemKind = 'KOT' | 'BOT';

/**
 * Splits item sales (net of item discounts) into food, liquor, beverage and other:
 * - liquor: the line's tax class is a liquor class;
 * - otherwise by the product's category ticket kind: KOT (kitchen) is food, BOT (bar) is beverage;
 * - a line without a product or whose product has no category is "other".
 */
export function splitItems(
  groups: readonly ItemGroup[],
  liquorTaxClassIds: ReadonlySet<string>,
  ticketKindOfProduct: ReadonlyMap<string, ItemKind | null>,
): { food: Dec; liquor: Dec; beverage: Dec; other: Dec } {
  let food = ZERO;
  let liquor = ZERO;
  let beverage = ZERO;
  let other = ZERO;
  for (const g of groups) {
    const net = g.gross.sub(g.discount);
    if (g.taxClassId && liquorTaxClassIds.has(g.taxClassId)) {
      liquor = liquor.add(net);
      continue;
    }
    const kind = g.productId ? ticketKindOfProduct.get(g.productId) ?? null : null;
    if (kind === 'KOT') food = food.add(net);
    else if (kind === 'BOT') beverage = beverage.add(net);
    else other = other.add(net);
  }
  return { food, liquor, beverage, other };
}

/** Builds one outlet's metrics from its aggregates. */
export function buildMetrics(input: {
  orders: OrderAggregate;
  voids: { count: number; amount: Dec };
  split: { food: Dec; liquor: Dec; beverage: Dec; other: Dec };
  labourCost: Dec | null;
  prevNetSales: Dec;
}): OutletMetrics {
  const { orders, voids, split } = input;
  return {
    netSales: orders.gross.sub(orders.discounts),
    grossSales: orders.gross,
    tax: orders.tax,
    discounts: orders.discounts,
    serviceCharge: orders.serviceCharge,
    orders: orders.orders,
    covers: orders.covers,
    voidCount: voids.count,
    voidAmount: voids.amount,
    foodSales: split.food,
    liquorSales: split.liquor,
    beverageSales: split.beverage,
    otherSales: split.other,
    labourCost: input.labourCost,
    prevNetSales: input.prevNetSales,
  };
}

/** Totals across outlets. The labour cost is the sum over outlets that have one (null when none does). */
export function sumMetrics(rows: readonly OutletMetrics[]): OutletMetrics {
  const additive = consolidate<MetricsSum>(
    rows.map((r): MetricsSum => ({
      netSales: r.netSales, grossSales: r.grossSales, tax: r.tax, discounts: r.discounts, serviceCharge: r.serviceCharge,
      orders: r.orders, covers: r.covers, voidCount: r.voidCount, voidAmount: r.voidAmount, foodSales: r.foodSales,
      liquorSales: r.liquorSales, beverageSales: r.beverageSales, otherSales: r.otherSales, prevNetSales: r.prevNetSales,
    })),
    METRIC_KEYS,
  );
  const costed = rows.filter((r) => r.labourCost !== null);
  const labourCost = costed.length === 0 ? null : costed.reduce((s, r) => s.add(r.labourCost as Dec), ZERO);
  return { ...additive, orders: Number(additive.orders), covers: Number(additive.covers), voidCount: Number(additive.voidCount), labourCost };
}

/** Net per cover (2 dp), "0.00" without covers. */
export function perCover(netSales: Dec, covers: number): Dec {
  return covers > 0 ? netSales.div(covers).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP) : ZERO;
}

/** Labour cost as a percent of net sales, 1 dp; null without labour data or without sales. */
export function labourPercent(labourCost: Dec | null, netSales: Dec): Dec | null {
  if (labourCost === null || netSales.lte(0)) return null;
  return labourCost.div(netSales).mul(100).toDecimalPlaces(1, Prisma.Decimal.ROUND_HALF_UP);
}

export function metricsView(m: OutletMetrics): MetricsView {
  const chg = changePercent(m.netSales, m.prevNetSales);
  const lp = labourPercent(m.labourCost, m.netSales);
  return {
    netSales: m.netSales.toFixed(2),
    grossSales: m.grossSales.toFixed(2),
    tax: m.tax.toFixed(2),
    discounts: m.discounts.toFixed(2),
    serviceCharge: m.serviceCharge.toFixed(2),
    orders: m.orders,
    covers: m.covers,
    perCover: perCover(m.netSales, m.covers).toFixed(2),
    voidCount: m.voidCount,
    voidAmount: m.voidAmount.toFixed(2),
    foodSales: m.foodSales.toFixed(2),
    liquorSales: m.liquorSales.toFixed(2),
    beverageSales: m.beverageSales.toFixed(2),
    otherSales: m.otherSales.toFixed(2),
    labourPercent: lp === null ? null : lp.toFixed(1),
    prevNetSales: m.prevNetSales.toFixed(2),
    changePercent: chg === null ? null : chg.toFixed(1),
  };
}

export interface AttendanceRow {
  staffId: string;
  type: 'CLOCK_IN' | 'BREAK_START' | 'BREAK_END' | 'CLOCK_OUT';
  at: Date;
  voidedAt: Date | null;
}

/**
 * Labour cost of a period: each costed staff member's worked time (unpaid breaks deducted, as payroll does) x their
 * hourly cost. Staff without an hourly cost are left out; null when nobody has one or nobody has any attendance.
 */
export function labourCostFrom(
  events: readonly AttendanceRow[],
  hourlyCost: ReadonlyMap<string, Dec>,
  now: Date = new Date(),
): Dec | null {
  if (hourlyCost.size === 0 || events.length === 0) return null;
  const byStaff = new Map<string, AttendanceRow[]>();
  for (const e of events) {
    if (!hourlyCost.has(e.staffId)) continue;
    const list = byStaff.get(e.staffId) ?? [];
    list.push(e);
    byStaff.set(e.staffId, list);
  }
  if (byStaff.size === 0) return null;
  let total = ZERO;
  for (const [staffId, list] of byStaff) {
    const minutes = workedFromEvents(list, null, now, { deductBreaks: true }).workedMinutes;
    total = total.add((hourlyCost.get(staffId) as Dec).mul(minutes).div(60));
  }
  return total.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);
}

/** 24 money strings, index = outlet-local hour; hours without sales are "0.00". */
export function hourSeries(rows: readonly { hour: number; net: Dec }[]): string[] {
  const values = Array.from({ length: 24 }, () => ZERO);
  for (const r of rows) {
    if (r.hour >= 0 && r.hour <= 23) values[r.hour] = values[r.hour].add(r.net);
  }
  return values.map((v) => v.toFixed(2));
}

export interface ProductRow {
  productId: string;
  name: string;
  qty: number;
  revenue: Dec;
}

export interface MergedProduct {
  productId: string;
  name: string;
  qty: number;
  revenue: Dec;
  byOutlet: { outletId: string; qty: number; revenue: string }[];
}

/** Merges per-outlet product sales into one ranking (qty, then revenue, then name), with the per-outlet split. */
export function mergeTopProducts(
  perOutlet: readonly { outletId: string; rows: readonly ProductRow[] }[],
  limit: number,
): MergedProduct[] {
  const merged = new Map<string, MergedProduct>();
  for (const o of perOutlet) {
    for (const r of o.rows) {
      const cur = merged.get(r.productId) ?? { productId: r.productId, name: r.name, qty: 0, revenue: ZERO, byOutlet: [] };
      cur.qty += r.qty;
      cur.revenue = cur.revenue.add(r.revenue);
      cur.byOutlet.push({ outletId: o.outletId, qty: r.qty, revenue: r.revenue.toFixed(2) });
      merged.set(r.productId, cur);
    }
  }
  return [...merged.values()]
    .sort((a, b) => b.qty - a.qty || b.revenue.comparedTo(a.revenue) || a.name.localeCompare(b.name))
    .slice(0, Math.max(0, limit));
}

export type DayStatus = 'NOT_STARTED' | 'OPEN' | 'LOCKED';

/** LOCKED when the Z close is locked; OPEN when the day has a Z close (not locked) or any order; else NOT_STARTED. */
export function dayStatusOf(input: { locked: boolean; hasClose: boolean; orderCount: number }): DayStatus {
  if (input.locked) return 'LOCKED';
  return input.hasClose || input.orderCount > 0 ? 'OPEN' : 'NOT_STARTED';
}

/** Splits "a,b, c" into ids; undefined and "" give no ids (meaning: everything in scope). */
export function parseIdList(raw?: string | null): string[] {
  return (raw ?? '').split(',').map((s) => s.trim()).filter((s) => s.length > 0);
}

/** "2.5" -> "2.5", "6.000" -> "6" (stock quantities have 3 dp). */
export function trimQty(v: Dec | number | string): string {
  return D(v).toDecimalPlaces(3).toString();
}
