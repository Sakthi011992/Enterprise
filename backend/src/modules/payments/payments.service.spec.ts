import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PaymentsService } from './payments.service';
import { RESERVATION_DEPOSIT_REFERENCE, TAB_DEPOSIT_REFERENCE } from './payment-references';
import { AuthUser } from '../../common/decorators/current-user.decorator';

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string };

const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

function fixture(grand: number, invoiceNumber: string | null = null) {
  return {
    order: {
      id: 'ord1', outletId: 'o1', status: 'SENT', type: 'DINE_IN', tableId: 'tb1', invoiceNumber,
      subtotal: D(grand), taxAmount: D(0), grandTotal: D(grand), discountTotal: D(0), serviceCharge: D(0),
      roundOff: D(0), tipTotal: D(0), taxBreakdown: [], covers: 2, waiterId: null, heldAt: null, billedAt: null,
      paidAt: null, closedAt: null, voidedAt: null, voidReason: null, note: null, createdAt: new Date(), orderNumber: 'A-1',
    },
    items: [],
    discounts: [],
    payments: [] as any[],
  };
}

function build(grand: number, invoiceNumber: string | null = null, reservationHooks?: any) {
  const fx = fixture(grand, invoiceNumber);
  const repo: any = {
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    createPayment: jest.fn(async (_tx: unknown, data: any) => {
      const row = { id: `p${fx.payments.length + 1}`, createdAt: new Date(), status: 'PAID', ...data };
      fx.payments.push(row);
      return row;
    }),
    findPayment: jest.fn(),
    markRefunded: jest.fn(),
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
  const print: any = { openDrawer: jest.fn(async () => null) };
  const svc = new PaymentsService(repo, orders, pricing, invoices, {} as any, { record: jest.fn() } as any, { check: jest.fn(() => false) } as any, print, { onOrderPaid: jest.fn() } as any, { publish: jest.fn() } as any, undefined, undefined, reservationHooks);
  return { svc, fx, orders, invoices, print };
}

describe('PaymentsService.pay', () => {
  it('gives cash change after the bill and the tip, and keeps the order open while part-paid', async () => {
    const { svc, fx, invoices, print } = build(300);

    const res = await svc.pay('ord1', {
      payments: [{ method: 'CASH' as any, amount: 250, tendered: 500 }],
      tipAmount: 25,
    }, auth);

    expect(res.change).toBe('225.00');
    expect(fx.payments[0].tipAmount.toFixed(2)).toBe('25.00');
    expect(fx.payments[0].changeGiven.toFixed(2)).toBe('225.00');
    expect(invoices.issueForOrder).not.toHaveBeenCalled();
    expect(fx.order.status).toBe('SENT');
    expect(print.openDrawer).toHaveBeenCalled();
  });

  it('does not open the drawer for a tab deposit line alone', async () => {
    const { svc, print } = build(300);
    await svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 200, reference: TAB_DEPOSIT_REFERENCE }] }, auth);
    expect(print.openDrawer).not.toHaveBeenCalled();
  });

  it('opens the drawer once when a tab deposit settles together with real cash', async () => {
    const { svc, print } = build(300);
    await svc.pay('ord1', {
      payments: [
        { method: 'CASH' as any, amount: 200, reference: TAB_DEPOSIT_REFERENCE },
        { method: 'CASH' as any, amount: 100 },
      ],
    }, auth);
    expect(print.openDrawer).toHaveBeenCalledTimes(1);
  });

  it('opens the drawer once for a plain cash payment', async () => {
    const { svc, print } = build(300);
    await svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 300 }] }, auth);
    expect(print.openDrawer).toHaveBeenCalledTimes(1);
  });

  it('refuses a payment above the balance due', async () => {
    const { svc, fx } = build(300);

    const err = await svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 350 }] }, auth).catch((e) => e);

    expect(err).toBeInstanceOf(HttpException);
    expect(codeOf(err).code).toBe('PAYMENT_EXCEEDS_DUE');
    expect(codeOf(err)).toMatchObject({ code: 'PAYMENT_EXCEEDS_DUE' });
    expect(fx.payments).toHaveLength(0);
  });

  it('splits tender across lines and settles on full payment, allocating the invoice number once', async () => {
    const { svc, fx, invoices, orders } = build(300);

    await svc.pay('ord1', {
      payments: [
        { method: 'UPI' as any, amount: 100, reference: 'UTR123' },
        { method: 'CARD' as any, amount: 200 },
      ],
    }, auth);

    expect(fx.order.status).toBe('PAID');
    expect(fx.order.invoiceNumber).toBe('INV/2026-27/000001');
    expect(invoices.issueForOrder).toHaveBeenCalledTimes(1);
    expect(orders.setTableStatus).toHaveBeenCalledWith(expect.anything(), 'tb1', 'CLEANING');
  });

  it('does not allocate a second invoice number for an order that already has one', async () => {
    const { svc, invoices } = build(300, 'INV/2026-27/000007');

    await svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 300 }] }, auth);

    expect(invoices.issueForOrder).not.toHaveBeenCalled();
  });

  it('refuses payment while a line has not been sent to the kitchen (QA B-1)', async () => {
    const { svc, fx, orders } = build(399);
    fx.items = [{ id: 'i1', status: 'NEW' }, { id: 'i2', status: 'SENT' }] as any;
    const err = await svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 399 }] }, auth).catch((e) => e);
    expect(codeOf(err).code).toBe('UNSENT_ITEMS');
    expect(fx.payments).toHaveLength(0);
    expect(orders.updateOrder).not.toHaveBeenCalled();
  });

  it('refuses cash handed over short of the amount owed', async () => {
    const { svc } = build(300);

    const err = await svc
      .pay('ord1', { payments: [{ method: 'CASH' as any, amount: 300, tendered: 200 }] }, auth)
      .catch((e) => e);

    expect(codeOf(err).code).toBe('TENDERED_TOO_LOW');
  });
});

describe('PaymentsService.pay: reservation deposit (Phase 6 R-C)', () => {
  const hooks = () => ({ applyDeposit: jest.fn(async (..._a: any[]) => undefined), onOrderPaid: jest.fn(async (..._a: any[]) => undefined) });

  it('validates the line through ReservationHooks.applyDeposit with the order, outlet, method and amount', async () => {
    const h = hooks();
    const { svc } = build(3000, null, h);
    await svc.pay('ord1', { payments: [{ method: 'UPI' as any, amount: 1500, reference: RESERVATION_DEPOSIT_REFERENCE }, { method: 'CARD' as any, amount: 1500 }] }, auth);
    expect(h.applyDeposit).toHaveBeenCalledTimes(1);
    expect(h.applyDeposit).toHaveBeenCalledWith(expect.anything(), { orderId: 'ord1', outletId: 'o1', method: 'UPI', amount: expect.anything() });
    expect(String(h.applyDeposit.mock.calls[0][1].amount)).toBe('1500');
  });

  it('stores the deposit as a payment line with the reference, in its original method', async () => {
    const h = hooks();
    const { svc, fx } = build(3000, null, h);
    await svc.pay('ord1', { payments: [{ method: 'UPI' as any, amount: 1500, reference: RESERVATION_DEPOSIT_REFERENCE }] }, auth);
    expect(fx.payments[0]).toMatchObject({ paymentMethod: 'UPI', reference: RESERVATION_DEPOSIT_REFERENCE });
  });

  it('a cash deposit never opens the drawer, alone or beside a card payment', async () => {
    const alone = build(3000, null, hooks());
    await alone.svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 1500, reference: RESERVATION_DEPOSIT_REFERENCE }] }, auth);
    expect(alone.print.openDrawer).not.toHaveBeenCalled();
    const mixed = build(3000, null, hooks());
    await mixed.svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 1500, reference: RESERVATION_DEPOSIT_REFERENCE }, { method: 'CARD' as any, amount: 1500 }] }, auth);
    expect(mixed.print.openDrawer).not.toHaveBeenCalled();
    const real = build(3000, null, hooks());
    await real.svc.pay('ord1', { payments: [{ method: 'CASH' as any, amount: 1500, reference: RESERVATION_DEPOSIT_REFERENCE }, { method: 'CASH' as any, amount: 1500 }] }, auth);
    expect(real.print.openDrawer).toHaveBeenCalledTimes(1);
  });

  it('a refused deposit (amount too high, not available) fails the whole payment and writes nothing', async () => {
    const h = hooks();
    h.applyDeposit.mockRejectedValue(new HttpException({ code: 'DEPOSIT_EXCEEDS' }, 400));
    const { svc, fx } = build(3000, null, h);
    const err = await svc.pay('ord1', { payments: [{ method: 'UPI' as any, amount: 2000, reference: RESERVATION_DEPOSIT_REFERENCE }] }, auth).catch((e) => e);
    expect(codeOf(err).code).toBe('DEPOSIT_EXCEEDS');
    expect(fx.payments).toHaveLength(0);
  });

  it('without ReservationHooks a deposit line is refused (RESERVATION_DEPOSIT_UNAVAILABLE)', async () => {
    const { svc, fx } = build(3000);
    const err = await svc.pay('ord1', { payments: [{ method: 'UPI' as any, amount: 1500, reference: RESERVATION_DEPOSIT_REFERENCE }] }, auth).catch((e) => e);
    expect(codeOf(err).code).toBe('RESERVATION_DEPOSIT_UNAVAILABLE');
    expect(fx.payments).toHaveLength(0);
  });

  it('ordinary lines do not call the deposit hook', async () => {
    const h = hooks();
    const { svc } = build(300, null, h);
    await svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 300, reference: 'UTR9' }] }, auth);
    expect(h.applyDeposit).not.toHaveBeenCalled();
  });

  it('calls onOrderPaid (auto-complete) only on the paid transition', async () => {
    const h = hooks();
    const part = build(300, null, h);
    await part.svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 100 }] }, auth);
    expect(h.onOrderPaid).not.toHaveBeenCalled();
    const h2 = hooks();
    const done = build(300, null, h2);
    await done.svc.pay('ord1', { payments: [{ method: 'CARD' as any, amount: 300 }] }, auth);
    expect(h2.onOrderPaid).toHaveBeenCalledWith(expect.anything(), 'ord1');
  });
});
