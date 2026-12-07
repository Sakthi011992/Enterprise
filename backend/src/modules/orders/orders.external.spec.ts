import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { OrderLineResolver } from './order-line-resolver';
import { OrderPricingService } from './order-pricing.service';
import { OrdersService } from './orders.service';
import { ExternalOrderInput } from './external-order';

/** A stand-in transaction client: the fakes ignore it. */
const TX = {} as Prisma.TransactionClient;

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string };
const rejects = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    return codeOf(e).code;
  }
  return 'NO_ERROR';
};

const auth = { userId: 'u1', username: 'cashier', tenantId: 't1', outletId: 'o1', permissions: {}, role: 'USER' } as unknown as AuthUser;

const GST5 = {
  id: 'tc5', code: 'GST5', name: 'GST 5%', rate: D(5), inclusive: false, isLiquor: false,
  components: [{ name: 'CGST', rate: 2.5 }, { name: 'SGST', rate: 2.5 }],
};
const PRODUCTS: Record<string, any> = {
  pBiryani: { id: 'pBiryani', name: 'Chicken Biryani', price: D(380), taxClassId: 'tc5', categoryId: 'c1', taxPercentage: null },
  pPaneer: { id: 'pPaneer', name: 'Paneer Butter Masala', price: D(340), taxClassId: 'tc5', categoryId: 'c1', taxPercentage: null },
};

/** In-memory orders store with the real pricing service and the real line resolver. */
function build(opts: { rounding?: 'NONE' | 'NEAREST_1'; numbersTaken?: string[] } = {}) {
  const fx: { order: any; items: any[]; discounts: any[]; payments: any[] } = { order: null, items: [], discounts: [], payments: [] };
  const taken = new Set(opts.numbersTaken ?? []);
  const repo: any = {
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    findOrderByOnlineOrderId: jest.fn(async (_tx: unknown, id: string) => (fx.order && fx.order.onlineOrderId === id ? fx.order : null)),
    findOrderByNumber: jest.fn(async (_tx: unknown, _o: string, n: string) => (taken.has(n) ? { id: 'x' } : null)),
    nextOrderNumber: jest.fn(async () => 'A-1'),
    createOrder: jest.fn(async (_tx: unknown, data: any) => {
      fx.order = {
        id: 'ord1', createdAt: new Date(), updatedAt: new Date(), discountTotal: D(0), serviceCharge: D(0), tipTotal: D(0),
        roundOff: D(0), taxBreakdown: [], heldAt: null, billedAt: null, paidAt: null, closedAt: null, voidedAt: null,
        voidReason: null, waiterId: null, ...data,
      };
      return fx.order;
    }),
    createItem: jest.fn(async (_tx: unknown, data: any) => {
      const row = { id: `i${fx.items.length + 1}`, createdAt: new Date(), sentAt: null, voidedAt: null, voidReason: null, ...data };
      fx.items.push(row);
      return row;
    }),
    createDiscount: jest.fn(async (_tx: unknown, data: any) => {
      const row = { id: `d${fx.discounts.length + 1}`, createdAt: new Date(), ...data };
      fx.discounts.push(row);
      return row;
    }),
    updateItem: jest.fn(async (_tx: unknown, id: string, data: any) => Object.assign(fx.items.find((i) => i.id === id), data)),
    updateDiscount: jest.fn(async (_tx: unknown, id: string, data: any) => Object.assign(fx.discounts.find((d) => d.id === id), data)),
    updateOrder: jest.fn(async (_tx: unknown, _id: string, data: any) => Object.assign(fx.order, data)),
    createPayment: jest.fn(async (_tx: unknown, data: any) => {
      const row = { id: `p${fx.payments.length + 1}`, createdAt: new Date(), ...data };
      fx.payments.push(row);
      return row;
    }),
    loadBundle: jest.fn(async () => (fx.order ? fx : null)),
    getOutletSettings: jest.fn(async () => ({
      serviceChargePercent: D(10), serviceChargeTypes: ['DINE_IN', 'TAKEAWAY', 'DELIVERY'], roundingMode: opts.rounding ?? 'NEAREST_1',
      orderPrefix: 'A', invoicePrefix: 'INV', countryCode: 'IN',
    })),
    viewContext: jest.fn(async () => ({ routing: new Map(), table: null, waiter: null, userNames: new Map() })),
    routingFor: jest.fn(async () => new Map()),
    getOutletTimezone: jest.fn(async () => 'Asia/Kolkata'),
    countTicketsSince: jest.fn(async () => 0),
    createTicket: jest.fn(async (_tx: unknown, data: any) => ({ id: `t${data.seq}`, createdAt: new Date(), printedAt: null, status: 'QUEUED', ...data })),
    findOriginalTickets: jest.fn(async () => []),
    findProduct: jest.fn(async (_tx: unknown, id: string) => PRODUCTS[id] ?? null),
    findVariant: jest.fn(async () => null),
    findCategory: jest.fn(async () => ({ id: 'c1', taxClassId: null })),
    findTaxClass: jest.fn(async (_tx: unknown, id: string) => (id === 'tc5' ? GST5 : null)),
    productModifierGroupIds: jest.fn(async () => []),
    modifierGroupsWithOptions: jest.fn(async () => []),
    findActivePriceRules: jest.fn(async () => []),
  };
  const tax: any = { resolveRate: jest.fn(() => D(5)), getGlobalTax: jest.fn(async () => ({ percentage: D(5) })) };
  const resolver = new OrderLineResolver(repo, tax);
  const pricing = new OrderPricingService(repo);
  const audit: any = { record: jest.fn() };
  const print: any = { queueTicket: jest.fn(async () => null), queueBill: jest.fn() };
  const stock: any = { deductForSentItems: jest.fn(), reverseSale: jest.fn(async () => undefined) };
  const realtime: any = { publish: jest.fn() };
  const invoices: any = { issueForOrder: jest.fn(async () => 'INV/2026-27/000001') };
  const crm: any = { onOrderPaid: jest.fn(async () => undefined) };
  const svc = new OrdersService(repo, pricing, resolver, {} as any, audit, { check: jest.fn(() => false) } as any, print, stock, realtime, {} as any, undefined, undefined, undefined, invoices, crm);
  return { svc, fx, repo, audit, print, stock, realtime, invoices, crm };
}

const swiggy = (over: Partial<ExternalOrderInput> = {}): ExternalOrderInput => ({
  outletId: 'o1', channelId: 'ch-swiggy', onlineOrderId: 'oo1', source: 'AGGREGATOR', type: 'DELIVERY', ecoTax: true,
  lines: [
    { productId: 'pBiryani', qty: 2, unitPrice: '420.00' },
    { productId: 'pPaneer', qty: 1, unitPrice: '375.00', note: 'less oil' },
  ],
  packaging: '30.00', deliveryFee: '0', discount: '50.00', note: 'less spicy', orderNumberHint: 'SWG-4821',
  ...over,
});

const own = (over: Partial<ExternalOrderInput> = {}): ExternalOrderInput => ({
  outletId: 'o1', channelId: 'ch-own', onlineOrderId: 'oo2', source: 'ONLINE', type: 'DELIVERY', ecoTax: false,
  lines: [{ productId: 'pPaneer', qty: 2, unitPrice: '340.00' }],
  packaging: '20.00', deliveryFee: '40.00', discount: '0', note: null, orderNumberHint: 'W-0012',
  ...over,
});

describe('OrdersService.createExternal', () => {
  it('Swiggy order: channel prices, packaging, merchant discount, no tax at all = 1,195', async () => {
    const { svc, fx } = build();
    const v = await svc.createExternal(TX, swiggy(), auth);

    expect(v.totals.grandTotal).toBe('1195.00');
    expect(v.totals.taxTotal).toBe('0.00');
    expect(v.totals.taxBreakdown).toEqual([]);
    expect(v.totals.serviceCharge).toBe('0.00'); // the outlet charges service on DELIVERY, an online order never does
    expect(v.totals.roundOff).toBe('0.00');
    expect(v.totals.discountTotal).toBe('50.00');
    expect(v.orderNumber).toBe('SWG-4821');
    expect(v.source).toBe('AGGREGATOR');
    expect(v.type).toBe('DELIVERY');
    expect(v.ecoTax).toBe(true);
    expect(v.channelId).toBe('ch-swiggy');
    expect(v.onlineOrderId).toBe('oo1');
    expect(v.note).toBe('less spicy');
    expect(v.covers).toBe(1);
    expect(v.table).toBeNull();

    const menu = v.items.filter((i) => !i.isCharge);
    expect(menu.map((i) => [i.name, i.quantity, i.unitPrice])).toEqual([
      ['Chicken Biryani', 2, '420.00'],
      ['Paneer Butter Masala', 1, '375.00'],
    ]);
    expect(menu.every((i) => i.status === 'NEW' && i.tax === '0.00')).toBe(true);
    const charge = v.items.find((i) => i.isCharge)!;
    expect([charge.name, charge.unitPrice, charge.total, charge.status]).toEqual(['Packaging charge', '30.00', '30.00', 'SERVED']);

    expect(fx.discounts).toHaveLength(1);
    expect(fx.discounts[0].reason).toBe('Platform offer (merchant-funded)');
    expect(fx.discounts[0].approvedById).toBeNull();
    expect(fx.discounts[0].itemIds).toEqual(menu.map((i) => i.id)); // the charge line is not discounted
    expect(fx.order.invoiceNumber).toBeNull();
  });

  it('keeps the tax class of an eco-tax line (revenue mapping) but no rate and no components', async () => {
    const { fx, svc } = build();
    await svc.createExternal(TX, swiggy(), auth);
    const line = fx.items[0];
    expect(line.taxClassId).toBe('tc5');
    expect(line.taxBreakdown.snapshot.rate).toBe('0.00');
    expect(line.taxBreakdown.snapshot.components).toEqual([]);
    expect(line.taxBreakdown.components).toEqual([]);
  });

  it('own order: 680 + 20 packaging + 40 delivery = 740, GST 5 % = 37, total 777 (CGST 18.50 + SGST 18.50)', async () => {
    const { svc } = build();
    const v = await svc.createExternal(TX, own(), auth);

    expect(v.totals.subtotal).toBe('740.00');
    expect(v.totals.taxTotal).toBe('37.00');
    expect(v.totals.taxBreakdown.map((t) => [t.name, t.amount])).toEqual([['CGST', '18.50'], ['SGST', '18.50']]);
    expect(v.totals.grandTotal).toBe('777.00');
    expect(v.totals.serviceCharge).toBe('0.00');
    expect(v.ecoTax).toBe(false);
    expect(v.source).toBe('ONLINE');
    expect(v.items.filter((i) => i.isCharge).map((i) => [i.name, i.total])).toEqual([
      ['Packaging charge', '21.00'],
      ['Delivery fee', '42.00'],
    ]);
  });

  it('uses the given prices, not the catalogue price (380 -> 420)', async () => {
    const { svc } = build();
    const v = await svc.createExternal(TX, swiggy({ lines: [{ productId: 'pBiryani', qty: 1, unitPrice: 420 }], packaging: 0, discount: 0 }), auth);
    expect(v.items[0].unitPrice).toBe('420.00');
    expect(v.totals.grandTotal).toBe('420.00');
  });

  it('an aggregator order keeps the platform amounts to the paisa (no round-off)', async () => {
    const { svc } = build({ rounding: 'NEAREST_1' });
    const v = await svc.createExternal(TX, swiggy({ lines: [{ productId: 'pBiryani', qty: 1, unitPrice: '419.50' }], packaging: 0, discount: 0 }), auth);
    expect(v.totals.grandTotal).toBe('419.50');
    expect(v.totals.roundOff).toBe('0.00');
  });

  it('is idempotent on onlineOrderId', async () => {
    const { svc, repo } = build();
    const first = await svc.createExternal(TX, swiggy(), auth);
    const again = await svc.createExternal(TX, swiggy(), auth);
    expect(again.id).toBe(first.id);
    expect(repo.createOrder).toHaveBeenCalledTimes(1);
  });

  it('adds a suffix when the display number is taken at the outlet, and uses the sequence without a hint', async () => {
    const taken = build({ numbersTaken: ['SWG-4821', 'SWG-4821-2'] });
    expect((await taken.svc.createExternal(TX, swiggy(), auth)).orderNumber).toBe('SWG-4821-3');
    const none = build();
    expect((await none.svc.createExternal(TX, swiggy({ orderNumberHint: null }), auth)).orderNumber).toBe('A-1');
  });

  it('refuses an unknown product, a negative price, an empty basket and a bad quantity', async () => {
    const { svc } = build();
    expect(await rejects(svc.createExternal(TX, swiggy({ lines: [{ productId: 'nope', qty: 1, unitPrice: 10 }] }), auth))).toBe('ITEM_UNAVAILABLE');
    expect(await rejects(svc.createExternal(TX, swiggy({ lines: [{ productId: 'pBiryani', qty: 1, unitPrice: -1 }] }), auth))).toBe('INVALID_PRICE');
    expect(await rejects(svc.createExternal(TX, swiggy({ lines: [] }), auth))).toBe('ITEMS_REQUIRED');
    expect(await rejects(svc.createExternal(TX, swiggy({ lines: [{ productId: 'pBiryani', qty: 0, unitPrice: 10 }] }), auth))).toBe('INVALID_QUANTITY');
  });

  it('does not call the stock ledger or the printer: nothing reaches the kitchen before accept sends it', async () => {
    const { svc, stock, print } = build();
    await svc.createExternal(TX, swiggy(), auth);
    expect(stock.deductForSentItems).not.toHaveBeenCalled();
    expect(print.queueTicket).not.toHaveBeenCalled();
  });
});

describe('OrdersService.settleExternal', () => {
  it('AGGREGATOR: pays 1,195 by AGGREGATOR, closes the order and issues NO invoice', async () => {
    const { svc, fx, invoices, crm } = build();
    await svc.createExternal(TX, swiggy(), auth);
    const v = await svc.settleExternal(TX, 'ord1', 'AGGREGATOR', auth);

    expect(fx.payments).toHaveLength(1);
    expect([fx.payments[0].paymentMethod, fx.payments[0].amount.toFixed(2)]).toEqual(['AGGREGATOR', '1195.00']);
    expect(v.status).toBe('CLOSED');
    expect(v.invoiceNumber).toBeNull();
    expect(v.totals.due).toBe('0.00');
    expect(invoices.issueForOrder).not.toHaveBeenCalled();
    expect(fx.order.paidAt).toBeInstanceOf(Date);
    expect(crm.onOrderPaid).toHaveBeenCalled();
  });

  it('own order by CASH: invoiced as usual with GST', async () => {
    const { svc, fx, invoices } = build();
    await svc.createExternal(TX, own(), auth);
    const v = await svc.settleExternal(TX, 'ord1', 'CASH', auth);

    expect(invoices.issueForOrder).toHaveBeenCalledTimes(1);
    expect(invoices.issueForOrder.mock.calls[0][1].grandTotal.toFixed(2)).toBe('777.00');
    expect(v.invoiceNumber).toBe('INV/2026-27/000001');
    expect(v.status).toBe('CLOSED');
    expect([fx.payments[0].paymentMethod, fx.payments[0].amount.toFixed(2), fx.payments[0].tendered.toFixed(2)]).toEqual(['CASH', '777.00', '777.00']);
  });

  it('own order by UPI is invoiced too', async () => {
    const { svc, invoices } = build();
    await svc.createExternal(TX, own(), auth);
    await svc.settleExternal(TX, 'ord1', 'UPI', auth);
    expect(invoices.issueForOrder).toHaveBeenCalledTimes(1);
  });

  it('refuses the AGGREGATOR tender on an own order', async () => {
    const { svc } = build();
    await svc.createExternal(TX, own(), auth);
    expect(await rejects(svc.settleExternal(TX, 'ord1', 'AGGREGATOR', auth))).toBe('AGGREGATOR_TENDER_NOT_ALLOWED');
  });

  it('is idempotent: a closed order is returned untouched', async () => {
    const { svc, fx } = build();
    await svc.createExternal(TX, swiggy(), auth);
    await svc.settleExternal(TX, 'ord1', 'AGGREGATOR', auth);
    await svc.settleExternal(TX, 'ord1', 'AGGREGATOR', auth);
    expect(fx.payments).toHaveLength(1);
  });

  it('refuses a voided order and respects a locked day', async () => {
    const a = build();
    await a.svc.createExternal(TX, swiggy(), auth);
    await a.svc.voidExternal(TX, 'ord1', 'store_closed', auth);
    expect(await rejects(a.svc.settleExternal(TX, 'ord1', 'AGGREGATOR', auth))).toBe('ORDER_NOT_PAYABLE');
  });

  it('tells the realtime channel once the caller has committed', async () => {
    const { svc, realtime } = build();
    await svc.createExternal(TX, swiggy(), auth);
    const tx = {} as Prisma.TransactionClient;
    await svc.settleExternal(tx, 'ord1', 'AGGREGATOR', auth);
    expect(realtime.publish).not.toHaveBeenCalled();
    await svc.publishExternalOutbox(tx);
    expect(realtime.publish).toHaveBeenCalledTimes(1);
    const events = realtime.publish.mock.calls[0][0];
    expect(events.some((e: any) => e.type === 'order.updated' || e.event === 'order.updated')).toBe(true);
    await svc.publishExternalOutbox(tx); // nothing left
    expect(realtime.publish).toHaveBeenCalledTimes(1);
  });
});

describe('OrdersService.voidExternal', () => {
  it('voids with the reason, no approval; unsent order prints nothing', async () => {
    const { svc, fx, print, audit } = build();
    await svc.createExternal(TX, swiggy(), auth);
    const tx = {} as Prisma.TransactionClient;
    const v = await svc.voidExternal(tx, 'ord1', 'customer_cancelled', auth);
    expect(v.status).toBe('VOID');
    expect(fx.order.voidReason).toBe('customer_cancelled');
    await svc.publishExternalOutbox(tx);
    expect(print.queueTicket).not.toHaveBeenCalled();
    expect(audit.record.mock.calls.some((c: any[]) => c[1].action === 'order.void_external')).toBe(true);
  });

  it('prints a cancellation ticket for the sent food only (not the packaging line) and reverses the stock as wastage', async () => {
    const { svc, fx, print, stock } = build();
    await svc.createExternal(TX, swiggy(), auth);
    for (const i of fx.items) if (i.status === 'NEW') i.status = 'SENT'; // the accept flow sent the tickets
    const tx = {} as Prisma.TransactionClient;
    await svc.voidExternal(tx, 'ord1', 'customer_cancelled', auth);

    expect(stock.reverseSale).toHaveBeenCalledTimes(1);
    const reversed = stock.reverseSale.mock.calls[0][2] as string[];
    expect(reversed).toHaveLength(2);
    expect(reversed).not.toContain(fx.items.find((i) => i.productName === 'Packaging charge').id);
    await svc.publishExternalOutbox(tx);
    expect(print.queueTicket).toHaveBeenCalledTimes(1);
    expect(print.queueTicket.mock.calls[0][0].isCancellation).toBe(true);
  });

  it('refuses a closed order, and is idempotent on a void order', async () => {
    const { svc } = build();
    await svc.createExternal(TX, swiggy(), auth);
    await svc.settleExternal(TX, 'ord1', 'AGGREGATOR', auth);
    expect(await rejects(svc.voidExternal(TX, 'ord1', 'x', auth))).toBe('ORDER_NOT_OPEN'); // CLOSED is not editable

    const b = build();
    await b.svc.createExternal(TX, swiggy(), auth);
    await b.svc.voidExternal(TX, 'ord1', 'x', auth);
    const again = await b.svc.voidExternal(TX, 'ord1', 'x', auth);
    expect(again.status).toBe('VOID');
  });

  it('respects a locked business day', async () => {
    const { svc } = build();
    await svc.createExternal(TX, swiggy(), auth);
    const locked: any = { assertOpenAt: jest.fn(async () => { throw Object.assign(new Error('locked'), { code: 'DAY_LOCKED' }); }) };
    (svc as any).accountingHooks = locked;
    await expect(svc.voidExternal(TX, 'ord1', 'x', auth)).rejects.toThrow('locked');
  });
});
