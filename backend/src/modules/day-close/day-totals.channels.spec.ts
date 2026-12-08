import { Prisma } from '@prisma/client';
import { computeDayTotals, DayFacts, DayOrder } from './day-totals';

/** Phase 10 N-D: the channel split of the X / Z totals and the AGGREGATOR tender. */
const D = (v: number | string) => new Prisma.Decimal(v);
const order = (id: string, grand: number, extra: Partial<DayOrder> = {}): DayOrder => ({
  id, status: 'CLOSED', type: 'DELIVERY', subtotal: D(grand), discountTotal: D(0), serviceCharge: D(0), roundOff: D(0),
  grandTotal: D(grand), taxBreakdown: [], ...extra,
});

const facts = (): DayFacts => ({
  businessDate: '2026-12-05',
  orders: [
    order('pos', 500, { type: 'DINE_IN' }),
    order('qr', 300, { source: 'GUEST_QR', type: 'DINE_IN' }),
    order('sw', 1195, { source: 'AGGREGATOR', channelId: 'ch-sw' }),
    order('zo', 400, { source: 'AGGREGATOR', channelId: 'ch-zo' }),
    order('own', 777, { source: 'ONLINE', channelId: 'ch-own' }),
    order('swVoid', 250, { source: 'AGGREGATOR', channelId: 'ch-sw', status: 'VOID' }),
    order('swOpen', 90, { source: 'AGGREGATOR', channelId: 'ch-sw', status: 'SENT' }),
  ],
  payments: [
    { orderId: 'pos', paymentMethod: 'CASH', amount: D(500), tipAmount: D(0), status: 'PAID' },
    { orderId: 'qr', paymentMethod: 'UPI', amount: D(300), tipAmount: D(0), status: 'PAID' },
    { orderId: 'sw', paymentMethod: 'AGGREGATOR', amount: D(1195), tipAmount: D(0), status: 'PAID' },
    { orderId: 'zo', paymentMethod: 'AGGREGATOR', amount: D(400), tipAmount: D(0), status: 'PAID' },
    { orderId: 'own', paymentMethod: 'CASH', amount: D(777), tipAmount: D(0), status: 'PAID' },
  ],
  items: [],
  discounts: [],
  categoryOfProduct: new Map(),
  categoryNames: new Map(),
  userNames: new Map(),
  channelKinds: new Map([['ch-sw', 'SWIGGY'], ['ch-zo', 'ZOMATO'], ['ch-own', 'OWN']]),
});

describe('computeDayTotals channels', () => {
  it('splits paid orders by channel in a fixed order, at their grand total', () => {
    const t = computeDayTotals(facts());
    expect(t.channels).toEqual([
      { kind: 'POS', orders: 1, net: '500.00' },
      { kind: 'QR', orders: 1, net: '300.00' },
      { kind: 'SWIGGY', orders: 1, net: '1195.00' },
      { kind: 'ZOMATO', orders: 1, net: '400.00' },
      { kind: 'OWN', orders: 1, net: '777.00' },
    ]);
  });

  it('leaves out channels with no paid order, and is empty on an empty day', () => {
    const f = facts();
    f.orders = f.orders.filter((o) => o.id === 'sw');
    expect(computeDayTotals(f).channels).toEqual([{ kind: 'SWIGGY', orders: 1, net: '1195.00' }]);
    expect(computeDayTotals({ ...f, orders: [] }).channels).toEqual([]);
  });

  it('a day without any online data (old callers) is all POS', () => {
    const f = facts();
    const old = { ...f, channelKinds: undefined, orders: [order('a', 100, { type: 'DINE_IN' })] };
    expect(computeDayTotals(old).channels).toEqual([{ kind: 'POS', orders: 1, net: '100.00' }]);
  });

  it('the AGGREGATOR tender is its own payment line and never counts as cash expected', () => {
    const t = computeDayTotals(facts());
    expect(t.byPayment.find((p) => p.method === 'AGGREGATOR')).toEqual({ method: 'AGGREGATOR', count: 2, amount: '1595.00' });
    expect(t.cashExpected).toBe('1277.00'); // 500 + 777 cash only
    expect(t.net).toBe('3172.00');
  });
});
