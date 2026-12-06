import { Prisma } from '@prisma/client';
import { businessDateFor } from '../../common/pricing/business-date';
import { OutletScopeService } from '../../common/tenancy/outlet-scope';
import { ApprovalsService } from '../approvals/approvals.service';
import { addDays, dayWindow } from '../orders/business-day-window';
import { PermissionsService } from '../personas/permissions.service';
import { HoService } from './ho.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const MAIN = 'main';
const ROOF = 'roof';
const CK = 'ck';
const POL = 'pol';
const TZ = 'Asia/Kolkata';
const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
    return null;
  } catch (e) {
    return (e as any).getResponse().code as string;
  }
};

const OUTLETS = [
  { id: MAIN, name: 'Main outlet', code: 'MAIN', kind: 'OUTLET', ownership: 'COMPANY_OWNED', timezone: TZ },
  { id: ROOF, name: 'Rooftop bar', code: 'ROOF', kind: 'OUTLET', ownership: 'COMPANY_OWNED', timezone: TZ },
  { id: CK, name: 'Central kitchen', code: 'CK', kind: 'CENTRAL_KITCHEN', ownership: 'COMPANY_OWNED', timezone: TZ },
  { id: POL, name: 'Pollachi', code: 'POL', kind: 'OUTLET', ownership: 'FRANCHISE', timezone: TZ },
];

const CUR_FROM = '2026-11-20';
const CUR_START = dayWindow(CUR_FROM, TZ).start.getTime();

const agg = (gross: number, discounts: number, orders: number, covers: number, tax = 0, serviceCharge = 0) => ({
  gross: D(gross), discounts: D(discounts), tax: D(tax), serviceCharge: D(serviceCharge), orders, covers,
});
const ZERO_AGG = agg(0, 0, 0, 0);

/** In-memory HoRepository. Windows at or after CUR_START are the current period, earlier ones the previous. */
function fakeRepo(over: Record<string, unknown> = {}) {
  const cur: Record<string, ReturnType<typeof agg>> = { [MAIN]: agg(100000, 5000, 100, 250, 5000, 2000), [ROOF]: agg(60000, 0, 40, 80) };
  const prev: Record<string, ReturnType<typeof agg>> = { [MAIN]: agg(80000, 0, 90, 200) };
  const repo: any = {
    outlets: jest.fn(async (ids: string[]) => OUTLETS.filter((o) => ids.includes(o.id))),
    orderAggregate: jest.fn(async (id: string, start: Date) => ((start.getTime() >= CUR_START ? cur : prev)[id] ?? ZERO_AGG)),
    voidAggregate: jest.fn(async (id: string) => (id === MAIN ? { count: 2, amount: D(1200) } : { count: 0, amount: D(0) })),
    itemGroups: jest.fn(async (id: string) =>
      id === MAIN
        ? [
            { productId: 'p-liquor', taxClassId: 'tc-liq', gross: D(20000), discount: D(0) },
            { productId: 'p-food', taxClassId: 'tc-5', gross: D(50000), discount: D(5000) },
            { productId: 'p-juice', taxClassId: 'tc-5', gross: D(30000), discount: D(0) },
          ]
        : [],
    ),
    liquorTaxClassIds: jest.fn(async () => new Set(['tc-liq'])),
    productCategories: jest.fn(async (ids: string[]) =>
      ids.map((id) => ({ productId: id, categoryName: id === 'p-food' ? 'Mains' : 'Drinks', ticketKind: id === 'p-food' ? 'KOT' : 'BOT' })),
    ),
    hourlyCosts: jest.fn(async (id: string) => (id === MAIN ? new Map([['s1', D(200)]]) : new Map())),
    attendance: jest.fn(async () => [
      { staffId: 's1', type: 'CLOCK_IN', at: new Date('2026-11-20T04:30:00Z'), voidedAt: null },
      { staffId: 's1', type: 'CLOCK_OUT', at: new Date('2026-11-20T12:30:00Z'), voidedAt: null },
    ]),
    productSales: jest.fn(async (id: string) =>
      id === MAIN
        ? [{ productId: 'p1', name: 'Classic Mojito', qty: 10, revenue: D(3500) }, { productId: 'p2', name: 'Wings', qty: 20, revenue: D(4000) }]
        : id === ROOF
          ? [{ productId: 'p1', name: 'Classic Mojito', qty: 15, revenue: D(5775) }]
          : [],
    ),
    salesByHour: jest.fn(async (_t: string, id: string) =>
      id === MAIN ? [{ hour: 13, net: D(1000) }, { hour: 20, net: D(2500) }] : id === ROOF ? [{ hour: 21, net: D(4000) }] : [],
    ),
    orderCount: jest.fn(async (id: string) => (id === MAIN ? 5 : id === ROOF ? 3 : 0)),
    openOrderCounts: jest.fn(async () => new Map([[MAIN, 4]])),
    occupiedTableCounts: jest.fn(async () => new Map([[MAIN, 6], [ROOF, 2]])),
    zCloses: jest.fn(async () => []),
    userNames: jest.fn(async () => new Map([['u-priya', 'Priya']])),
    stockBelowPar: jest.fn(async () => [{ outletId: ROOF, stockItemId: 'si1', name: 'Gravy base', baseUnit: 'G', onHand: D(2000), parLevel: D(8000) }]),
    staleDevices: jest.fn(async () => [{ id: 'd1', outletId: MAIN, name: 'Bar tablet', lastSeenAt: new Date(Date.now() - 25 * 60_000) }]),
    waitingIndents: jest.fn(async () => [
      { id: 'in1', number: 'IND-0001', fromOutletId: CK, toOutletId: ROOF, fromOutlet: { name: 'Central kitchen' }, toOutlet: { name: 'Rooftop bar' } },
    ]),
    expireStale: jest.fn(async () => ({ count: 0 })),
    pendingApprovals: jest.fn(async () => [
      {
        id: 'a1', type: 'VOID', status: 'PENDING', orderId: 'o1', reason: 'Wrong item', payload: { itemIds: 'order' }, requestedById: 'u2', approverId: null,
        createdAt: new Date('2026-11-20T10:00:00Z'), decidedAt: null, expiresAt: new Date('2026-11-20T10:15:00Z'),
        outletId: ROOF, outlet: { name: 'Rooftop bar' }, requestedBy: { displayName: 'Ravi', username: 'ravi' }, order: { orderNumber: 'A-1043' },
      },
    ]),
    findApproval: jest.fn(async (id: string) => (id === 'a1' ? { id: 'a1', outletId: ROOF } : null)),
    personaAt: jest.fn(async () => 'mgr'),
    ...over,
  };
  return repo;
}

const GRANTS: Record<string, Record<string, { level: string; limit: number | null }>> = {
  mgr: { 'sales.void': { level: 'APPROVE', limit: null } },
  waiter: { 'sales.void': { level: 'VIEW', limit: null } },
};

function build(opts: { scope?: string[]; repo?: any; persona?: string | null } = {}) {
  const repo = opts.repo ?? fakeRepo();
  if (opts.persona !== undefined) repo.personaAt = jest.fn(async () => opts.persona);
  const scope = new OutletScopeService({ accessibleOutletIds: async () => opts.scope ?? [MAIN, ROOF, CK] } as any);
  const realPermissions = new PermissionsService({} as any);
  const permissions: any = { forPersona: jest.fn(async (id: string) => GRANTS[id] ?? {}), check: (u: any, k: any, m: any) => realPermissions.check(u, k, m) };
  const approvalRepo: any = {
    expireStale: jest.fn(async () => ({ count: 0 })),
    findApproval: jest.fn(async (id: string, outletId: string) =>
      id === 'a1' && outletId === ROOF ? { id: 'a1', type: 'VOID', status: 'PENDING', orderId: 'o1' } : null,
    ),
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    updateApproval: jest.fn(async (_tx: unknown, id: string, data: any) => ({
      id, type: 'VOID', orderId: 'o1', reason: 'Wrong item', payload: {}, requestedById: 'u2', createdAt: new Date(), expiresAt: new Date(), ...data,
    })),
  };
  const audit: any = { record: jest.fn(async () => undefined) };
  const approvals = new ApprovalsService(approvalRepo, {} as any, permissions, audit);
  const svc = new HoService(repo, scope, approvals, permissions);
  return { svc, repo, approvalRepo, audit };
}

const auth: any = { userId: 'u-admin', tenantId: 't1', outletId: MAIN, permissions: {} };

describe('scope', () => {
  it('uses every outlet in hoScope when none is named', async () => {
    const { svc, repo } = build();
    await svc.summary(auth, { from: CUR_FROM, to: CUR_FROM });
    expect(repo.outlets).toHaveBeenCalledWith([MAIN, ROOF, CK]);
  });

  it('narrows to the named outlets that are in scope', async () => {
    const { svc, repo } = build();
    await svc.summary(auth, { from: CUR_FROM, to: CUR_FROM, outletIds: `${ROOF},${POL}` });
    expect(repo.outlets).toHaveBeenCalledWith([ROOF]);
  });

  it('refuses outlets outside the caller scope with OUTLET_SCOPE (every endpoint)', async () => {
    const { svc } = build();
    const q = { outletIds: POL };
    expect(await codeOf(svc.outlets(auth, POL))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.summary(auth, q))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.salesByHour(auth, q))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.topProducts(auth, q))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.dayClose(auth, q))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.alerts(auth, POL))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.approvalsInbox(auth, POL))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.export(auth, q))).toBe('OUTLET_SCOPE');
  });

  it('refuses a caller with no outlets at all', async () => {
    const { svc } = build({ scope: [] });
    expect(await codeOf(svc.summary(auth, {}))).toBe('OUTLET_SCOPE');
  });
});

describe('summary', () => {
  it('computes per-outlet metrics, totals and the change vs the previous period', async () => {
    const { svc } = build({ scope: [MAIN, ROOF] });
    const s = await svc.summary(auth, { from: CUR_FROM, to: CUR_FROM });
    expect(s).toMatchObject({ from: '2026-11-20', to: '2026-11-20', compareFrom: '2026-11-19', compareTo: '2026-11-19' });

    const main = s.outlets.find((o) => o.outletId === MAIN)!;
    expect(main).toMatchObject({
      name: 'Main outlet', code: 'MAIN', kind: 'OUTLET', ownership: 'COMPANY_OWNED',
      netSales: '95000.00', grossSales: '100000.00', discounts: '5000.00', tax: '5000.00', serviceCharge: '2000.00',
      orders: 100, covers: 250, perCover: '380.00', voidCount: 2, voidAmount: '1200.00',
      liquorSales: '20000.00', foodSales: '45000.00', beverageSales: '30000.00', otherSales: '0.00',
      prevNetSales: '80000.00', changePercent: '18.8',
    });
    expect(main.labourPercent).toBe('1.7'); // 8 h x 200 = 1,600 on 95,000

    const roof = s.outlets.find((o) => o.outletId === ROOF)!;
    expect(roof).toMatchObject({ netSales: '60000.00', orders: 40, prevNetSales: '0.00', changePercent: null, labourPercent: null, perCover: '750.00' });

    expect(s.totals).toMatchObject({
      netSales: '155000.00', orders: 140, covers: 330, perCover: '469.70', voidCount: 2, prevNetSales: '80000.00', changePercent: '93.8', labourPercent: '1.0',
    });
  });

  it('defaults to today at the caller outlet and bounds the range', async () => {
    const { svc } = build();
    const today = businessDateFor(new Date(), TZ, '05:00');
    const s = await svc.summary(auth, {});
    expect(s.from).toBe(today);
    expect(s.to).toBe(today);
    expect(s.compareTo).toBe(addDays(today, -1));
    expect(await codeOf(svc.summary(auth, { from: '2026-11-20', to: '2026-11-10' }))).toBe('DATE_RANGE_INVALID');
    expect(await codeOf(svc.summary(auth, { from: '2024-01-01', to: '2026-11-10' }))).toBe('RANGE_TOO_LONG');
    expect(await codeOf(svc.summary(auth, { from: '2026-13-45' }))).toBe('DATE_INVALID');
  });

  it('applies each outlet its own timezone to the window', async () => {
    const repo = fakeRepo();
    repo.outlets = jest.fn(async () => [{ ...OUTLETS[0], timezone: 'Asia/Dubai' }]);
    const { svc } = build({ repo });
    await svc.summary(auth, { from: CUR_FROM, to: CUR_FROM, outletIds: MAIN });
    const [, start, end] = repo.orderAggregate.mock.calls[0];
    expect(start).toEqual(dayWindow(CUR_FROM, 'Asia/Dubai').start);
    expect(end).toEqual(dayWindow(CUR_FROM, 'Asia/Dubai').end);
  });
});

describe('sales by hour, top products, day close', () => {
  it('returns 24 outlet-local hours per outlet', async () => {
    const { svc } = build({ scope: [MAIN, ROOF] });
    const r = await svc.salesByHour(auth, { date: CUR_FROM });
    expect(r.hours).toEqual(Array.from({ length: 24 }, (_, i) => i));
    const main = r.series.find((s) => s.outletId === MAIN)!;
    expect(main.values).toHaveLength(24);
    expect(main.values[13]).toBe('1000.00');
    expect(main.values[20]).toBe('2500.00');
    expect(main.values[0]).toBe('0.00');
    expect(r.series.find((s) => s.outletId === ROOF)!.values[21]).toBe('4000.00');
  });

  it('ranks products across outlets with per-outlet quantities', async () => {
    const { svc } = build({ scope: [MAIN, ROOF] });
    const r = await svc.topProducts(auth, { from: CUR_FROM, to: CUR_FROM, limit: 10 });
    expect(r.data.map((p) => [p.productId, p.qty, p.revenue])).toEqual([['p1', 25, '9275.00'], ['p2', 20, '4000.00']]);
    expect(r.data[0].byOutlet).toEqual([{ outletId: MAIN, qty: 10, revenue: '3500.00' }, { outletId: ROOF, qty: 15, revenue: '5775.00' }]);
    expect(r.data[0].categoryName).toBe('Drinks');
    expect((await svc.topProducts(auth, { from: CUR_FROM, to: CUR_FROM, limit: 1 })).data).toHaveLength(1);
  });

  it('reports day-close status, cash variance and who locked', async () => {
    const today = businessDateFor(new Date(), TZ, '05:00');
    const repo = fakeRepo({
      zCloses: jest.fn(async () => [{ outletId: MAIN, businessDate: new Date(`${today}T00:00:00Z`), lockedAt: new Date('2026-11-21T01:00:00Z'), lockedById: 'u-priya', cashCounted: D(10000), cashExpected: D(9950) }]),
    });
    const { svc } = build({ repo, scope: [MAIN, ROOF, CK] });
    const r = await svc.dayClose(auth, {});
    expect(r.data.find((d) => d.outletId === MAIN)).toEqual({ outletId: MAIN, name: 'Main outlet', status: 'LOCKED', cashVariance: '50.00', lockedAt: '2026-11-21T01:00:00.000Z', lockedBy: 'Priya' });
    expect(r.data.find((d) => d.outletId === ROOF)).toMatchObject({ status: 'OPEN', cashVariance: null, lockedAt: null, lockedBy: null });
    expect(r.data.find((d) => d.outletId === CK)).toMatchObject({ status: 'NOT_STARTED' });
  });
});

describe('outlets (live line)', () => {
  it('gives the live status of every outlet in scope', async () => {
    const today = businessDateFor(new Date(), TZ, '05:00');
    const repo = fakeRepo({
      zCloses: jest.fn(async () => [{ outletId: MAIN, businessDate: new Date(`${today}T00:00:00Z`), lockedAt: new Date(), lockedById: null, cashCounted: null, cashExpected: null }]),
    });
    const { svc } = build({ repo });
    const { data } = await svc.outlets(auth);
    const main = data.find((o) => o.id === MAIN)!;
    expect(main).toMatchObject({ code: 'MAIN', businessDate: today, dayStatus: 'LOCKED', openOrders: 4, occupiedTables: 6, timezone: TZ });
    expect(data.find((o) => o.id === ROOF)).toMatchObject({ dayStatus: 'OPEN', openOrders: 0, occupiedTables: 2 });
    expect(data.find((o) => o.id === CK)).toMatchObject({ dayStatus: 'NOT_STARTED', netSalesToday: '0.00' });
    expect(main.netSalesToday).toBe('95000.00');
  });
});

describe('alerts', () => {
  it('collects approvals, indents, unlocked days, stock below par and offline devices', async () => {
    const repo = fakeRepo({ orderCount: jest.fn(async (id: string) => (id === MAIN ? 5 : 0)) }); // only Main traded yesterday
    const { svc } = build({ repo, scope: [MAIN, ROOF] });
    const { data } = await svc.alerts(auth);
    const kinds = data.map((a) => a.kind);
    expect(kinds).toEqual(['APPROVAL', 'INDENT', 'DAY', 'STOCK', 'DEVICE']);
    expect(data[0]).toMatchObject({ outletId: ROOF, outletName: 'Rooftop bar', ref: 'a1' });
    expect(data[0].text).toContain('Void approval waiting');
    // The supplier (CK) is not in scope: the alert sits at the requester.
    expect(data[1]).toMatchObject({ outletId: ROOF, ref: 'in1', text: 'Indent IND-0001 is waiting for Central kitchen' });
    expect(data[2]).toMatchObject({ outletId: MAIN, kind: 'DAY' }); // Main traded yesterday and has no Z lock
    expect(data[3].text).toBe('Gravy base is below par: 2000 of 8000 g');
    expect(data[4]).toMatchObject({ outletId: MAIN, ref: 'd1' });
    expect(data[4].text).toMatch(/offline for 2[45] min/);
  });

  it('puts the indent at the supplier when the supplier is in scope', async () => {
    const { svc } = build({ scope: [MAIN, ROOF, CK] });
    const { data } = await svc.alerts(auth);
    expect(data.find((a) => a.kind === 'INDENT')).toMatchObject({ outletId: CK, text: 'Indent IND-0001 from Rooftop bar is waiting to be accepted' });
  });

  it('does not flag yesterday when it is locked', async () => {
    const yesterday = addDays(businessDateFor(new Date(), TZ, '05:00'), -1);
    const repo = fakeRepo({ zCloses: jest.fn(async () => [{ outletId: MAIN, businessDate: new Date(`${yesterday}T00:00:00Z`), lockedAt: new Date(), lockedById: null }]) });
    const { svc } = build({ repo, scope: [MAIN] });
    expect((await svc.alerts(auth)).data.find((a) => a.kind === 'DAY')).toBeUndefined();
  });
});

describe('approvals', () => {
  it('lists the pending approvals of every outlet with the outlet name', async () => {
    const { svc } = build({ scope: [MAIN, ROOF] });
    const { data } = await svc.approvalsInbox(auth);
    expect(data).toHaveLength(1);
    expect(data[0]).toMatchObject({ id: 'a1', type: 'VOID', status: 'PENDING', outletId: ROOF, outletName: 'Rooftop bar', requestedByName: 'Ravi', orderNumber: 'A-1043', reason: 'Wrong item' });
  });

  it('approves a void raised at Rooftop without switching outlet (persona at Rooftop grants APPROVE)', async () => {
    const { svc, approvalRepo, audit } = build({ persona: 'mgr' });
    const res = await svc.decide(auth, 'a1', { decision: 'APPROVED' });
    expect(res).toMatchObject({ id: 'a1', status: 'APPROVED', approverId: 'u-admin' });
    expect(approvalRepo.findApproval).toHaveBeenCalledWith('a1', ROOF);
    expect(audit.record).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ action: 'approval.approved', metadata: expect.objectContaining({ outletId: ROOF, viaHeadOffice: true }) }));
  });

  it('declines with the same code path', async () => {
    const { svc, audit } = build({ persona: 'mgr' });
    expect(await svc.decide(auth, 'a1', { decision: 'DECLINED' })).toMatchObject({ status: 'DECLINED' });
    expect(audit.record).not.toHaveBeenCalled();
  });

  it('refuses with APPROVAL_FORBIDDEN when the persona at that outlet lacks APPROVE on the key', async () => {
    const { svc, approvalRepo } = build({ persona: 'waiter' });
    expect(await codeOf(svc.decide(auth, 'a1', { decision: 'APPROVED' }))).toBe('APPROVAL_FORBIDDEN');
    expect(approvalRepo.updateApproval).not.toHaveBeenCalled();
  });

  it('refuses with APPROVAL_FORBIDDEN when the caller has no persona at that outlet', async () => {
    const { svc } = build({ persona: null });
    expect(await codeOf(svc.decide(auth, 'a1', { decision: 'APPROVED' }))).toBe('APPROVAL_FORBIDDEN');
  });

  it('refuses an approval of an outlet outside the caller scope (OUTLET_SCOPE) and an unknown one (404)', async () => {
    const { svc } = build({ scope: [MAIN] });
    expect(await codeOf(svc.decide(auth, 'a1', { decision: 'APPROVED' }))).toBe('OUTLET_SCOPE');
    const ok = build();
    expect(await codeOf(ok.svc.decide(auth, 'missing', { decision: 'APPROVED' }))).toBe('APPROVAL_NOT_FOUND');
  });
});

describe('export', () => {
  it('builds an .xlsx with the four sheets', async () => {
    const { svc } = build({ scope: [MAIN, ROOF] });
    const file = await svc.export(auth, { from: CUR_FROM, to: CUR_FROM });
    expect(file.filename).toBe('head-office-2026-11-20-to-2026-11-20.xlsx');
    expect(file.contentType).toContain('spreadsheetml');
    const ExcelJS = await import('exceljs');
    const wb = new ExcelJS.Workbook();
    await wb.xlsx.load(file.body as unknown as ArrayBuffer);
    expect(wb.worksheets.map((w) => w.name)).toEqual(['Summary', 'Outlets', 'Top products', 'Day close']);
    expect(wb.getWorksheet('Outlets')!.rowCount).toBe(3); // header + 2 outlets
  });
});
