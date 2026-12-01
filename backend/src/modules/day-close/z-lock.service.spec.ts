import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { ZLockService } from './z-lock.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string; details?: Record<string, unknown> };
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

// The business date is computed from the clock; pin it to Sat 21 Nov 2026 10:00 IST so "20 Nov" is yesterday.
const NOW = new Date('2026-11-21T04:30:00.000Z');
const DAY = '2026-11-20';

function payment(method: string, amount: number, orderId = 'o1') {
  return { orderId, paymentMethod: method, amount: D(amount), tipAmount: D(0), status: 'COMPLETED' };
}

function facts(over: { payments?: ReturnType<typeof payment>[]; discounts?: unknown[]; orders?: unknown[] } = {}) {
  return {
    businessDate: DAY,
    orders: over.orders ?? [
      { id: 'o1', status: 'PAID', type: 'DINE_IN', subtotal: D(1000), discountTotal: D(0), serviceCharge: D(0), roundOff: D(0), grandTotal: D(1000), taxBreakdown: [] },
    ],
    payments: over.payments ?? [payment('CASH', 400), payment('CARD', 600)],
    items: [],
    discounts: over.discounts ?? [],
    categoryOfProduct: new Map(),
    categoryNames: new Map(),
    userNames: new Map(),
  };
}

interface Opts {
  existing?: any;
  config?: Partial<{ lockRequiresPin: boolean; cashDifferenceTolerance: number }>;
  facts?: ReturnType<typeof facts>;
  openOrders?: { id: string; status: string }[];
  pinOk?: boolean;
  noHooks?: boolean;
  entries?: { id: string; source: string; sourceId: string; reversalOfId: null }[];
}

function build(o: Opts = {}) {
  const store: { close: any } = { close: o.existing ?? null };
  const repo: any = {
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    outletTimezone: jest.fn(async () => 'Asia/Kolkata'),
    findZClose: jest.fn(async () => store.close),
    ordersInWindow: jest.fn(async () => o.openOrders ?? [{ id: 'o1', status: 'PAID' }]),
    factsFor: jest.fn(async () => o.facts ?? facts()),
    createDayClose: jest.fn(async (_tx: unknown, data: any) => (store.close = { id: 'dc1', lockedAt: null, ...data })),
    updateDayClose: jest.fn(async (_tx: unknown, id: string, data: any) => (store.close = { ...(store.close ?? { id }), ...data, id })),
    findDayCloseById: jest.fn(async () => store.close),
    linkOrders: jest.fn(),
    previousLockedClose: jest.fn(async () => ({ openingFloat: D(5000) })),
    cashMovementSums: jest.fn(async () => ({ paidIns: { amount: D(1500), count: 1 }, paidOuts: { amount: D(200), count: 1 } })),
    drawerExpenseSum: jest.fn(async () => ({ amount: D(1800), count: 1 })),
    dayCloseJournalId: jest.fn(async () => 'j1'),
    journalEntriesFor: jest.fn(async () => o.entries ?? []),
    retagJournalSourceId: jest.fn(),
  };
  const audit: any = { record: jest.fn() };
  const print: any = { queueReport: jest.fn(async () => ({ id: 'pj1' })) };
  const pins: any = {
    verifyManager: jest.fn(async () => {
      if (o.pinOk === false) throw Object.assign(new HttpException({ code: 'PIN_INVALID' }, 401));
      return 'mgr1';
    }),
    verifySelf: jest.fn(async () => {
      if (o.pinOk === false) throw new HttpException({ code: 'PIN_INVALID' }, 401);
      return 'u1';
    }),
  };
  const config: any = {
    get: jest.fn(async () => ({ lockRequiresPin: true, cashDifferenceTolerance: 0, ...(o.config ?? {}) })),
  };
  const hooks: any = { onDayLocked: jest.fn() };
  const ledger: any = { reverse: jest.fn(async () => ({ id: 'rev' })) };
  const svc = new ZLockService(repo, audit, print, pins, config, o.noHooks ? undefined : hooks, ledger);
  return { svc, repo, audit, print, pins, hooks, ledger, store };
}

const lockDto = (over: Record<string, unknown> = {}) => ({
  date: DAY,
  denominations: { '500': 0, '200': 0, '100': 4, coins: '0.00' }, // 400
  managerPin: '1234',
  nextOpeningFloat: 5000,
  ...over,
});

beforeEach(() => {
  jest.useFakeTimers();
  jest.setSystemTime(NOW);
});
afterEach(() => jest.useRealTimers());

describe('ZLockService.preview', () => {
  it('builds the Z table with cash expected, card counted = expected, and the extras', async () => {
    const { svc } = build();

    const res = await svc.preview(auth, DAY);

    expect(res.status).toBe('OPEN');
    expect(res.rows[0]).toEqual({ method: 'CASH', expected: '400.00', counted: null, difference: null });
    expect(res.rows[1]).toEqual({ method: 'CARD', expected: '600.00', counted: '600.00', difference: '0.00' });
    expect(res.paidIns).toEqual({ amount: '1500.00', count: 1 });
    expect(res.paidOuts).toEqual({ amount: '200.00', count: 1 });
    expect(res.drawerExpenses).toEqual({ amount: '1800.00', count: 1 });
    expect(res.openingFloat).toBe('5000.00');
    expect(res.voids).toEqual({ amount: '0.00', count: 0 });
    expect(res.comps).toEqual({ amount: '0.00', count: 0 });
  });

  it('always lists CASH first, even with no cash payments', async () => {
    const { svc } = build({ facts: facts({ payments: [payment('UPI', 1000)] }) });

    const res = await svc.preview(auth, DAY);

    expect(res.rows.map((r) => r.method)).toEqual(['CASH', 'UPI']);
    expect(res.rows[0].expected).toBe('0.00');
  });

  it('shows the saved figures and the counted cash once locked', async () => {
    const saved = {
      id: 'dc9',
      lockedAt: new Date('2026-11-20T18:00:00Z'),
      cashCounted: D(380),
      openingFloat: D(4000),
      denominations: { '100': 3 },
      differenceReason: 'Change given wrongly',
      totals: { cashExpected: '400.00', byPayment: [{ method: 'CASH', count: 1, amount: '400.00' }], voids: { amount: '10.00', count: 1 }, discounts: '0.00', refunds: { amount: '0.00', count: 0 }, orders: { open: 0 } },
    };
    const { svc } = build({ existing: saved });

    const res = await svc.preview(auth, DAY);

    expect(res.status).toBe('LOCKED');
    expect(res.rows[0]).toEqual({ method: 'CASH', expected: '400.00', counted: '380.00', difference: '-20.00' });
    expect(res.nextOpeningFloat).toBe('4000.00');
    expect(res.voids.amount).toBe('10.00');
    expect(res.differenceReason).toBe('Change given wrongly');
  });
});

describe('ZLockService.lock', () => {
  it('counts the cash from the denominations, posts, then locks and prints', async () => {
    const { svc, repo, hooks, print, audit } = build();

    const res = await svc.lock(auth, lockDto() as any);

    expect(res).toMatchObject({ status: 'LOCKED', cashCounted: '400.00', cashExpected: '400.00', variance: '0.00', nextOpeningFloat: '5000.00', journalId: 'j1', warnings: [] });
    expect(repo.createDayClose).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({ kind: 'Z', cashCounted: D(400), openingFloat: D(5000), denominations: expect.any(Object) }),
    );
    expect(repo.linkOrders).toHaveBeenCalledWith(expect.anything(), ['o1'], 'dc1');
    expect(hooks.onDayLocked).toHaveBeenCalledWith(expect.anything(), 'dc1');
    // The row is locked only after the ledger has posted.
    const calls = repo.updateDayClose.mock.calls;
    const lockCall = calls[calls.length - 1];
    expect(lockCall[2]).toMatchObject({ lockedById: 'mgr1', journalId: 'j1' });
    expect(lockCall[2].lockedAt).toBeInstanceOf(Date);
    const orders = repo.updateDayClose.mock.invocationCallOrder;
    expect(hooks.onDayLocked.mock.invocationCallOrder[0]).toBeLessThan(orders[orders.length - 1]);
    expect(print.queueReport).toHaveBeenCalledWith('dc1');
    expect(audit.record).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ action: 'day_close.lock' }));
  });

  it('needs a reason when the difference is above the tolerance', async () => {
    const { svc, repo, hooks } = build();

    const err = await svc.lock(auth, lockDto({ denominations: { '100': 3 } }) as any).catch((e) => e); // 300 vs 400

    expect(codeOf(err)).toMatchObject({ code: 'REASON_REQUIRED', details: { difference: '-100.00' } });
    expect(repo.createDayClose).not.toHaveBeenCalled();
    expect(hooks.onDayLocked).not.toHaveBeenCalled();
  });

  it('accepts a difference inside the tolerance without a reason', async () => {
    const { svc } = build({ config: { cashDifferenceTolerance: 150 } });

    const res = await svc.lock(auth, lockDto({ denominations: { '100': 3 } }) as any);

    expect(res.variance).toBe('-100.00');
  });

  it('stores the reason when one is given', async () => {
    const { svc, repo } = build();

    await svc.lock(auth, lockDto({ denominations: { '100': 3 }, differenceReason: '  Change given wrongly ' }) as any);

    expect(repo.createDayClose).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ differenceReason: 'Change given wrongly' }));
  });

  it('refuses a wrong PIN and saves nothing', async () => {
    const { svc, repo, hooks } = build({ pinOk: false });

    const err = await svc.lock(auth, lockDto() as any).catch((e) => e);

    expect(codeOf(err).code).toBe('PIN_INVALID');
    expect(repo.createDayClose).not.toHaveBeenCalled();
    expect(hooks.onDayLocked).not.toHaveBeenCalled();
  });

  it('skips the PIN when the config does not require one', async () => {
    const { svc, pins } = build({ config: { lockRequiresPin: false } });

    await svc.lock(auth, lockDto() as any);

    expect(pins.verifyManager).not.toHaveBeenCalled();
  });

  it('refuses a day that is already locked', async () => {
    const { svc, repo } = build({ existing: { id: 'dc0', lockedAt: new Date() } });

    const err = await svc.lock(auth, lockDto() as any).catch((e) => e);

    expect(codeOf(err).code).toBe('DAY_LOCKED');
    expect(repo.createDayClose).not.toHaveBeenCalled();
  });

  it('upgrades a legacy Z (saved, not locked) in place', async () => {
    const { svc, repo } = build({ existing: { id: 'dc0', lockedAt: null } });

    const res = await svc.lock(auth, lockDto() as any);

    expect(repo.createDayClose).not.toHaveBeenCalled();
    expect(repo.updateDayClose).toHaveBeenCalledWith(expect.anything(), 'dc0', expect.objectContaining({ cashCounted: D(400) }));
    expect(res.id).toBe('dc0');
  });

  it('blocks on open orders unless forced', async () => {
    const { svc, repo } = build({ openOrders: [{ id: 'o9', status: 'SENT' }] });

    const err = await svc.lock(auth, lockDto() as any).catch((e) => e);
    expect(codeOf(err)).toMatchObject({ code: 'OPEN_ORDERS_EXIST', details: { count: 1 } });
    expect(repo.createDayClose).not.toHaveBeenCalled();

    await svc.lock(auth, lockDto({ force: true }) as any);
    expect(repo.createDayClose).toHaveBeenCalled();
  });

  it('refuses a future date and bad denominations', async () => {
    const { svc } = build();

    expect(codeOf(await svc.lock(auth, lockDto({ date: '2026-11-22' }) as any).catch((e) => e)).code).toBe('DATE_IN_FUTURE');
    expect(codeOf(await svc.lock(auth, lockDto({ denominations: { '7.5': 1 } }) as any).catch((e) => e)).code).toBe('DENOMINATION_INVALID');
  });

  it('still locks when the accounting module is not installed', async () => {
    const { svc } = build({ noHooks: true });

    const res = await svc.lock(auth, lockDto() as any);

    expect(res.status).toBe('LOCKED');
    expect(res.journalId).toBeNull();
  });
});

describe('ZLockService.unlock', () => {
  const locked = { id: 'dc1', kind: 'Z', lockedAt: new Date(), businessDate: new Date('2026-11-20T00:00:00Z') };
  const entries = [
    { id: 'j1', source: 'DAY_CLOSE', sourceId: 'dc1', reversalOfId: null },
    { id: 'j2', source: 'COGS', sourceId: 'dc1', reversalOfId: null },
    { id: 'j3', source: 'WASTAGE', sourceId: 'dc1', reversalOfId: null },
  ];

  it('clears the lock, reverses the day journals, frees their keys and audits', async () => {
    const { svc, repo, ledger, audit } = build({ existing: { ...locked }, entries });

    const res = await svc.unlock(auth, 'dc1', { reason: 'Refund posted on wrong date', managerPin: '1234' });

    expect(repo.updateDayClose).toHaveBeenCalledWith(expect.anything(), 'dc1', { lockedAt: null, lockedById: null, journalId: null });
    expect(ledger.reverse).toHaveBeenCalledTimes(3);
    expect(ledger.reverse).toHaveBeenCalledWith(expect.anything(), 'j1', expect.stringContaining('Refund posted on wrong date'));
    expect(repo.retagJournalSourceId).toHaveBeenCalledTimes(3);
    expect(res).toMatchObject({ status: 'OPEN', reversedJournalIds: ['j1', 'j2', 'j3'] });
    expect(audit.record).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ action: 'day_close.unlock', metadata: expect.objectContaining({ reason: 'Refund posted on wrong date' }) }));
    // The lock is cleared before the reversals: the ledger refuses entries on a locked day.
    expect(repo.updateDayClose.mock.invocationCallOrder[0]).toBeLessThan(ledger.reverse.mock.invocationCallOrder[0]);
  });

  it('needs a reason', async () => {
    const { svc, ledger } = build({ existing: { ...locked } });

    const err = await svc.unlock(auth, 'dc1', { reason: '   ', managerPin: '1234' }).catch((e) => e);

    expect(codeOf(err).code).toBe('REASON_REQUIRED');
    expect(ledger.reverse).not.toHaveBeenCalled();
  });

  it('needs the right PIN', async () => {
    const { svc, ledger } = build({ existing: { ...locked }, pinOk: false });

    const err = await svc.unlock(auth, 'dc1', { reason: 'x', managerPin: '0000' }).catch((e) => e);

    expect(codeOf(err).code).toBe('PIN_INVALID');
    expect(ledger.reverse).not.toHaveBeenCalled();
  });

  it('refuses a day that is not locked and an unknown id', async () => {
    const open = build({ existing: { ...locked, lockedAt: null } });
    expect(codeOf(await open.svc.unlock(auth, 'dc1', { reason: 'x', managerPin: '1' }).catch((e) => e)).code).toBe('DAY_NOT_LOCKED');

    const none = build();
    expect(codeOf(await none.svc.unlock(auth, 'nope', { reason: 'x', managerPin: '1' }).catch((e) => e)).code).toBe('DAY_CLOSE_NOT_FOUND');
  });
});
