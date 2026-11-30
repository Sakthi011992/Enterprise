import { Prisma } from '@prisma/client';
import { toOrderView } from './order-view';

/** Phase 6 R-B: the order view carries the attached customer for the POS chip. */
const D = (v: number) => new Prisma.Decimal(v);
const bundle: any = {
  order: {
    id: 'o1', orderNumber: 'A-1', type: 'DINE_IN', source: 'POS', status: 'OPEN', covers: 2, createdAt: new Date(), heldAt: null,
    billedAt: null, paidAt: null, note: null, subtotal: D(0), discountTotal: D(0), serviceCharge: D(0), taxAmount: D(0),
    taxBreakdown: [], roundOff: D(0), grandTotal: D(0), tipTotal: D(0), invoiceNumber: null,
  },
  items: [], discounts: [], payments: [],
};
const ctx: any = { routing: new Map(), table: null, waiter: null, userNames: new Map() };

describe('toOrderView customer', () => {
  it('is null when the order has no customer (and when the context omits it)', () => {
    expect(toOrderView(bundle, ctx).customer).toBeNull();
  });

  it('exposes id, name, tier key and points balance', () => {
    const customer = { id: 'c1', name: 'Anita P', tier: 'SILVER', pointsBalance: 48 };
    expect(toOrderView(bundle, { ...ctx, customer }).customer).toEqual(customer);
  });
});
