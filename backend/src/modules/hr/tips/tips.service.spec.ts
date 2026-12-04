import { Prisma } from '@prisma/client';
import { FakeLedger } from '../../accounting/payables/accounting-test-kit';
import { AttendanceService } from '../attendance/attendance.service';
import { at, auth, cfg, codeOf, configSvc, D, ev, FakeAttendanceRepo } from '../attendance/attendance-test-kit';
import { TipsService } from './tips.service';

const WEEK = '2026-11-16';
const NOW = at('12:00', '2026-11-24');

class FakeTipsRepo {
  payments: { at: Date; method: string; tip: number; status: string }[] = [];
  orders: { at: Date; service: number; status: string }[] = [];
  pools = new Map<string, any>();
  private n = 0;
  transaction = async <T>(fn: (tx: any) => Promise<T>) => fn({});
  lockWeek = async () => undefined;
  findPool = async (_o: string, weekStart: string) => this.pools.get(weekStart) ?? null;
  tipsSum = async (_o: string, from: Date, to: Date, includeCash: boolean) =>
    D(this.payments.filter((p) => p.status === 'PAID' && p.at >= from && p.at < to && (includeCash || p.method !== 'CASH')).reduce((a, p) => a + p.tip, 0));
  serviceChargeSum = async (_o: string, from: Date, to: Date) =>
    D(this.orders.filter((o) => ['PAID', 'CLOSED'].includes(o.status) && o.at >= from && o.at < to).reduce((a, o) => a + o.service, 0));
  saveDraft = async (_tx: unknown, p: any) => {
    const existing = this.pools.get(p.weekStart);
    const id = existing?.id ?? `pool${++this.n}`;
    this.pools.set(p.weekStart, {
      id, outletId: p.outletId, weekStart: new Date(`${p.weekStart}T00:00:00.000Z`), tips: p.tips, serviceCharge: p.serviceCharge,
      houseShare: p.houseShare, pool: p.pool, method: p.method, status: 'DRAFT', journalId: null, lockedById: null, lockedAt: null, lines: p.lines,
    });
    return id;
  };
  finalise = async (_tx: unknown, id: string, d: any) => {
    const row = [...this.pools.values()].find((p) => p.id === id);
    Object.assign(row, { status: 'LOCKED', ...d });
    return row;
  };
}

function setup(config = cfg()) {
  const attRepo = new FakeAttendanceRepo();
  const cfgSvc = configSvc(config);
  const attendance = new AttendanceService(attRepo as any, cfgSvc, {} as any, { record: async () => undefined } as any);
  const repo = new FakeTipsRepo();
  const ledger = new FakeLedger();
  const audit = { record: jest.fn(async () => undefined) };
  const svc = new TipsService(repo as any, attendance, attRepo as any, cfgSvc, ledger as any, audit as any);
  // Meera (bartender 1.2) works 10 h, Arun (captain 1.3) 5 h, on Fri 20 Nov.
  attRepo.events = [
    ev('s-meera', 'CLOCK_IN', at('18:00')), ev('s-meera', 'CLOCK_OUT', at('04:00', '2026-11-21')),
    ev('s-arun', 'CLOCK_IN', at('18:00')), ev('s-arun', 'CLOCK_OUT', at('23:00')),
  ];
  repo.payments = [
    { at: at('20:00'), method: 'UPI', tip: 1000, status: 'PAID' },
    { at: at('21:00'), method: 'CASH', tip: 500, status: 'PAID' },
    { at: at('22:00'), method: 'CARD', tip: 100, status: 'PENDING' }, // not paid
    { at: at('06:00', '2026-11-23'), method: 'UPI', tip: 999, status: 'PAID' }, // next week (after 05:00 Monday)
  ];
  repo.orders = [
    { at: at('21:00'), service: 2000, status: 'PAID' },
    { at: at('21:30'), service: 300, status: 'OPEN' },
    { at: at('04:00', '2026-11-23'), service: 50, status: 'PAID' }, // 04:00 Monday still belongs to Sunday's business date
  ];
  return { svc, repo, ledger, attRepo, audit };
}

const total = (xs: number[]) => Math.round(xs.reduce((a, b) => a + b, 0) * 100) / 100;

describe('GET /hr/tips (computed DRAFT)', () => {
  it('pool = tips (PAID payments, cash included) + service charge - house share (20% of service)', async () => {
    const { svc } = setup();
    const v = await svc.get(auth, WEEK, NOW);
    expect(v).toMatchObject({ status: 'DRAFT', weekStart: WEEK, weekEnd: '2026-11-22', tips: 1500, serviceCharge: 2050, houseShare: 410, pool: 3140 });
    expect(v.unallocated).toBe(false);
  });

  it('cash tips only count when includeCashTips is on', async () => {
    const { svc } = setup(cfg({ tips: { method: 'HOURS_X_POINTS', houseSharePercentOfService: 20, includeCashTips: false } }));
    const v = await svc.get(auth, WEEK, NOW);
    expect(v.tips).toBe(1000);
    expect(v.pool).toBe(1000 + 2050 - 410);
  });

  it('splits by worked hours x role points, exact to the paisa', async () => {
    const { svc } = setup();
    const v = await svc.get(auth, WEEK, NOW);
    const meera = v.lines.find((l) => l.name === 'Meera')!;
    const arun = v.lines.find((l) => l.name === 'Arun')!;
    expect(meera).toMatchObject({ hours: 10, points: 1.2 });
    expect(arun).toMatchObject({ hours: 5, points: 1.3 });
    expect(total(v.lines.map((l) => l.amount))).toBe(3140);
    expect(meera.amount).toBeCloseTo((3140 * 12) / 18.5, 1);
    expect(v.lines[0].name).toBe('Meera'); // biggest first
  });

  it('uses attendance hours (breaks deducted, D-14), not the roster', async () => {
    const { svc, attRepo } = setup();
    attRepo.events.push(ev('s-arun', 'BREAK_START', at('19:00')), ev('s-arun', 'BREAK_END', at('20:00'))); // 1 h unpaid break in Arun's 5 h
    const v = await svc.get(auth, WEEK, NOW);
    expect(v.lines.find((l) => l.name === 'Arun')!.hours).toBe(4);
  });

  it('EQUAL and HOURS methods', async () => {
    const { svc } = setup();
    const eq = await svc.update(auth, WEEK, { method: 'EQUAL' }, NOW);
    expect(eq.lines.map((l) => l.amount)).toEqual([1570, 1570]);
    const h = await svc.update(auth, WEEK, { method: 'HOURS' }, NOW);
    expect(h.lines.find((l) => l.name === 'Meera')!.amount).toBeCloseTo((3140 * 10) / 15, 1);
  });

  it('with nobody on the clock the pool stays unallocated', async () => {
    const { svc, attRepo } = setup();
    attRepo.events = [];
    const v = await svc.get(auth, WEEK, NOW);
    expect(v.lines).toEqual([]);
    expect(v.unallocated).toBe(true);
  });

  it('lists missing clock-outs as a warning, not a blocker', async () => {
    const { svc, attRepo } = setup();
    attRepo.events.push(ev('s-lena', 'CLOCK_IN', at('18:00', '2026-11-17')));
    const v = await svc.get(auth, WEEK, NOW);
    expect(v.warnings.missingClockOuts).toEqual([{ staffId: 's-lena', name: 'Lena', date: '2026-11-17' }]);
  });

  it('refuses a weekStart that is not a Monday', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.get(auth, '2026-11-17', NOW))).code).toBe('WEEK_START_INVALID');
    expect((await codeOf(svc.get(auth, 'nope', NOW))).code).toBe('WEEK_START_INVALID');
  });
});

describe('PUT /hr/tips/:weekStart (adjustments)', () => {
  it('saves adjustments with a reason and shows them on the next read', async () => {
    const { svc } = setup();
    const put = await svc.update(auth, WEEK, { adjustments: [{ staffId: 's-meera', adjustment: 100, note: 'Covered a double' }] }, NOW);
    expect(put.lines.find((l) => l.name === 'Meera')).toMatchObject({ adjustment: 100, adjustNote: 'Covered a double' });
    expect(put.adjustmentsTotal).toBe(100);
    const got = await svc.get(auth, WEEK, NOW);
    expect(got.lines.find((l) => l.name === 'Meera')!.adjustment).toBe(100);
    expect(got.payoutTotal).toBe(3240);
  });

  it('replaces the whole adjustment list when given, and keeps it when omitted', async () => {
    const { svc } = setup();
    await svc.update(auth, WEEK, { adjustments: [{ staffId: 's-meera', adjustment: 100, note: 'bonus' }] }, NOW);
    const keep = await svc.update(auth, WEEK, { method: 'HOURS' }, NOW);
    expect(keep.adjustmentsTotal).toBe(100);
    const cleared = await svc.update(auth, WEEK, { adjustments: [] }, NOW);
    expect(cleared.adjustmentsTotal).toBe(0);
  });

  it('needs a reason, a known staff member, one line per person, and no negative payout', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.update(auth, WEEK, { adjustments: [{ staffId: 's-meera', adjustment: 50, note: ' ' }] }, NOW))).code).toBe('ADJUSTMENT_NOTE_REQUIRED');
    expect((await codeOf(svc.update(auth, WEEK, { adjustments: [{ staffId: 'zzz', adjustment: 50, note: 'why not' }] }, NOW))).code).toBe('STAFF_NOT_FOUND');
    const dup = [{ staffId: 's-meera', adjustment: 5, note: 'one' }, { staffId: 's-meera', adjustment: 6, note: 'two' }];
    expect((await codeOf(svc.update(auth, WEEK, { adjustments: dup }, NOW))).code).toBe('ADJUSTMENT_DUPLICATE');
    expect((await codeOf(svc.update(auth, WEEK, { adjustments: [{ staffId: 's-arun', adjustment: -100000, note: 'too much' }] }, NOW))).code).toBe('ADJUSTMENT_TOO_LOW');
  });
});

describe('POST /hr/tips/:weekStart/lock', () => {
  it('locks, posts a balanced TIP_PAYOUT journal dated the last day of the week, incl. +/- adjustments', async () => {
    const { svc, ledger } = setup();
    await svc.update(auth, WEEK, { adjustments: [{ staffId: 's-meera', adjustment: 100, note: 'double shift' }, { staffId: 's-arun', adjustment: -50, note: 'till shortage' }] }, NOW);
    const v = await svc.lock(auth, WEEK, NOW);
    expect(v).toMatchObject({ status: 'LOCKED', pool: 3140, adjustmentsTotal: 50, payoutTotal: 3190 });
    expect(v.journalId).toBeTruthy();
    const [entry] = ledger.live('TIP_PAYOUT');
    expect(entry.sourceId).toBeTruthy();
    expect(entry.date.toISOString().slice(0, 10)).toBe('2026-11-22');
    expect(entry.outletId).toBe('o1');
    const dr = entry.lines.reduce((a, l) => a.plus(l.debit), D(0));
    const cr = entry.lines.reduce((a, l) => a.plus(l.credit), D(0));
    expect(dr.toNumber()).toBe(cr.toNumber());
    expect(ledger.balance('TIPS_PAYABLE').toNumber()).toBe(1500);
    expect(ledger.balance('SERVICE_CHARGE').toNumber()).toBe(2050);
    expect(ledger.balance('PAYROLL_PAYABLE').toNumber()).toBe(-3190);
    // house keeps 410 + 50 deducted, pays 100 extra: net income Cr 360
    expect(ledger.balance('SERVICE_CHARGE_INCOME').toNumber()).toBe(-360);
  });

  it('is LOCKED afterwards: a second lock and a PUT fail, a GET shows the snapshot even if payments change', async () => {
    const { svc, repo } = setup();
    const locked = await svc.lock(auth, WEEK, NOW);
    expect((await codeOf(svc.lock(auth, WEEK, NOW))).code).toBe('TIP_POOL_LOCKED');
    expect((await codeOf(svc.update(auth, WEEK, { method: 'EQUAL' }, NOW))).code).toBe('TIP_POOL_LOCKED');
    repo.payments.push({ at: at('20:00'), method: 'UPI', tip: 5000, status: 'PAID' });
    const got = await svc.get(auth, WEEK, NOW);
    expect(got).toMatchObject({ status: 'LOCKED', pool: 3140, journalId: locked.journalId });
    expect(got.lines.map((l) => l.name)).toEqual(['Meera', 'Arun']);
  });

  it('refuses with TIP_POOL_UNALLOCATED when nobody has hours (the pool would be stranded)', async () => {
    const { svc, attRepo, ledger } = setup();
    attRepo.events = [];
    const r = await codeOf(svc.lock(auth, WEEK, NOW));
    expect(r).toMatchObject({ status: 409, code: 'TIP_POOL_UNALLOCATED', details: { pool: 3140, allocated: 0 } });
    expect(ledger.entries).toHaveLength(0);
  });

  it('refuses an empty week with TIP_POOL_EMPTY', async () => {
    const { svc, repo } = setup();
    repo.payments = [];
    repo.orders = [];
    expect((await codeOf(svc.lock(auth, WEEK, NOW))).code).toBe('TIP_POOL_EMPTY');
  });

  it('a locked journal is not posted twice (idempotent on the pool id)', async () => {
    const { svc, ledger } = setup();
    await svc.lock(auth, WEEK, NOW);
    expect(ledger.live('TIP_PAYOUT')).toHaveLength(1);
  });

  it('the split sums to the pool exactly even with awkward numbers', async () => {
    const { svc, repo, attRepo } = setup();
    repo.payments = [{ at: at('20:00'), method: 'UPI', tip: 100.01, status: 'PAID' }];
    repo.orders = [];
    attRepo.events = [];
    for (const [id, mins] of [['s-meera', 7 * 60 + 13], ['s-arun', 6 * 60 + 43], ['s-ravi', 5 * 60 + 7]] as const) {
      attRepo.events.push(ev(id, 'CLOCK_IN', at('18:00')), ev(id, 'CLOCK_OUT', new Date(at('18:00').getTime() + mins * 60_000)));
    }
    const v = await svc.get(auth, WEEK, NOW);
    expect(total(v.lines.map((l) => l.amount))).toBe(100.01);
    expect(new Prisma.Decimal(v.lines.reduce((a, l) => a + l.share, 0)).toNumber()).toBeCloseTo(1, 3);
  });
});
