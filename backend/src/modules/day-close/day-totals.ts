import { Prisma } from '@prisma/client';
import { RESERVATION_DEPOSIT_REFERENCE } from '../payments/payment-references'; // Phase 7 A-C
import { CHANNEL_KEYS, channelKeyOf } from '../orders/external-order'; // Phase 10 N-D

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal) => v.toFixed(2);

/** Statuses of orders that took money at some point. */
const PAID_STATUSES = ['PAID', 'CLOSED', 'REFUNDED'];
const OPEN = ['OPEN', 'SENT', 'BILLED'];

export interface DayOrder {
  id: string;
  status: string;
  type: string;
  subtotal: Prisma.Decimal;
  discountTotal: Prisma.Decimal;
  serviceCharge: Prisma.Decimal;
  roundOff: Prisma.Decimal;
  grandTotal: Prisma.Decimal;
  taxBreakdown: unknown;
  /** Phase 10: OrderSource and the online channel of the order (both optional: absent = a POS order). */
  source?: string | null;
  channelId?: string | null;
}

export interface DayPayment {
  orderId: string;
  paymentMethod: string;
  amount: Prisma.Decimal;
  tipAmount: Prisma.Decimal;
  status: string;
  /** Phase 7 A-C: the line's reference, to tell a reservation deposit line from real cash. Optional for old callers. */
  reference?: string | null;
}

export interface DayItem {
  orderId: string;
  productId: string | null;
  quantity: number;
  net: Prisma.Decimal;
  status: string;
}

export interface DayDiscount {
  orderId: string;
  amount: Prisma.Decimal;
  createdById: string;
}

export interface DayFacts {
  businessDate: string;
  orders: DayOrder[];
  payments: DayPayment[];
  items: DayItem[];
  discounts: DayDiscount[];
  /** productId -> categoryId */
  categoryOfProduct: Map<string, string | null>;
  /** categoryId -> name */
  categoryNames: Map<string, string>;
  /** userId -> display name */
  userNames: Map<string, string>;
  // Phase 7 A-C: drawer movements of the business date (all optional: absent = 0, so old callers and specs are unchanged).
  /** Sum of PAID_IN cash movements (reservation deposits, house settlements in cash, manual paid-ins). */
  paidIns?: Prisma.Decimal;
  /** Sum of PAID_OUT cash movements. */
  paidOuts?: Prisma.Decimal;
  /** Sum of expenses paid from the cash drawer. */
  drawerExpenses?: Prisma.Decimal;
  /** Phase 10: online channel id -> kind (SWIGGY | ZOMATO | OWN), for the channel split. */
  channelKinds?: Map<string, string>;
}

/** A payment row counts when it is a refund (negative) or a positive payment not marked REFUNDED. */
function countsAsPaid(p: DayPayment): boolean {
  return p.amount.isNegative() || p.status !== 'REFUNDED';
}

/**
 * Totals for the X and Z reports (PLAN.md 1.6). Pure: the caller loads the facts.
 * `net` is the grand total (sales including tax), so gross - discounts + service + tax + round-off = net.
 */
export function computeDayTotals(f: DayFacts) {
  const paid = f.orders.filter((o) => PAID_STATUSES.includes(o.status));
  const paidIds = new Set(paid.map((o) => o.id));

  const sum = (xs: Prisma.Decimal[]) => xs.reduce((a, b) => a.add(b), D(0));

  // Tax by component name and rate, summed over paid orders.
  const taxMap = new Map<string, { name: string; rate: string; amount: Prisma.Decimal }>();
  for (const o of paid) {
    for (const t of (o.taxBreakdown as { name: string; rate: string | number; amount: string }[]) ?? []) {
      const key = `${t.name}@${t.rate}`;
      const cur = taxMap.get(key) ?? { name: t.name, rate: String(t.rate), amount: D(0) };
      cur.amount = cur.amount.add(t.amount);
      taxMap.set(key, cur);
    }
  }

  const byPaymentMap = new Map<string, { method: string; count: number; amount: Prisma.Decimal }>();
  const payingRows = f.payments.filter(countsAsPaid);
  for (const p of payingRows) {
    const cur = byPaymentMap.get(p.paymentMethod) ?? { method: p.paymentMethod, count: 0, amount: D(0) };
    cur.count += 1;
    cur.amount = cur.amount.add(p.amount);
    byPaymentMap.set(p.paymentMethod, cur);
  }

  const byTypeMap = new Map<string, { type: string; count: number; amount: Prisma.Decimal }>();
  for (const o of paid) {
    const cur = byTypeMap.get(o.type) ?? { type: o.type, count: 0, amount: D(0) };
    cur.count += 1;
    cur.amount = cur.amount.add(o.grandTotal);
    byTypeMap.set(o.type, cur);
  }

  // Phase 10: sales by channel (POS, QR, Swiggy, Zomato, own online). Paid orders only, at their grand total.
  const byChannelMap = new Map<string, { kind: string; orders: number; net: Prisma.Decimal }>();
  for (const o of paid) {
    const kind = channelKeyOf(o.source, o.channelId ? f.channelKinds?.get(o.channelId) : null);
    const cur = byChannelMap.get(kind) ?? { kind, orders: 0, net: D(0) };
    cur.orders += 1;
    cur.net = cur.net.add(o.grandTotal);
    byChannelMap.set(kind, cur);
  }
  const channels = CHANNEL_KEYS.filter((k) => byChannelMap.has(k)).map((k) => {
    const c = byChannelMap.get(k)!;
    return { kind: c.kind, orders: c.orders, net: money(c.net) };
  });

  const byCategoryMap = new Map<string, { categoryId: string | null; name: string; quantity: number; amount: Prisma.Decimal }>();
  for (const it of f.items) {
    if (it.status === 'VOIDED' || !paidIds.has(it.orderId)) continue;
    const categoryId = (it.productId ? f.categoryOfProduct.get(it.productId) : undefined) ?? null;
    const key = categoryId ?? '__none';
    const cur = byCategoryMap.get(key) ?? {
      categoryId,
      name: categoryId ? f.categoryNames.get(categoryId) ?? 'Category' : 'Uncategorised',
      quantity: 0,
      amount: D(0),
    };
    cur.quantity += it.quantity;
    cur.amount = cur.amount.add(it.net);
    byCategoryMap.set(key, cur);
  }

  const voidOrders = f.orders.filter((o) => o.status === 'VOID');
  const refundRows = f.payments.filter((p) => p.amount.isNegative());
  // Phase 7 A-C: a CASH line that applies a reservation deposit is not drawer cash on this day: the cash came in
  // when the deposit was taken (a paid-in), so counting the line again would double it.
  const cashRows = f.payments.filter(
    (p) => p.paymentMethod === 'CASH' && countsAsPaid(p) && p.reference !== RESERVATION_DEPOSIT_REFERENCE,
  );

  const staffMap = new Map<string, { userId: string; name: string; amount: Prisma.Decimal }>();
  for (const d of f.discounts) {
    const cur = staffMap.get(d.createdById) ?? {
      userId: d.createdById,
      name: f.userNames.get(d.createdById) ?? 'Staff',
      amount: D(0),
    };
    cur.amount = cur.amount.add(d.amount);
    staffMap.set(d.createdById, cur);
  }

  const tips = sum(payingRows.map((p) => p.tipAmount));
  // Phase 7 A-C: expected cash = cash sales + paid-ins - paid-outs - expenses paid from the drawer.
  const paidIns = D(f.paidIns ?? 0);
  const paidOuts = D(f.paidOuts ?? 0);
  const drawerExpenses = D(f.drawerExpenses ?? 0);
  const cashExpected = sum(cashRows.map((p) => p.amount.add(p.tipAmount))).add(paidIns).sub(paidOuts).sub(drawerExpenses);

  return {
    businessDate: f.businessDate,
    orders: {
      count: f.orders.length,
      paid: paid.length,
      void: voidOrders.length,
      open: f.orders.filter((o) => OPEN.includes(o.status)).length,
    },
    gross: money(sum(paid.map((o) => o.subtotal))),
    discounts: money(sum(paid.map((o) => o.discountTotal))),
    serviceCharge: money(sum(paid.map((o) => o.serviceCharge))),
    tax: [...taxMap.values()].map((t) => ({ name: t.name, rate: t.rate, amount: money(t.amount) })),
    roundOff: money(sum(paid.map((o) => o.roundOff))),
    net: money(sum(paid.map((o) => o.grandTotal))),
    tips: money(tips),
    byPayment: [...byPaymentMap.values()].map((p) => ({ method: p.method, count: p.count, amount: money(p.amount) })),
    byType: [...byTypeMap.values()].map((t) => ({ type: t.type, count: t.count, amount: money(t.amount) })),
    channels,
    byCategory: [...byCategoryMap.values()].map((c) => ({
      categoryId: c.categoryId,
      name: c.name,
      quantity: c.quantity,
      amount: money(c.amount),
    })),
    voids: { count: voidOrders.length, amount: money(sum(voidOrders.map((o) => o.grandTotal))) },
    refunds: {
      count: refundRows.length,
      amount: money(sum(refundRows.map((p) => p.amount.abs()))),
    },
    discountsByStaff: [...staffMap.values()].map((s) => ({ userId: s.userId, name: s.name, amount: money(s.amount) })),
    cashExpected: money(cashExpected),
    // Phase 7 A-C: the parts of the expected cash that are not sales (A-D's z-preview shows them).
    paidIns: money(paidIns),
    paidOuts: money(paidOuts),
    drawerExpenses: money(drawerExpenses),
  };
}

export type DayTotals = ReturnType<typeof computeDayTotals>;
