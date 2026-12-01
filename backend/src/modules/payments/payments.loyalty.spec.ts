import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PaymentsService } from './payments.service';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { CrmHooks } from '../crm/crm-hooks';

/** Phase 6 R-B: LOYALTY lines, the paid hook and the refund hook in PaymentsService. */

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string };
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

function build(grand: number, status = 'SENT') {
  const fx: any = {
    order: {
      id: 'ord1', outletId: 'o1', status, type: 'DINE_IN', tableId: 'tb1', invoiceNumber: null,
      subtotal: D(grand), taxAmount: D(0), grandTotal: D(grand), discountTotal: D(0), serviceCharge: D(0),
      roundOff: D(0), tipTotal: D(0), taxBreakdown: [], covers: 2, waiterId: null, heldAt: null, billedAt: null,
      paidAt: null, closedAt: null, voidedAt: null, voidReason: null, note: null, createdAt: new Date(), orderNumber: 'A-1',
      customerId: 'c1',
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
  const calls: string[] = [];
  const hooks = new CrmHooks();
  const handlers = {
    onOrderPaid: jest.fn(async () => { calls.push('paid'); }),
    onRefund: jest.fn(async () => { calls.push('refund'); }),
    redeem: jest.fn(async () => { calls.push('redeem'); }),
    findOrCreateByPhone: jest.fn(),
    attachGuestOrder: jest.fn(),
  };
  hooks.bind(handlers as any);
  const print: any = { openDrawer: jest.fn(async () => null) };
  const tabs: any = { onOrderPaid: jest.fn(async () => { calls.push('tab'); }) };
  const permissions: any = { check: jest.fn(() => true) };
  const make = (h?: CrmHooks) =>
    new PaymentsService(repo, orders, { recalc: jest.fn(async () => fx) } as any, { issueForOrder: jest.fn(async () => 'INV/1') } as any, {} as any, { record: jest.fn() } as any, permissions, print, tabs, { publish: jest.fn() } as any, undefined, h);
  return { svc: make(hooks), make, fx, handlers, print, calls, hooks };
}

describe('PaymentsService: LOYALTY lines', () => {
  it('redeems inside the transaction with the payment id, the amount and the amount due, and never opens the drawer', async () => {
    const { svc, handlers, print, fx } = build(1000);
    await svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10, points: 40 }, { method: 'UPI' as any, amount: 990, reference: 'U1' }] }, auth);
    expect(handlers.redeem).toHaveBeenCalledWith(expect.anything(), { orderId: 'ord1', paymentId: 'p1', points: 40, amount: 10, amountDue: 1000, createdById: 'u1' });
    expect(fx.payments[0]).toMatchObject({ paymentMethod: 'LOYALTY', tendered: null, changeGiven: null });
    expect(print.openDrawer).not.toHaveBeenCalled();
  });

  it('a points line alone never opens the drawer; the drawer opens once when real cash is also taken', async () => {
    const a = build(1000);
    await a.svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 100, points: 400 }] }, auth);
    expect(a.print.openDrawer).not.toHaveBeenCalled();
    const b = build(1000);
    await b.svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 100, points: 400 }, { method: 'CASH' as any, amount: 900 }] }, auth);
    expect(b.print.openDrawer).toHaveBeenCalledTimes(1);
  });

  it('puts the tip on a money line, not on the points line', async () => {
    const { svc, fx } = build(1000);
    await svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10, points: 40 }, { method: 'CARD' as any, amount: 990 }], tipAmount: 20 }, auth);
    expect(fx.payments[0].tipAmount.toFixed(2)).toBe('0.00');
    expect(fx.payments[1].tipAmount.toFixed(2)).toBe('20.00');
  });

  it('needs the points count and allows one points line only', async () => {
    const { svc, fx, handlers } = build(1000);
    const noPoints = await svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10 }] }, auth).catch((e) => e);
    expect(codeOf(noPoints).code).toBe('LOYALTY_POINTS_MISMATCH');
    const two = await svc
      .pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10, points: 40 }, { method: 'LOYALTY' as any, amount: 10, points: 40 }] }, auth)
      .catch((e) => e);
    expect(codeOf(two).code).toBe('LOYALTY_OVER_LIMIT');
    expect(fx.payments).toHaveLength(0);
    expect(handlers.redeem).not.toHaveBeenCalled();
  });

  it('a redeem error from the CRM bubbles up so the whole payment rolls back', async () => {
    const { svc, handlers } = build(1000);
    const { apiError } = await import('../../common/filters/api-error');
    handlers.redeem.mockRejectedValueOnce(apiError(409, 'LOYALTY_INSUFFICIENT', 'Not enough points'));
    const err = await svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10, points: 40 }] }, auth).catch((e) => e);
    expect(codeOf(err).code).toBe('LOYALTY_INSUFFICIENT');
  });

  it('refuses a points line when the CRM is not loaded', async () => {
    const { make } = build(1000);
    const err = await make(undefined).pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10, points: 40 }] }, auth).catch((e) => e);
    expect(codeOf(err).code).toBe('LOYALTY_NO_CUSTOMER');
  });
});

describe('PaymentsService: CRM paid hook', () => {
  it('runs on the paid transition right after the tab hook, once, and not on a part payment', async () => {
    const { svc, handlers, calls } = build(300);
    await svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 100 }] }, auth);
    expect(handlers.onOrderPaid).not.toHaveBeenCalled();
    await svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 200 }] }, auth);
    expect(handlers.onOrderPaid).toHaveBeenCalledTimes(1);
    expect(handlers.onOrderPaid).toHaveBeenCalledWith(expect.anything(), 'ord1');
    expect(calls.filter((c) => c !== 'redeem')).toEqual(['tab', 'paid']);
  });

  it('redeem runs before the paid hook, so the points part is known when points are earned', async () => {
    const { svc, calls } = build(1000);
    await svc.pay('ord1', { payments: [{ method: 'LOYALTY' as any, amount: 10, points: 40 }, { method: 'CARD' as any, amount: 990 }] }, auth);
    expect(calls).toEqual(['redeem', 'tab', 'paid']);
  });

  it('works without the CRM (optional dependency)', async () => {
    const { make, fx } = build(300);
    await make(undefined).pay('ord1', { payments: [{ method: 'CARD' as any, amount: 300 }] }, auth);
    expect(fx.order.status).toBe('PAID');
  });
});

describe('PaymentsService.refund: CRM hook', () => {
  function paidOrder() {
    const s = build(1000, 'PAID');
    s.fx.payments.push(
      { id: 'a', amount: D(10), status: 'PAID', paymentMethod: 'LOYALTY', createdAt: new Date() },
      { id: 'b', amount: D(990), status: 'PAID', paymentMethod: 'CARD', createdAt: new Date() },
    );
    return s;
  }

  it('passes the cumulative refunded share of the original payments, after and before this refund', async () => {
    const { svc, handlers } = paidOrder();
    await svc.refund('ord1', { amount: 250, reason: 'Cold food' }, auth);
    expect(handlers.onRefund).toHaveBeenLastCalledWith(expect.anything(), 'ord1', 0.25, 0);
    await svc.refund('ord1', { amount: 250, reason: 'Cold food' }, auth);
    expect(handlers.onRefund).toHaveBeenLastCalledWith(expect.anything(), 'ord1', 0.5, 0.25);
    await svc.refund('ord1', { amount: 500, reason: 'Rest' }, auth);
    expect(handlers.onRefund).toHaveBeenLastCalledWith(expect.anything(), 'ord1', 1, 0.5);
    expect(handlers.onRefund).toHaveBeenCalledTimes(3);
  });

  it('exit test 3: refunding the whole bill reports ratio 1', async () => {
    const { svc, handlers } = paidOrder();
    await svc.refund('ord1', { amount: 1000, reason: 'Wrong bill' }, auth);
    expect(handlers.onRefund).toHaveBeenCalledWith(expect.anything(), 'ord1', 1, 0);
  });

  it('a refused refund does not touch the CRM', async () => {
    const { svc, handlers } = paidOrder();
    const err = await svc.refund('ord1', { amount: 5000, reason: 'x' }, auth).catch((e) => e);
    expect(codeOf(err).code).toBe('REFUND_EXCEEDS_PAID');
    expect(handlers.onRefund).not.toHaveBeenCalled();
  });
});
