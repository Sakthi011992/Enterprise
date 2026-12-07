import { Prisma } from '@prisma/client';
import { CHANNEL_KEYS, ChannelKey, channelKeyOf } from '../orders/external-order';
import { overlapDays, dayCount } from '../online/settlements/settlements-math';
import { realisation } from '../online/online-math';

type Dec = Prisma.Decimal;
const D = (v: Dec | number | string) => new Prisma.Decimal(v);
const ZERO = D(0);
const HALF_UP = Prisma.Decimal.ROUND_HALF_UP;
const money = (v: Dec) => v.toDecimalPlaces(2, HALF_UP).toFixed(2);

export interface ChannelOrderFact {
  /** OrderSource of the order. */
  source: string | null;
  /** OnlineChannel kind of the order's channel, when it has one. */
  channelKind: string | null;
  grandTotal: Dec;
}

export interface ChannelSettlementFact {
  channelKind: string;
  /** 'YYYY-MM-DD' */
  periodFrom: string;
  periodTo: string;
  commission: Dec;
  /** GST on commission + TDS + other deductions (adjustments are not a deduction here). */
  deductions: Dec;
}

export interface ChannelReportInput {
  /** 'YYYY-MM-DD', both inclusive. */
  from: string;
  to: string;
  /** Paid orders (PAID / CLOSED) created in the window. */
  paid: ChannelOrderFact[];
  /** Voided POS orders of the window (POS and QR cancellations). */
  voided: ChannelOrderFact[];
  /** Cancelled online orders of the window (aggregator and own, including those never accepted). */
  onlineCancelled: { kind: string; total: Dec }[];
  /** Live (not void) settlements; those overlapping the window count, pro rata by days. */
  settlements: ChannelSettlementFact[];
}

export interface ChannelRow {
  channel: ChannelKey;
  orders: number;
  net: string;
  avg: string;
  cancelled: number;
  cancelledValue: string;
  /** Aggregator channels with at least one overlapping settlement; otherwise null. */
  commission: string | null;
  /** GST on commission + TDS + other deductions of the same settlements. */
  deductions: string | null;
  commissionPercent: string | null;
  realisationPercent: string | null;
}

export interface ChannelReport {
  data: ChannelRow[];
  totals: { orders: number; net: string; avg: string; cancelled: number; cancelledValue: string; commission: string | null; deductions: string | null };
}

const AGGREGATORS: readonly ChannelKey[] = ['SWIGGY', 'ZOMATO'];

/**
 * The channel sales report (docs/phase-10/PLAN.md 2.6): per channel the paid orders and net sales (grand total),
 * the cancelled count and value, and for Swiggy / Zomato the commission and deductions of the settlements that
 * overlap the window, pro rata by days (a settlement covering 7 days with 3 inside the window counts 3/7).
 * Commission % = commission / net; realisation % = (net - commission - deductions) / net.
 */
export function buildChannelReport(i: ChannelReportInput): ChannelReport {
  const rows = new Map<ChannelKey, { orders: number; net: Dec; cancelled: number; cancelledValue: Dec; commission: Dec | null; deductions: Dec }>();
  for (const k of CHANNEL_KEYS) rows.set(k, { orders: 0, net: ZERO, cancelled: 0, cancelledValue: ZERO, commission: null, deductions: ZERO });

  for (const o of i.paid) {
    const r = rows.get(channelKeyOf(o.source, o.channelKind))!;
    r.orders += 1;
    r.net = r.net.add(o.grandTotal);
  }
  for (const o of i.voided) {
    const r = rows.get(channelKeyOf(o.source, o.channelKind))!;
    r.cancelled += 1;
    r.cancelledValue = r.cancelledValue.add(o.grandTotal);
  }
  for (const o of i.onlineCancelled) {
    const r = rows.get(o.kind === 'OWN' ? 'OWN' : channelKeyOf('AGGREGATOR', o.kind))!;
    r.cancelled += 1;
    r.cancelledValue = r.cancelledValue.add(o.total);
  }
  for (const s of i.settlements) {
    const key = s.channelKind === 'ZOMATO' ? 'ZOMATO' : s.channelKind === 'SWIGGY' ? 'SWIGGY' : null;
    if (!key) continue;
    const share = overlapDays(i.from, i.to, s.periodFrom, s.periodTo);
    if (share === 0) continue;
    const ratio = D(share).div(dayCount(s.periodFrom, s.periodTo));
    const r = rows.get(key)!;
    r.commission = (r.commission ?? ZERO).add(s.commission.mul(ratio));
    r.deductions = r.deductions.add(s.deductions.mul(ratio));
  }

  const data: ChannelRow[] = CHANNEL_KEYS.map((channel) => {
    const r = rows.get(channel)!;
    const aggregator = AGGREGATORS.includes(channel) && r.commission !== null;
    const pct = aggregator ? realisation(r.net, r.commission!, r.deductions) : { commissionPercent: null, realisationPercent: null };
    return {
      channel,
      orders: r.orders,
      net: money(r.net),
      avg: r.orders > 0 ? money(r.net.div(r.orders)) : '0.00',
      cancelled: r.cancelled,
      cancelledValue: money(r.cancelledValue),
      commission: aggregator ? money(r.commission!) : null,
      deductions: aggregator ? money(r.deductions) : null,
      commissionPercent: pct.commissionPercent,
      realisationPercent: pct.realisationPercent,
    };
  });

  const sum = (f: (r: ChannelRow) => string) => data.reduce((a, r) => a.add(f(r)), ZERO);
  const orders = data.reduce((a, r) => a + r.orders, 0);
  const net = sum((r) => r.net);
  const withCommission = data.filter((r) => r.commission !== null);
  return {
    data,
    totals: {
      orders,
      net: money(net),
      avg: orders > 0 ? money(net.div(orders)) : '0.00',
      cancelled: data.reduce((a, r) => a + r.cancelled, 0),
      cancelledValue: money(sum((r) => r.cancelledValue)),
      commission: withCommission.length ? money(withCommission.reduce((a, r) => a.add(r.commission!), ZERO)) : null,
      deductions: withCommission.length ? money(withCommission.reduce((a, r) => a.add(r.deductions!), ZERO)) : null,
    },
  };
}
