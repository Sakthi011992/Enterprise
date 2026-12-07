import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { SettlementsService } from './settlements.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const rejects = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    return (e as HttpException).getResponse() as { code: string; statusCode?: number };
  }
  return { code: 'NO_ERROR' };
};
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

const CHANNEL = { id: 'ch1', outletId: 'o1', kind: 'SWIGGY' };
const ORDER = { id: 'oo1', displayNumber: 'SWG-4821', completedAt: new Date('2026-12-03T12:00:00Z'), total: D('1195.00') };

function build(opts: { orders?: any[]; kind?: string; overlap?: any; lockedDates?: string[] } = {}) {
  const rows: any[] = [];
  const posted: any[] = [];
  const repo: any = {
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    outletTimezone: jest.fn(async () => 'Asia/Kolkata'),
    channel: jest.fn(async (id: string) => (id === 'ch1' ? { ...CHANNEL, kind: opts.kind ?? 'SWIGGY' } : null)),
    channelsByIds: jest.fn(async () => [{ id: 'ch1', kind: 'SWIGGY' }]),
    completedOrders: jest.fn(async () => opts.orders ?? [ORDER]),
    findOverlap: jest.fn(async () => opts.overlap ?? null),
    create: jest.fn(async (_tx: unknown, data: any) => {
      const row = { id: `s${rows.length + 1}`, createdAt: new Date(), updatedAt: new Date(), postedAt: null, ...data };
      rows.push(row);
      return row;
    }),
    update: jest.fn(async (_tx: unknown, id: string, data: any) => {
      const row = rows.find((r) => r.id === id);
      for (const [k, v] of Object.entries(data)) if (v !== undefined) row[k] = v;
      return row;
    }),
    find: jest.fn(async (id: string) => rows.find((r) => r.id === id) ?? null),
    list: jest.fn(async () => rows),
  };
  const ledger: any = {
    post: jest.fn(async (_tx: unknown, input: any) => { posted.push(input); return input; }),
    reverseBySource: jest.fn(async () => ({})),
    assertDateOpen: jest.fn(async (_t: string, _o: string, date: string) => {
      if (opts.lockedDates?.includes(date)) {
        throw new HttpException({ code: 'DAY_LOCKED', message: 'locked' }, 409);
      }
    }),
  };
  const docs: any = { next: jest.fn(async () => rows.length + 1) };
  const audit: any = { record: jest.fn() };
  const svc = new SettlementsService(repo, ledger, docs, audit);
  return { svc, repo, ledger, rows, posted, docs, audit };
}

const create = {
  channelId: 'ch1', periodFrom: '2026-12-01', periodTo: '2026-12-07', payoutDate: '2026-12-09', reference: 'UTR123',
  commission: '263.00', commissionGst: '47.34', tds: '12.00', payout: '872.66',
};

describe('SettlementsService.preview', () => {
  it('lists the completed orders of the period with the expected amount', async () => {
    const { svc, repo } = build();
    const p = await svc.preview(auth, { channelId: 'ch1', periodFrom: '2026-12-01', periodTo: '2026-12-07' });
    expect(p).toEqual({
      ordersCount: 1,
      expected: '1195.00',
      orders: [{ onlineOrderId: 'oo1', displayNumber: 'SWG-4821', completedAt: '2026-12-03T12:00:00.000Z', total: '1195.00' }],
    });
    // 05:00 business day cut-off in the outlet time zone: 01 Dec 05:00 IST .. 08 Dec 05:00 IST
    const [, start, end] = repo.completedOrders.mock.calls[0];
    expect((start as Date).toISOString()).toBe('2026-11-30T23:30:00.000Z');
    expect((end as Date).toISOString()).toBe('2026-12-07T23:30:00.000Z');
  });

  it('refuses another outlet, an own-ordering channel and a reversed period', async () => {
    const { svc } = build();
    expect((await rejects(svc.preview({ ...auth, outletId: 'o2' }, { channelId: 'ch1', periodFrom: '2026-12-01', periodTo: '2026-12-07' }))).code).toBe('CHANNEL_NOT_FOUND');
    expect((await rejects(svc.preview(auth, { channelId: 'nope', periodFrom: '2026-12-01', periodTo: '2026-12-07' }))).code).toBe('CHANNEL_NOT_FOUND');
    const own = build({ kind: 'OWN' });
    expect((await rejects(own.svc.preview(auth, { channelId: 'ch1', periodFrom: '2026-12-01', periodTo: '2026-12-07' }))).code).toBe('NOT_AGGREGATOR_CHANNEL');
    expect((await rejects(svc.preview(auth, { channelId: 'ch1', periodFrom: '2026-12-08', periodTo: '2026-12-07' }))).code).toBe('PERIOD_INVALID');
    expect((await rejects(svc.preview(auth, { channelId: 'ch1', periodFrom: '2026-13-45', periodTo: '2026-12-07' }))).code).toBe('PERIOD_INVALID');
  });
});

describe('SettlementsService.create / update', () => {
  it('creates a DRAFT AST-0001 with expected 1,195, 1 order and a difference of 0.00', async () => {
    const { svc } = build();
    const s = await svc.create(auth, create);
    expect(s).toMatchObject({
      number: 'AST-0001', channelKind: 'SWIGGY', status: 'DRAFT', ordersCount: 1, expected: '1195.00', commission: '263.00',
      commissionGst: '47.34', tds: '12.00', otherDeductions: '0.00', adjustments: '0.00', payout: '872.66', difference: '0.00',
      periodFrom: '2026-12-01', periodTo: '2026-12-07', payoutDate: '2026-12-09', reference: 'UTR123', postedAt: null,
    });
  });

  it('SETTLEMENT_OVERLAP (409) when another live settlement covers part of the period', async () => {
    const { svc } = build({ overlap: { id: 's0', number: 'AST-0007' } });
    const e = await rejects(svc.create(auth, create));
    expect(e.code).toBe('SETTLEMENT_OVERLAP');
  });

  it('a payout that does not match shows the difference', async () => {
    const { svc } = build();
    expect((await svc.create(auth, { ...create, payout: '860.00' })).difference).toBe('-12.66');
  });

  it('PATCH recomputes the figures of a draft and refuses a posted one', async () => {
    const { svc } = build();
    const s = await svc.create(auth, { ...create, payout: '860.00' });
    const fixed = await svc.update(auth, s.id, { payout: '872.66' });
    expect(fixed.difference).toBe('0.00');
    await svc.post(auth, s.id);
    expect((await rejects(svc.update(auth, s.id, { payout: '1.00' }))).code).toBe('SETTLEMENT_NOT_DRAFT');
  });
});

describe('SettlementsService.post / void', () => {
  it('posts the AGGREGATOR_SETTLEMENT journal at the payout date and marks it POSTED', async () => {
    const { svc, posted } = build();
    const s = await svc.create(auth, create);
    const done = await svc.post(auth, s.id);

    expect(done.status).toBe('POSTED');
    expect(done.postedAt).not.toBeNull();
    expect(posted).toHaveLength(1);
    expect(posted[0]).toMatchObject({ tenantId: 't1', outletId: 'o1', date: '2026-12-09', source: 'AGGREGATOR_SETTLEMENT', sourceId: s.id });
    expect(posted[0].lines.map((l: any) => l.accountKey)).toEqual([
      'BANK', 'EXP_AGGREGATOR_COMMISSION', 'GST_INPUT_CGST', 'GST_INPUT_SGST', 'TDS_RECEIVABLE', 'AGGREGATOR_RECEIVABLE',
    ]);
  });

  it('a non-zero difference is posted to Suspense', async () => {
    const { svc, posted } = build();
    const s = await svc.create(auth, { ...create, payout: '860.00' });
    await svc.post(auth, s.id);
    const suspense = posted[0].lines.find((l: any) => l.accountKey === 'SUSPENSE');
    expect(suspense.debit.toFixed(2)).toBe('12.66');
  });

  it('computes the figures again at post time (an order completed after the draft)', async () => {
    const { svc, repo, posted } = build();
    const s = await svc.create(auth, create);
    repo.completedOrders.mockResolvedValue([ORDER, { ...ORDER, id: 'oo2', displayNumber: 'SWG-1', total: D('100.00') }]);
    const done = await svc.post(auth, s.id);
    expect(done).toMatchObject({ ordersCount: 2, expected: '1295.00', difference: '-100.00' });
    expect(posted[0].lines.find((l: any) => l.accountKey === 'SUSPENSE').debit.toFixed(2)).toBe('100.00');
  });

  it('a locked payout date moves the journal to the next open date', async () => {
    const { svc, posted } = build({ lockedDates: ['2026-12-09', '2026-12-10'] });
    const s = await svc.create(auth, create);
    await svc.post(auth, s.id);
    expect(posted[0].date).toBe('2026-12-11');
  });

  it('only a draft can be posted; posting twice is refused', async () => {
    const { svc } = build();
    const s = await svc.create(auth, create);
    await svc.post(auth, s.id);
    expect((await rejects(svc.post(auth, s.id))).code).toBe('SETTLEMENT_NOT_DRAFT');
  });

  it('void: a posted settlement reverses its journal; a draft is just voided; a void one is refused', async () => {
    const a = build();
    const s = await a.svc.create(auth, create);
    await a.svc.post(auth, s.id);
    const v = await a.svc.voidSettlement(auth, s.id, 'wrong statement');
    expect(v.status).toBe('VOID');
    expect(a.ledger.reverseBySource).toHaveBeenCalledWith(expect.anything(), 't1', 'AGGREGATOR_SETTLEMENT', s.id, 'wrong statement', expect.objectContaining({ createdById: 'u1' }));
    expect((await rejects(a.svc.voidSettlement(auth, s.id))).code).toBe('SETTLEMENT_VOID');

    const b = build();
    const d = await b.svc.create(auth, create);
    expect((await b.svc.voidSettlement(auth, d.id)).status).toBe('VOID');
    expect(b.ledger.reverseBySource).not.toHaveBeenCalled();
  });

  it('404 for an unknown settlement or another outlet', async () => {
    const { svc } = build();
    const s = await svc.create(auth, create);
    expect((await rejects(svc.get({ ...auth, outletId: 'o2' }, s.id))).code).toBe('SETTLEMENT_NOT_FOUND');
    expect((await rejects(svc.post(auth, 'nope'))).code).toBe('SETTLEMENT_NOT_FOUND');
  });

  it('get returns the settlement with the orders of its period', async () => {
    const { svc } = build();
    const s = await svc.create(auth, create);
    const g = await svc.get(auth, s.id);
    expect(g.orders.map((o) => o.displayNumber)).toEqual(['SWG-4821']);
    expect((await svc.list(auth, {})).data[0].number).toBe('AST-0001');
  });
});
