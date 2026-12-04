import { CashService } from '../accounting/cash/cash.service';
import { FakeCashRepo, FakeLedger, lockHooks } from '../accounting/payables/accounting-test-kit';
import { ReservationCashHooks } from '../accounting/cash/reservation-cash-hooks';
import { ReservationHooks } from './reservation-hooks';
import { ReservationsService } from './reservations.service';
import { at, auth, cfg, fakeOrdersRepo, FakeReservationsRepo, NOW, reservation } from './reservations-test-kit';

/** Phase 7 A-C: cash deposit paid-in, forfeit and refund accounting through ReservationCashHooks. */

beforeAll(() => {
  jest.useFakeTimers({
    now: NOW,
    doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
  });
});
afterAll(() => jest.useRealTimers());

/** ReservationsService wired to the real CashService (fake repo + fake ledger) as its ReservationCashHooks. */
function setup(withCash = true) {
  const repo = new FakeReservationsRepo();
  const ledger = new FakeLedger();
  const cashRepo = new FakeCashRepo();
  const cash = new CashService(cashRepo as any, ledger as any, { ensureChart: async () => undefined } as any, { check: () => true } as any, lockHooks(ledger));
  const configSvc: any = { get: jest.fn(async () => cfg()) };
  const svc = new ReservationsService(
    repo as any, configSvc, { enqueueReservation: jest.fn(async () => undefined) } as any, fakeOrdersRepo(repo) as any, { publish: jest.fn() } as any,
    new ReservationHooks(), undefined, { tableFreed: jest.fn() } as any, withCash ? (cash as ReservationCashHooks) : undefined,
  );
  return { svc, repo, cashRepo, ledger };
}

const shape = (e: any) => e.lines.map((l: any) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2)]);
const body = (over: any = {}) => ({ guestName: 'Arjun N', phone: '98000 00030', partySize: 6, startAt: at('21:30').toISOString(), areaId: 'a-roof', whatsappConsent: true, ...over });

describe('reservation cash deposits', () => {
  it('POST /deposit with CASH is a PAID_IN against CUSTOMER_DEPOSITS (refType RESERVATION) with its journal (exit test step 5)', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', depositStatus: 'REQUIRED', depositAmount: 1500 as any })];
    await s.svc.recordDeposit('a', { amount: 1500, method: 'CASH' } as any, auth);
    expect(s.cashRepo.movements).toHaveLength(1);
    expect(s.cashRepo.movements[0]).toMatchObject({
      type: 'PAID_IN', counterKey: 'CUSTOMER_DEPOSITS', refType: 'RESERVATION', refId: 'a', reason: 'Reservation deposit · Arjun N', outletId: 'o1', createdById: 'u1',
    });
    expect(s.cashRepo.movements[0].amount.toFixed(2)).toBe('1500.00');
    expect(s.ledger.entries).toHaveLength(1);
    expect(shape(s.ledger.entries[0])).toEqual([['acc:CASH', '1500.00', '0.00'], ['acc:CUSTOMER_DEPOSITS', '0.00', '1500.00']]);
  });

  it('a deposit taken with the booking (create) and one added by PATCH are paid-ins too', async () => {
    const s = setup();
    await s.svc.create(body({ deposit: { amount: 1500, method: 'CASH', reference: undefined } }), auth);
    expect(s.cashRepo.movements).toHaveLength(1);
    expect(s.cashRepo.movements[0]).toMatchObject({ type: 'PAID_IN', refType: 'RESERVATION' });
    expect(s.cashRepo.movements[0].refId).toMatch(/^new/);

    const p = setup();
    p.repo.reservations = [reservation({ id: 'a', depositStatus: 'REQUIRED', depositAmount: 1500 as any })];
    await p.svc.update('a', { deposit: { amount: 1500, method: 'CASH' } } as any, auth);
    expect(p.cashRepo.movements).toHaveLength(1);
  });

  it('a second deposit attempt is refused and does not post a second paid-in', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', depositStatus: 'REQUIRED', depositAmount: 1500 as any })];
    await s.svc.recordDeposit('a', { amount: 1500, method: 'CASH' } as any, auth);
    await expect(s.svc.recordDeposit('a', { amount: 1500, method: 'CASH' } as any, auth)).rejects.toBeDefined();
    expect(s.cashRepo.movements).toHaveLength(1);
  });

  it('a UPI deposit posts to UPI clearing and creates no drawer movement', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', depositStatus: 'REQUIRED', depositAmount: 1500 as any })];
    await s.svc.recordDeposit('a', { amount: 1500, method: 'UPI' } as any, auth);
    expect(s.cashRepo.movements).toHaveLength(0);
    expect(shape(s.ledger.entries[0])).toEqual([['acc:UPI_CLEARING', '1500.00', '0.00'], ['acc:CUSTOMER_DEPOSITS', '0.00', '1500.00']]);
  });

  it('no-show with a PAID deposit forfeits it: Dr CUSTOMER_DEPOSITS / Cr SALES_OTHER', async () => {
    const s = setup();
    s.repo.reservations = [reservation({ id: 'a', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'CASH' })];
    const v = await s.svc.noShow('a', {}, auth);
    expect(v.deposit.status).toBe('FORFEITED');
    expect(s.ledger.entries).toHaveLength(1);
    expect(s.ledger.entries[0].sourceId).toBe('RESDEP:a:FORFEIT');
    expect(shape(s.ledger.entries[0])).toEqual([['acc:CUSTOMER_DEPOSITS', '1500.00', '0.00'], ['acc:SALES_OTHER', '0.00', '1500.00']]);
    expect(s.cashRepo.movements).toHaveLength(0); // the cash stays in the drawer
  });

  it('the automatic no-show (system) forfeits too, and so does a host cancel that says FORFEITED', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'a', depositStatus: 'PAID', depositAmount: 1000 as any, depositMethod: 'UPI' }),
      reservation({ id: 'b', depositStatus: 'PAID', depositAmount: 500 as any, depositMethod: 'CARD' }),
    ];
    await s.svc.markNoShowBySystem('a');
    await s.svc.cancel('b', { deposit: 'FORFEITED' } as any, auth);
    expect(s.ledger.entries.map((e) => e.sourceId)).toEqual(['RESDEP:a:FORFEIT', 'RESDEP:b:FORFEIT']);
  });

  it('a refunded CASH deposit is a PAID_OUT; no deposit, an unpaid deposit and a plain cancel post nothing', async () => {
    const s = setup();
    s.repo.reservations = [
      reservation({ id: 'a', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'CASH' }),
      reservation({ id: 'b' }),
      reservation({ id: 'c', depositStatus: 'REQUIRED', depositAmount: 1500 as any }),
      reservation({ id: 'd', depositStatus: 'PAID', depositAmount: 1500 as any, depositMethod: 'CASH' }),
    ];
    await s.svc.noShow('a', { deposit: 'REFUNDED' }, auth);
    expect(s.cashRepo.movements).toHaveLength(1);
    expect(s.cashRepo.movements[0]).toMatchObject({ type: 'PAID_OUT', counterKey: 'CUSTOMER_DEPOSITS', refId: 'a' });
    const before = s.ledger.entries.length;
    await s.svc.noShow('b', {}, auth);
    await s.svc.noShow('c', {}, auth);
    await s.svc.cancel('d', {}, auth); // a PAID deposit stays PAID on a plain cancel
    expect(s.ledger.entries).toHaveLength(before);
    expect(s.repo.reservations[3].depositStatus).toBe('PAID');
  });

  it('works unchanged when accounting is not loaded', async () => {
    const s = setup(false);
    s.repo.reservations = [reservation({ id: 'a', depositStatus: 'REQUIRED', depositAmount: 1500 as any })];
    const v = await s.svc.recordDeposit('a', { amount: 1500, method: 'CASH' } as any, auth);
    expect(v.deposit.status).toBe('PAID');
    expect(s.cashRepo.movements).toHaveLength(0);
  });
});
