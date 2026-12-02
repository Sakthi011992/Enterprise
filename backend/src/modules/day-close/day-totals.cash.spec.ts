import { Prisma } from '@prisma/client';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { RESERVATION_DEPOSIT_REFERENCE } from '../payments/payment-references';
import { DayCloseRepository } from './day-close.repository';
import { computeDayTotals, DayFacts } from './day-totals';

/** Phase 7 A-C: expected cash = cash sales + paid-ins - paid-outs - cash-drawer expenses. */

const D = (v: number | string) => new Prisma.Decimal(v);

const order = (id: string, grand: number) => ({
  id, status: 'CLOSED', type: 'DINE_IN', subtotal: D(grand), discountTotal: D(0), serviceCharge: D(0), roundOff: D(0), grandTotal: D(grand), taxBreakdown: [],
});
const pay = (orderId: string, paymentMethod: string, amount: number, extra: Record<string, unknown> = {}) => ({
  orderId, paymentMethod, amount: D(amount), tipAmount: D(0), status: 'PAID', ...extra,
});
const facts = (over: Partial<DayFacts> = {}): DayFacts => ({
  businessDate: '2026-11-20',
  orders: [order('o1', 38950)],
  payments: [pay('o1', 'CASH', 38950)],
  items: [], discounts: [], categoryOfProduct: new Map(), categoryNames: new Map(), userNames: new Map(),
  ...over,
});

describe('computeDayTotals: expected cash with drawer movements', () => {
  it('is unchanged without drawer facts', () => {
    const t = computeDayTotals(facts());
    expect(t.cashExpected).toBe('38950.00');
    expect([t.paidIns, t.paidOuts, t.drawerExpenses]).toEqual(['0.00', '0.00', '0.00']);
  });

  it('exit test step 5: +1,500 deposit paid-in, -200 courier paid-out, -1,800 drawer expense', () => {
    const t = computeDayTotals(facts({ paidIns: D(1500), paidOuts: D(200), drawerExpenses: D(1800) }));
    expect(t.cashExpected).toBe('38450.00');
    expect(t.paidIns).toBe('1500.00');
    expect(t.paidOuts).toBe('200.00');
    expect(t.drawerExpenses).toBe('1800.00');
  });

  it('a CASH line applying a reservation deposit is not drawer cash (the paid-in already counted it)', () => {
    const t = computeDayTotals(
      facts({
        orders: [order('o1', 38950), order('o2', 1500)],
        payments: [pay('o1', 'CASH', 38950), pay('o2', 'CASH', 1500, { reference: RESERVATION_DEPOSIT_REFERENCE })],
        paidIns: D(1500),
      }),
    );
    expect(t.cashExpected).toBe('40450.00'); // 38,950 sales + 1,500 paid-in once, not twice
    // the line still shows under its method in the payment breakdown
    expect(t.byPayment.find((p) => p.method === 'CASH')).toMatchObject({ count: 2, amount: '40450.00' });
  });

  it('booking paid-in 1,500 then applying the deposit on the bill adds 1,500 to expected cash once', () => {
    const base = computeDayTotals(facts({ orders: [], payments: [] })).cashExpected;
    const t = computeDayTotals(
      facts({
        orders: [order('o2', 1500)],
        payments: [pay('o2', 'CASH', 1500, { reference: RESERVATION_DEPOSIT_REFERENCE })],
        paidIns: D(1500),
      }),
    );
    expect(base).toBe('0.00');
    expect(t.cashExpected).toBe('1500.00');
  });

  it('ordinary cash with another reference, and house account payments, behave as before', () => {
    const t = computeDayTotals(
      facts({
        orders: [order('o1', 1000), order('o2', 500)],
        payments: [pay('o1', 'CASH', 1000, { reference: 'TAB_DEPOSIT' }), pay('o2', 'HOUSE_ACCOUNT', 500)],
      }),
    );
    expect(t.cashExpected).toBe('1000.00');
    expect(t.byPayment.map((p) => p.method).sort()).toEqual(['CASH', 'HOUSE_ACCOUNT']);
  });

  it('can go below zero when payouts exceed cash (the report shows the number as is)', () => {
    const t = computeDayTotals(facts({ orders: [], payments: [], paidOuts: D(300) }));
    expect(t.cashExpected).toBe('-300.00');
  });
});

describe('DayCloseRepository.factsFor: drawer facts', () => {
  function fakeTx(log: any[]) {
    return {
      payment: { findMany: jest.fn(async () => []) },
      orderItem: { findMany: jest.fn(async () => []) },
      orderDiscount: { findMany: jest.fn(async () => []) },
      cashMovement: {
        groupBy: jest.fn(async (args: any) => {
          log.push(['groupBy', args.where]);
          return [{ type: 'PAID_IN', _sum: { amount: D(1500) } }, { type: 'PAID_OUT', _sum: { amount: D(200) } }];
        }),
      },
      expense: {
        aggregate: jest.fn(async (args: any) => {
          log.push(['aggregate', args.where]);
          return { _sum: { amount: D(1800) } };
        }),
      },
    } as any;
  }
  const repo = new DayCloseRepository({} as any);
  const day = new Date('2026-11-20T00:00:00.000Z');

  it('sums the business date\'s movements and cash-drawer expenses for the outlet', async () => {
    const log: any[] = [];
    const f = await repo.factsFor(fakeTx(log), [], '2026-11-20', 'o1');
    expect(f.paidIns?.toFixed(2)).toBe('1500.00');
    expect(f.paidOuts?.toFixed(2)).toBe('200.00');
    expect(f.drawerExpenses?.toFixed(2)).toBe('1800.00');
    expect(log[0][1]).toEqual({ outletId: 'o1', businessDate: day });
    expect(log[1][1]).toEqual({ outletId: 'o1', date: day, paidFrom: 'CASH_DRAWER', deletedAt: null });
    expect(computeDayTotals(f).cashExpected).toBe('-500.00');
  });

  it('takes the outlet from the orders when no argument is given (existing call sites)', async () => {
    const log: any[] = [];
    await repo.factsFor(fakeTx(log), [{ ...order('o1', 10), outletId: 'oX' } as any], '2026-11-20');
    expect(log[0][1].outletId).toBe('oX');
  });

  it('then from the request context, and skips the drawer facts when no outlet is known', async () => {
    const log: any[] = [];
    await TenantContext.run({ tenantId: 't1', outletId: 'o9' }, () => repo.factsFor(fakeTx(log), [], '2026-11-20'));
    expect(log[0][1].outletId).toBe('o9');
    const none = await repo.factsFor(fakeTx([]), [], '2026-11-20');
    expect(none.paidIns).toBeUndefined();
    expect(computeDayTotals(none).cashExpected).toBe('0.00');
  });
});
