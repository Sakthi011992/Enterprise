import { Prisma } from '@prisma/client';
import { auth, codeOf, D, dateOnly, FAKE_TIMER_OPTIONS, FakeLedger, lockHooks } from '../payables/accounting-test-kit';
import { AccountingHooks } from '../accounting-hooks';
import { ReceivablesService } from './receivables.service';

class FakeRepo {
  customers: any[] = [];
  entries: any[] = [];
  movements: any[] = [];
  orders = new Map<string, { id: string; outletId: string; orderNumber: string }>([['ord1', { id: 'ord1', outletId: 'o1', orderNumber: 'A-1043' }]]);
  /** Runs once, between the read and the guarded write of the next charge (a concurrent change). */
  afterNextRead: (() => void) | null = null;
  transaction = async <T>(fn: (tx: any) => Promise<T>) => fn({});
  outletTimezone = async () => 'Asia/Kolkata';
  findCustomer = async (id: string) => {
    const c = this.customers.find((x) => x.id === id);
    const snap = c ? { ...c } : null; // a read: later writes do not change what was read
    await Promise.resolve();
    if (this.afterNextRead) {
      const f = this.afterNextRead;
      this.afterNextRead = null;
      f();
    }
    return snap;
  };
  houseCustomers = async () => this.customers.filter((c) => !c.erasedAt && (c.houseAccountEnabled || !c.houseBalance.isZero())).sort((a, b) => a.name.localeCompare(b.name));
  updateCustomer = async (_tx: unknown, id: string, data: any) => Object.assign(this.customers.find((c) => c.id === id), data);
  /** The same predicate the real updateMany evaluates in one statement. */
  chargeGuarded = async (_db: unknown, id: string, limit: Prisma.Decimal, amount: Prisma.Decimal) => {
    const c = this.customers.find((x) => x.id === id);
    if (!c || !c.houseAccountEnabled || !c.creditLimit || !c.creditLimit.eq(limit) || c.houseBalance.gt(limit.minus(amount))) return 0;
    c.houseBalance = c.houseBalance.plus(amount);
    return 1;
  };
  settleGuarded = async (_db: unknown, id: string, amount: Prisma.Decimal) => {
    const c = this.customers.find((x) => x.id === id);
    if (!c || c.houseBalance.lt(amount)) return 0;
    c.houseBalance = c.houseBalance.minus(amount);
    return 1;
  };
  createEntry = async (_db: unknown, data: any) => {
    const row = { id: `h${this.entries.length + 1}`, createdAt: new Date(2026, 0, 1, 0, 0, this.entries.length), orderId: null, paymentId: null, mode: null, reference: null, ...data };
    this.entries.push(row);
    return row;
  };
  entriesForCustomers = async (ids: string[]) => this.entries.filter((e) => ids.includes(e.customerId));
  entriesBetween = async (customerId: string, from?: Date, to?: Date) =>
    this.entries.filter((e) => e.customerId === customerId && (!from || e.date >= from) && (!to || e.date <= to));
  balanceBefore = async (customerId: string, before: Date) =>
    this.entries.filter((e) => e.customerId === customerId && e.date < before).reduce((s, e) => s.plus(e.amount), D(0));
  findOrder = async (id: string) => this.orders.get(id) ?? null;
  orderNumbers = async (ids: string[]) => new Map(ids.map((i) => [i, this.orders.get(i)?.orderNumber ?? null]));
  createDrawerMovement = async (_db: unknown, data: any) => void this.movements.push(data);
}

const customer = (over: Record<string, any> = {}) => ({
  id: 'c1', tenantId: 't1', name: 'Hotel Grand (corporate)', phoneE164: '+919876500160', erasedAt: null,
  houseAccountEnabled: true, creditLimit: D(50000), houseBalance: D(0), ...over,
});

const setup: any = { ensureChart: async () => undefined };

function build() {
  const ledger = new FakeLedger();
  const repo = new FakeRepo();
  repo.customers.push(customer(), customer({ id: 'c2', name: 'Other Co', houseBalance: D(0) }));
  const audit: any = { events: [] as any[], record: async (_tx: unknown, e: any) => void audit.events.push(e) };
  const svc = new ReceivablesService(repo as any, ledger as any, setup, audit, lockHooks(ledger));
  return { svc, repo, ledger, audit };
}

const charge = (svc: ReceivablesService, amount: number, over: Record<string, any> = {}) =>
  svc.onHouseCharge({} as any, { orderId: 'ord1', paymentId: 'pay1', customerId: 'c1', amount: D(amount), ...over });

describe('ReceivablesService', () => {
  beforeAll(() => jest.useFakeTimers(FAKE_TIMER_OPTIONS as any));
  afterAll(() => jest.useRealTimers());

  describe('hook wiring', () => {
    it('registers as the house account poster on init, so AccountingHooks.onHouseCharge reaches the charge', async () => {
      const { repo, ledger } = build();
      const hooks = new AccountingHooks();
      const svc = new ReceivablesService(repo as any, ledger as any, setup, { record: async () => undefined } as any, hooks);
      await hooks.onHouseCharge({} as any, { orderId: 'ord1', paymentId: 'p0', customerId: 'c1', amount: D(100) }); // not bound: no-op
      expect(repo.entries).toHaveLength(0);
      svc.onModuleInit();
      await hooks.onHouseCharge({} as any, { orderId: 'ord1', paymentId: 'p1', customerId: 'c1', amount: D(100) });
      expect(repo.entries).toHaveLength(1);
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('100.00');
    });
  });

  describe('charge (HouseAccountPoster)', () => {
    it('adds to the balance and writes a CHARGE entry linked to the order and payment, dated today', async () => {
      const { svc, repo } = build();
      await charge(svc, 15500);
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('15500.00');
      expect(repo.entries).toHaveLength(1);
      expect(repo.entries[0]).toMatchObject({ tenantId: 't1', customerId: 'c1', kind: 'CHARGE', orderId: 'ord1', paymentId: 'pay1' });
      expect(repo.entries[0].amount.toFixed(2)).toBe('15500.00');
      expect(repo.entries[0].date.toISOString().slice(0, 10)).toBe('2026-12-01');
    });

    it('allows a charge that lands exactly on the limit and refuses one paisa more', async () => {
      const { svc, repo } = build();
      await charge(svc, 49999.99);
      await charge(svc, 0.01);
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('50000.00');
      const r = await codeOf(charge(svc, 0.01));
      expect(r).toMatchObject({ status: 409, code: 'HOUSE_LIMIT_EXCEEDED', details: { creditLimit: '50000.00', balance: '50000.00', available: '0.00' } });
      expect(repo.entries).toHaveLength(2);
    });

    it('refuses an account that is switched off, a missing or erased customer, and a limit of zero', async () => {
      const { svc, repo } = build();
      repo.customers[1].houseAccountEnabled = false;
      expect((await codeOf(charge(svc, 10, { customerId: 'c2' }))).code).toBe('HOUSE_ACCOUNT_DISABLED');
      expect((await codeOf(charge(svc, 10, { customerId: 'nope' }))).code).toBe('HOUSE_NO_CUSTOMER');
      repo.customers[0].erasedAt = new Date();
      expect((await codeOf(charge(svc, 10))).code).toBe('HOUSE_NO_CUSTOMER');
      repo.customers[0].erasedAt = null;
      repo.customers[0].creditLimit = D(0);
      expect((await codeOf(charge(svc, 10))).code).toBe('HOUSE_LIMIT_EXCEEDED');
      expect(repo.entries).toHaveLength(0);
    });

    it('concurrent charges cannot both pass the limit (compare-and-set)', async () => {
      const { svc, repo } = build();
      repo.customers[0].houseBalance = D(40000);
      const results = await Promise.allSettled([charge(svc, 6000, { paymentId: 'pA' }), charge(svc, 6000, { paymentId: 'pB' })]);
      expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
      const failed = results.find((r) => r.status === 'rejected') as PromiseRejectedResult;
      expect((failed.reason as any).getResponse().code).toBe('HOUSE_LIMIT_EXCEEDED');
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('46000.00');
      expect(repo.entries).toHaveLength(1);
    });

    it('ten concurrent 15,500 charges against a 50,000 limit: exactly three succeed and the balance never exceeds the limit', async () => {
      const { svc, repo } = build();
      const results = await Promise.allSettled(Array.from({ length: 10 }, (_, i) => charge(svc, 15500, { paymentId: `p${i}` })));
      expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(3);
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('46500.00');
      expect(repo.entries).toHaveLength(3);
    });

    it('a limit lowered between the read and the write is honoured (the guard includes the limit that was read)', async () => {
      const { svc, repo } = build();
      repo.afterNextRead = () => (repo.customers[0].creditLimit = D(10000));
      const r = await codeOf(charge(svc, 20000));
      expect(r.code).toBe('HOUSE_LIMIT_EXCEEDED');
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('0.00');
    });
  });

  describe('exit test step 6: Hotel Grand', () => {
    it('a 15,500 charge is outstanding; a 15,500 bank settlement closes it and posts Dr BANK / Cr AR_HOUSE', async () => {
      const { svc, repo, ledger } = build();
      await charge(svc, 15500);
      const listed: any = await svc.list(auth);
      expect(listed.data[0]).toMatchObject({ name: 'Hotel Grand (corporate)', balance: '15500.00', creditLimit: '50000.00', available: '34500.00', oldestUnpaid: '2026-12-01' });
      expect(listed.data[0].ageing.current).toBe('15500.00');
      expect(listed.totals.balance).toBe('15500.00');

      const res: any = await svc.settle('c1', { date: '2026-12-01', amount: 15500, mode: 'BANK', reference: 'NEFT 991' }, auth);
      expect(res).toMatchObject({ kind: 'SETTLEMENT', amount: '-15500.00', mode: 'BANK', reference: 'NEFT 991', balance: '0.00' });
      expect(ledger.entries[0]).toMatchObject({ source: 'HOUSE_SETTLEMENT', sourceId: res.id });
      expect(ledger.entries[0].lines.map((l) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2), l.partyType, l.partyId])).toEqual([
        ['acc:BANK', '15500.00', '0.00', null, null],
        ['acc:AR_HOUSE', '0.00', '15500.00', 'CUSTOMER', 'c1'],
      ]);
      expect(repo.movements).toHaveLength(0);
      const after: any = await svc.list(auth);
      expect(after.data[0]).toMatchObject({ balance: '0.00', oldestUnpaid: null });
    });
  });

  describe('settle', () => {
    it('refuses more than the balance and writes nothing', async () => {
      const { svc, repo, ledger } = build();
      await charge(svc, 1000);
      const r = await codeOf(svc.settle('c1', { date: '2026-12-01', amount: 1000.01, mode: 'BANK' }, auth));
      expect(r).toMatchObject({ status: 400, code: 'SETTLEMENT_EXCEEDS_BALANCE', details: { balance: '1000.00' } });
      expect(repo.entries).toHaveLength(1);
      expect(ledger.entries).toHaveLength(0);
    });

    it('a CASH settlement also enters the drawer (PAID_IN, no second journal); UPI and CARD debit the clearing accounts', async () => {
      const { svc, repo, ledger } = build();
      await charge(svc, 3000);
      await svc.settle('c1', { date: '2026-12-01', amount: 1000, mode: 'CASH' }, auth);
      await svc.settle('c1', { date: '2026-12-01', amount: 500, mode: 'UPI' }, auth);
      await svc.settle('c1', { date: '2026-12-01', amount: 250, mode: 'CARD' }, auth);
      expect(repo.movements).toHaveLength(1);
      expect(repo.movements[0]).toMatchObject({ type: 'PAID_IN', counterKey: 'AR_HOUSE', refType: 'HOUSE_SETTLEMENT', outletId: 'o1' });
      expect(ledger.entries.map((e) => e.lines[0].accountId)).toEqual(['acc:CASH', 'acc:UPI_CLEARING', 'acc:CARD_CLEARING']);
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('1250.00');
    });

    it('refuses a future date, an unknown customer and a locked day', async () => {
      const { svc, repo, ledger } = build();
      await charge(svc, 1000);
      expect((await codeOf(svc.settle('c1', { date: '2026-12-02', amount: 10, mode: 'BANK' }, auth))).code).toBe('DATE_IN_FUTURE');
      expect((await codeOf(svc.settle('nope', { date: '2026-12-01', amount: 10, mode: 'BANK' }, auth))).status).toBe(404);
      ledger.lockedDates.add('2026-11-30');
      expect((await codeOf(svc.settle('c1', { date: '2026-11-30', amount: 10, mode: 'BANK' }, auth))).code).toBe('DAY_LOCKED');
      expect(repo.customers[0].houseBalance.toFixed(2)).toBe('1000.00');
    });
  });

  describe('statement', () => {
    it('lists only that customer\'s entries with a running balance, the order number, and the opening balance of the period', async () => {
      const { svc, repo } = build();
      const e = (id: string, customerId: string, date: string, kind: string, amount: number, extra: Record<string, any> = {}) =>
        repo.entries.push({ id, tenantId: 't1', customerId, date: dateOnly(date), kind, amount: D(amount), orderId: null, paymentId: null, mode: null, reference: null, createdAt: new Date(), ...extra });
      e('a', 'c1', '2026-11-05', 'CHARGE', 4000);
      e('b', 'c1', '2026-11-20', 'CHARGE', 15500, { orderId: 'ord1' });
      e('x', 'c2', '2026-11-21', 'CHARGE', 999);
      e('c', 'c1', '2026-11-28', 'SETTLEMENT', -5500, { mode: 'BANK', reference: 'NEFT 1' });
      repo.customers[0].houseBalance = D(14000);

      const all: any = await svc.statement('c1', {}, auth);
      expect(all.entries.map((r: any) => [r.id, r.amount, r.balance])).toEqual([['a', '4000.00', '4000.00'], ['b', '15500.00', '19500.00'], ['c', '-5500.00', '14000.00']]);
      expect(all.entries[1].orderNumber).toBe('A-1043');
      expect(all.totals).toEqual({ charges: '19500.00', settlements: '5500.00' });
      expect(all.closingBalance).toBe('14000.00');
      expect(all.customer).toMatchObject({ name: 'Hotel Grand (corporate)', balance: '14000.00' });

      const nov: any = await svc.statement('c1', { from: '2026-11-15', to: '2026-11-30' }, auth);
      expect(nov.openingBalance).toBe('4000.00');
      expect(nov.entries.map((r: any) => [r.id, r.balance])).toEqual([['b', '19500.00'], ['c', '14000.00']]);
      expect(nov.closingBalance).toBe('14000.00');
      expect((await codeOf(svc.statement('c1', { from: '2026-12-01', to: '2026-11-01' }, auth))).code).toBe('DATE_INVALID');
      expect((await codeOf(svc.statement('nope', {}, auth))).status).toBe(404);
    });
  });

  describe('list ageing', () => {
    it('applies settlements to the oldest charges first', async () => {
      const { svc, repo } = build();
      const e = (id: string, date: string, kind: string, amount: number) =>
        repo.entries.push({ id, tenantId: 't1', customerId: 'c1', date: dateOnly(date), kind, amount: D(amount), createdAt: new Date() });
      e('a', '2026-09-01', 'CHARGE', 1000); // 91 days: d90p, but settled below
      e('b', '2026-10-15', 'CHARGE', 2000); // 47 days
      e('c', '2026-11-25', 'CHARGE', 500); // 6 days
      e('d', '2026-11-26', 'SETTLEMENT', -1500);
      repo.customers[0].houseBalance = D(2000);
      const listed: any = await svc.list(auth);
      expect(listed.data[0].ageing).toEqual({ current: '0.00', d1_30: '500.00', d31_60: '1500.00', d61_90: '0.00', d90p: '0.00' });
      expect(listed.data[0].oldestUnpaid).toBe('2026-10-15');
    });

    it('lists a switched-off account that still owes, and hides one that is off with no balance', async () => {
      const { svc, repo } = build();
      repo.customers[0].houseAccountEnabled = false;
      repo.customers[0].houseBalance = D(300);
      repo.customers[1].houseAccountEnabled = false;
      const listed: any = await svc.list(auth);
      expect(listed.data.map((c: any) => [c.name, c.enabled])).toEqual([['Hotel Grand (corporate)', false]]);
    });
  });

  describe('setHouseAccount', () => {
    it('enabling needs a limit above zero; it audits the change and returns the new view', async () => {
      const { svc, repo, audit } = build();
      repo.customers[1].houseAccountEnabled = false;
      repo.customers[1].creditLimit = null;
      expect((await codeOf(svc.setHouseAccount('c2', { enabled: true }, auth))).code).toBe('CREDIT_LIMIT_REQUIRED');
      expect((await codeOf(svc.setHouseAccount('c2', { enabled: true, creditLimit: 0 }, auth))).code).toBe('CREDIT_LIMIT_REQUIRED');
      const v = await svc.setHouseAccount('c2', { enabled: true, creditLimit: 25000 }, auth);
      expect(v).toMatchObject({ customerId: 'c2', enabled: true, creditLimit: '25000.00', balance: '0.00', available: '25000.00' });
      expect(audit.events[0]).toMatchObject({ action: 'house_account.update', entity: 'Customer', entityId: 'c2', metadata: { enabled: true, creditLimit: '25000.00', previousEnabled: false, previousCreditLimit: null } });
    });

    it('disabling keeps the limit and the balance; an erased or unknown customer is refused', async () => {
      const { svc, repo } = build();
      repo.customers[0].houseBalance = D(700);
      const v = await svc.setHouseAccount('c1', { enabled: false }, auth);
      expect(v).toMatchObject({ enabled: false, creditLimit: '50000.00', balance: '700.00', available: '49300.00' });
      repo.customers[1].erasedAt = new Date();
      expect((await codeOf(svc.setHouseAccount('c2', { enabled: false }, auth))).code).toBe('CUSTOMER_ERASED');
      expect((await codeOf(svc.setHouseAccount('nope', { enabled: false }, auth))).status).toBe(404);
    });
  });
});
