import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { PaymentsService } from './payments.service';

/** Phase 10 N-D: an AGGREGATOR tender never issues a tax invoice and belongs to aggregator orders only. */
const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    return ((e as HttpException).getResponse() as { code: string }).code;
  }
  return 'NO_ERROR';
};
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

function build(source: string, grand = 1195) {
  const fx = {
    order: {
      id: 'ord1', outletId: 'o1', status: 'SENT', type: 'DELIVERY', tableId: null, invoiceNumber: null, source,
      subtotal: D(grand), taxAmount: D(0), grandTotal: D(grand), discountTotal: D(0), serviceCharge: D(0), roundOff: D(0),
      tipTotal: D(0), taxBreakdown: [], covers: 1, waiterId: null, heldAt: null, billedAt: null, paidAt: null, closedAt: null,
      voidedAt: null, voidReason: null, note: null, createdAt: new Date(), orderNumber: 'SWG-4821',
    },
    items: [],
    discounts: [],
    payments: [] as any[],
  };
  const repo: any = {
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    createPayment: jest.fn(async (_tx: unknown, data: any) => {
      const row = { id: `p${fx.payments.length + 1}`, createdAt: new Date(), status: 'PAID', ...data };
      fx.payments.push(row);
      return row;
    }),
  };
  const orders: any = {
    loadBundle: jest.fn(async () => fx),
    updateOrder: jest.fn(async (_tx: unknown, _id: string, data: any) => Object.assign(fx.order, data)),
    setTableStatus: jest.fn(),
    getOutletSettings: jest.fn(async () => ({ countryCode: 'IN', invoicePrefix: 'INV' })),
    viewContext: jest.fn(async () => ({ routing: new Map(), table: null, waiter: null, userNames: new Map() })),
  };
  const pricing: any = { recalc: jest.fn(async () => fx) };
  const invoices: any = { issueForOrder: jest.fn(async () => 'INV/2026-27/000001') };
  const svc = new PaymentsService(
    repo, orders, pricing, invoices, {} as any, { record: jest.fn() } as any, { check: jest.fn(() => false) } as any,
    { openDrawer: jest.fn() } as any, { onOrderPaid: jest.fn() } as any, { publish: jest.fn() } as any,
  );
  return { svc, fx, invoices };
}

describe('PaymentsService.pay with the AGGREGATOR tender', () => {
  it('settles an aggregator order with no tax invoice and no invoice number', async () => {
    const { svc, fx, invoices } = build('AGGREGATOR');
    const res = await svc.pay('ord1', { payments: [{ method: 'AGGREGATOR' as any, amount: 1195 }] }, auth);
    expect(res.order.status).toBe('CLOSED');
    expect(res.order.invoiceNumber).toBeNull();
    expect(invoices.issueForOrder).not.toHaveBeenCalled();
    expect(fx.payments[0].paymentMethod).toBe('AGGREGATOR');
  });

  it('an aggregator order paid in cash still gets no invoice of ours (the platform invoices the customer)', async () => {
    const { svc, invoices } = build('AGGREGATOR');
    const res = await svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 1195 }] }, auth);
    expect(res.order.invoiceNumber).toBeNull();
    expect(invoices.issueForOrder).not.toHaveBeenCalled();
  });

  it('refuses the AGGREGATOR tender on a POS or own order and writes no payment', async () => {
    for (const source of ['POS', 'ONLINE']) {
      const { svc, fx } = build(source);
      expect(await codeOf(svc.pay('ord1', { payments: [{ method: 'AGGREGATOR' as any, amount: 1195 }] }, auth))).toBe('AGGREGATOR_TENDER_NOT_ALLOWED');
      expect(fx.payments).toHaveLength(0);
    }
  });

  it('own and POS orders are invoiced as before', async () => {
    const { svc, invoices } = build('ONLINE', 777);
    const res = await svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 777 }] }, auth);
    expect(invoices.issueForOrder).toHaveBeenCalledTimes(1);
    expect(res.order.invoiceNumber).toBe('INV/2026-27/000001');
  });
});
