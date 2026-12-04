import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PaymentsService } from './payments.service';
import { AuthUser } from '../../common/decorators/current-user.decorator';

/** Phase 7 A-C: HOUSE_ACCOUNT lines in PaymentsService.settle. */

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    return { status: (e as HttpException).getStatus(), code: ((e as HttpException).getResponse() as { code: string }).code };
  }
  throw new Error('expected the call to fail');
};
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

function build(grand: number, opts: { customerId?: string | null; canCharge?: boolean; hooks?: any | null } = {}) {
  const fx: any = {
    order: {
      id: 'ord1', outletId: 'o1', status: 'SENT', type: 'DINE_IN', tableId: 'tb1', invoiceNumber: null,
      subtotal: D(grand), taxAmount: D(0), grandTotal: D(grand), discountTotal: D(0), serviceCharge: D(0),
      roundOff: D(0), tipTotal: D(0), taxBreakdown: [], covers: 2, waiterId: null, heldAt: null, billedAt: null,
      paidAt: null, closedAt: null, voidedAt: null, voidReason: null, note: null, createdAt: new Date(), orderNumber: 'A-1',
      customerId: opts.customerId === undefined ? 'c1' : opts.customerId,
    },
    items: [], discounts: [], payments: [] as any[],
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
  const hooks =
    opts.hooks === null
      ? undefined
      : opts.hooks ?? { onHouseCharge: jest.fn(async () => undefined), assertOpen: jest.fn(async () => undefined), assertOpenAt: jest.fn(async () => undefined) };
  const print: any = { openDrawer: jest.fn(async () => null) };
  const permissions: any = { check: jest.fn((_u: unknown, key: string) => (key === 'accounting.receivables' ? opts.canCharge !== false : true)) };
  const svc = new PaymentsService(
    repo, orders, { recalc: jest.fn(async () => fx) } as any, { issueForOrder: jest.fn(async () => 'INV/1') } as any, {} as any,
    { record: jest.fn() } as any, permissions, print, { onOrderPaid: jest.fn() } as any, { publish: jest.fn() } as any,
    undefined, undefined, undefined, hooks,
  );
  return { svc, fx, hooks, print, repo };
}

describe('PaymentsService: HOUSE_ACCOUNT lines', () => {
  it('charges the order\'s customer inside the transaction with the payment id and amount, and never opens the drawer', async () => {
    const { svc, hooks, print, fx } = build(15500);
    const res = await svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 15500 }] }, auth);
    expect(hooks.onHouseCharge).toHaveBeenCalledTimes(1);
    const [, args] = hooks.onHouseCharge.mock.calls[0];
    expect(args).toMatchObject({ orderId: 'ord1', paymentId: 'p1', customerId: 'c1' });
    expect((args.amount as Prisma.Decimal).toFixed(2)).toBe('15500.00');
    expect(fx.payments[0]).toMatchObject({ paymentMethod: 'HOUSE_ACCOUNT', tendered: null, changeGiven: null });
    expect(print.openDrawer).not.toHaveBeenCalled();
    expect(res.order.status).toBe('PAID');
    expect(res.change).toBe('0.00');
  });

  it('is part of a split: the house line plus cash opens the drawer once, and the tip goes on the cash line', async () => {
    const { svc, hooks, print, fx } = build(1000);
    await svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 600 }, { method: 'CASH' as any, amount: 400 }], tipAmount: 50 }, auth);
    expect(hooks.onHouseCharge).toHaveBeenCalledTimes(1);
    expect(print.openDrawer).toHaveBeenCalledTimes(1);
    expect(fx.payments[0].tipAmount.toFixed(2)).toBe('0.00');
    expect(fx.payments[1].tipAmount.toFixed(2)).toBe('50.00');
  });

  it('refuses an order without a customer, writing no payment', async () => {
    const { svc, fx, hooks } = build(500, { customerId: null });
    const r = await codeOf(svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 500 }] }, auth));
    expect(r).toEqual({ status: 400, code: 'HOUSE_NO_CUSTOMER' });
    expect(fx.payments).toHaveLength(0);
    expect(hooks.onHouseCharge).not.toHaveBeenCalled();
  });

  it('needs accounting.receivables LIMITED, a single house line, and the accounting hooks', async () => {
    const denied = build(500, { canCharge: false });
    expect(await codeOf(denied.svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 500 }] }, auth))).toEqual({ status: 403, code: 'PERMISSION_DENIED' });
    const two = build(500);
    expect((await codeOf(two.svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 200 }, { method: 'HOUSE_ACCOUNT' as any, amount: 300 }] }, auth))).code).toBe('HOUSE_SINGLE_LINE');
    const none = build(500, { hooks: null });
    expect(await codeOf(none.svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 500 }] }, auth))).toEqual({ status: 409, code: 'HOUSE_ACCOUNT_UNAVAILABLE' });
  });

  it('lets the credit limit error from the charge through (the real transaction rolls the payment back)', async () => {
    const limit = new HttpException({ statusCode: 409, code: 'HOUSE_LIMIT_EXCEEDED', message: 'x' }, 409);
    const { svc } = build(500, { hooks: { onHouseCharge: jest.fn(async () => { throw limit; }), assertOpenAt: jest.fn(async () => undefined) } });
    expect(await codeOf(svc.pay('ord1', { payments: [{ method: 'HOUSE_ACCOUNT' as any, amount: 500 }] }, auth))).toEqual({ status: 409, code: 'HOUSE_LIMIT_EXCEEDED' });
  });
});
