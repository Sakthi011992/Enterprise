import { auth, cashierAuth, codeOf, D, FAKE_TIMER_OPTIONS, FakeLedger, fakePermissions, lockHooks } from '../payables/accounting-test-kit';
import { CashService } from './cash.service';

class FakeRepo {
  movements: any[] = [];
  accounts = ['CASH', 'SUSPENSE', 'CUSTOMER_DEPOSITS', 'PETTY_CASH', 'SALES_OTHER'].map((k) => ({ id: `acc:${k}`, systemKey: k, isGroup: false, active: true }));
  transaction = async <T>(fn: (tx: any) => Promise<T>) => fn({});
  outletTimezone = async () => 'Asia/Kolkata';
  findAccountByKey = async (k: string) => this.accounts.find((a) => a.systemKey === k) ?? null;
  createMovement = async (_tx: unknown, data: any) => {
    const row = { id: `m${this.movements.length + 1}`, createdAt: new Date(), ...data };
    this.movements.push(row);
    return row;
  };
  listForDate = async (outletId: string, d: Date) =>
    this.movements.filter((m) => m.outletId === outletId && m.businessDate.getTime() === d.getTime());
}

const setup: any = { ensureChart: async () => undefined };

function build() {
  const ledger = new FakeLedger();
  const repo = new FakeRepo();
  const svc = new CashService(repo as any, ledger as any, setup, fakePermissions, lockHooks(ledger));
  return { svc, repo, ledger };
}

const ev = (over: Record<string, any> = {}) => ({
  tenantId: 't1', outletId: 'o1', reservationId: 'res1', guestName: 'Arjun N', amount: D(1500), method: 'CASH', userId: 'u1', ...over,
});
const shape = (e: any) => e.lines.map((l: any) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2)]);

describe('CashService', () => {
  beforeAll(() => jest.useFakeTimers(FAKE_TIMER_OPTIONS as any));
  afterAll(() => jest.useRealTimers());

  describe('create', () => {
    it('paid-in: Dr CASH / Cr the counter account, on today\'s business date and the caller\'s outlet', async () => {
      const { svc, ledger, repo } = build();
      const v = await svc.create({ type: 'PAID_IN', amount: 1500, reason: 'Reservation deposit · Arjun N', counterKey: 'CUSTOMER_DEPOSITS', refType: 'RESERVATION', refId: 'res1' }, auth);
      expect(v).toMatchObject({ type: 'PAID_IN', amount: '1500.00', businessDate: '2026-12-01', counterKey: 'CUSTOMER_DEPOSITS', refType: 'RESERVATION', refId: 'res1' });
      expect(repo.movements[0].outletId).toBe('o1');
      expect(ledger.entries[0]).toMatchObject({ source: 'CASH_MOVEMENT', sourceId: 'm1' });
      expect(shape(ledger.entries[0])).toEqual([['acc:CASH', '1500.00', '0.00'], ['acc:CUSTOMER_DEPOSITS', '0.00', '1500.00']]);
    });

    it('paid-out defaults to SUSPENSE: Dr counter / Cr CASH', async () => {
      const { svc, ledger } = build();
      await svc.create({ type: 'PAID_OUT', amount: 200, reason: 'Courier' }, auth);
      expect(shape(ledger.entries[0])).toEqual([['acc:SUSPENSE', '200.00', '0.00'], ['acc:CASH', '0.00', '200.00']]);
    });

    it('an accountant may pick any account; a cashier only suspense or customer deposits', async () => {
      const { svc } = build();
      await svc.create({ type: 'PAID_OUT', amount: 50, reason: 'Petty', counterKey: 'PETTY_CASH' }, auth);
      const denied = await codeOf(svc.create({ type: 'PAID_OUT', amount: 50, reason: 'Petty', counterKey: 'PETTY_CASH' }, cashierAuth));
      expect(denied).toMatchObject({ status: 403, code: 'PERMISSION_DENIED' });
      await svc.create({ type: 'PAID_OUT', amount: 200, reason: 'Courier' }, cashierAuth); // suspense
      await svc.create({ type: 'PAID_IN', amount: 500, reason: 'Deposit', counterKey: 'CUSTOMER_DEPOSITS', refType: 'RESERVATION', refId: 'r' }, cashierAuth);
    });

    it('validates the counter account, the reason and the reference', async () => {
      const { svc, repo, ledger } = build();
      expect((await codeOf(svc.create({ type: 'PAID_IN', amount: 5, reason: 'x', counterKey: 'NOPE' }, auth))).code).toBe('COUNTER_ACCOUNT_INVALID');
      expect((await codeOf(svc.create({ type: 'PAID_IN', amount: 5, reason: 'x', counterKey: 'CASH' }, auth))).code).toBe('COUNTER_ACCOUNT_INVALID');
      expect((await codeOf(svc.create({ type: 'PAID_IN', amount: 5, reason: '   ' }, auth))).code).toBe('VALIDATION_FAILED');
      expect((await codeOf(svc.create({ type: 'PAID_IN', amount: 5, reason: 'x', refType: 'RESERVATION' }, auth))).code).toBe('VALIDATION_FAILED');
      expect(repo.movements).toHaveLength(0);
      expect(ledger.entries).toHaveLength(0);
    });

    it('refuses a locked business day with DAY_LOCKED and writes nothing', async () => {
      const { svc, repo, ledger } = build();
      ledger.lockedDates.add('2026-12-01');
      const r = await codeOf(svc.create({ type: 'PAID_OUT', amount: 200, reason: 'Courier' }, auth));
      expect(r).toMatchObject({ status: 409, code: 'DAY_LOCKED' });
      expect(repo.movements).toHaveLength(0);
    });
  });

  describe('list', () => {
    it('lists the day with paid-in and paid-out totals; a cashier always gets today', async () => {
      const { svc, repo } = build();
      await svc.create({ type: 'PAID_IN', amount: 1500, reason: 'Deposit', counterKey: 'CUSTOMER_DEPOSITS' }, auth);
      await svc.create({ type: 'PAID_OUT', amount: 200, reason: 'Courier' }, auth);
      repo.movements.push({ id: 'old', outletId: 'o1', businessDate: new Date('2026-11-30T00:00:00Z'), type: 'PAID_OUT', amount: D(99), reason: 'old', createdAt: new Date() });
      const today: any = await svc.list({}, auth);
      expect(today.date).toBe('2026-12-01');
      expect(today.totals).toEqual({ paidIn: '1500.00', paidOut: '200.00' });
      const yday: any = await svc.list({ date: '2026-11-30' }, auth);
      expect(yday.data.map((m: any) => m.id)).toEqual(['old']);
      const cashierView: any = await svc.list({ date: '2026-11-30' }, cashierAuth);
      expect(cashierView.date).toBe('2026-12-01');
      expect(cashierView.data).toHaveLength(2);
    });
  });

  describe('reservation deposits (ReservationCashHooks)', () => {
    it('a CASH deposit is a PAID_IN movement against CUSTOMER_DEPOSITS (refType RESERVATION) with its journal', async () => {
      const { svc, repo, ledger } = build();
      await svc.depositReceived({} as any, ev());
      expect(repo.movements).toHaveLength(1);
      expect(repo.movements[0]).toMatchObject({
        type: 'PAID_IN', counterKey: 'CUSTOMER_DEPOSITS', refType: 'RESERVATION', refId: 'res1', reason: 'Reservation deposit · Arjun N', outletId: 'o1', tenantId: 't1',
      });
      expect(repo.movements[0].amount.toFixed(2)).toBe('1500.00');
      expect(shape(ledger.entries[0])).toEqual([['acc:CASH', '1500.00', '0.00'], ['acc:CUSTOMER_DEPOSITS', '0.00', '1500.00']]);
    });

    it('a cash deposit on a locked day is refused (the cash is physically in the drawer today)', async () => {
      const { svc, repo, ledger } = build();
      ledger.lockedDates.add('2026-12-01');
      expect((await codeOf(svc.depositReceived({} as any, ev()))).code).toBe('DAY_LOCKED');
      expect(repo.movements).toHaveLength(0);
    });

    it('a UPI or CARD deposit posts to the clearing account with no drawer movement; unknown methods are ignored', async () => {
      const { svc, repo, ledger } = build();
      await svc.depositReceived({} as any, ev({ method: 'UPI', reservationId: 'r2' }));
      await svc.depositReceived({} as any, ev({ method: 'CARD', reservationId: 'r3' }));
      await svc.depositReceived({} as any, ev({ method: 'CHEQUE', reservationId: 'r4' }));
      expect(repo.movements).toHaveLength(0);
      expect(ledger.entries.map(shape)).toEqual([
        [['acc:UPI_CLEARING', '1500.00', '0.00'], ['acc:CUSTOMER_DEPOSITS', '0.00', '1500.00']],
        [['acc:CARD_CLEARING', '1500.00', '0.00'], ['acc:CUSTOMER_DEPOSITS', '0.00', '1500.00']],
      ]);
    });

    it('a forfeited deposit posts Dr CUSTOMER_DEPOSITS / Cr SALES_OTHER once, whatever the method', async () => {
      const { svc, repo, ledger } = build();
      await svc.depositReleased({} as any, { ...ev(), outcome: 'FORFEITED' });
      await svc.depositReleased({} as any, { ...ev(), outcome: 'FORFEITED' }); // idempotent on the reservation
      expect(repo.movements).toHaveLength(0);
      expect(ledger.entries).toHaveLength(1);
      expect(ledger.entries[0].sourceId).toBe('RESDEP:res1:FORFEIT');
      expect(shape(ledger.entries[0])).toEqual([['acc:CUSTOMER_DEPOSITS', '1500.00', '0.00'], ['acc:SALES_OTHER', '0.00', '1500.00']]);
    });

    it('a forfeit on a locked day moves to the next open day instead of blocking the no-show', async () => {
      const { svc, ledger } = build();
      ledger.lockedDates.add('2026-12-01');
      ledger.lockedDates.add('2026-12-02');
      await svc.depositReleased({} as any, { ...ev(), outcome: 'FORFEITED' });
      expect(ledger.entries[0].date.toISOString().slice(0, 10)).toBe('2026-12-03');
    });

    it('a refunded CASH deposit is a PAID_OUT movement; a refunded CARD deposit credits the clearing account', async () => {
      const { svc, repo, ledger } = build();
      await svc.depositReleased({} as any, { ...ev(), outcome: 'REFUNDED' });
      await svc.depositReleased({} as any, { ...ev({ method: 'CARD', reservationId: 'r2' }), outcome: 'REFUNDED' });
      expect(repo.movements).toHaveLength(1);
      expect(repo.movements[0]).toMatchObject({ type: 'PAID_OUT', counterKey: 'CUSTOMER_DEPOSITS', refType: 'RESERVATION', refId: 'res1' });
      expect(ledger.entries.map(shape)).toEqual([
        [['acc:CUSTOMER_DEPOSITS', '1500.00', '0.00'], ['acc:CASH', '0.00', '1500.00']],
        [['acc:CUSTOMER_DEPOSITS', '1500.00', '0.00'], ['acc:CARD_CLEARING', '0.00', '1500.00']],
      ]);
    });
  });
});
