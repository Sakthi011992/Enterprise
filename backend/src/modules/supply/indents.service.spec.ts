import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { IndentsService } from './indents.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const tx = {} as any;

async function codeOf(p: Promise<unknown>): Promise<string | null> {
  try {
    await p;
    return null;
  } catch (e) {
    return (e as any).getResponse?.().code ?? `ERR:${(e as Error).message}`;
  }
}

const authAt = (outletId: string, perms: Record<string, string> = {}): AuthUser =>
  ({
    userId: 'u1', tenantId: 't1', outletId, username: 'x', personaId: 'p', personaKey: 'storekeeper', role: 'USER',
    permissions: Object.fromEntries(Object.entries({ 'supply.indent': 'EDIT', 'supply.dispatch': 'EDIT', ...perms }).map(([k, v]) => [k, { level: v, limit: null }])),
  }) as any;

const OUTLETS: Record<string, any> = {
  ck: { id: 'ck', name: 'Central kitchen', code: 'CK', isActive: true, ownership: 'COMPANY_OWNED', kind: 'CENTRAL_KITCHEN', stateCode: '33', gstin: null, franchise: null },
  roof: { id: 'roof', name: 'Rooftop bar', code: 'ROOF', isActive: true, ownership: 'COMPANY_OWNED', kind: 'OUTLET', stateCode: '33', gstin: null, franchise: null },
  pol: { id: 'pol', name: 'Pollachi', code: 'POL', isActive: true, ownership: 'FRANCHISE', kind: 'OUTLET', stateCode: '33', gstin: '33AAAAA0000A1Z5', franchise: { supplyMarkupPercent: D(10) } },
};
const LOCATIONS: Record<string, any> = {
  'ck-store': { id: 'ck-store', outletId: 'ck', name: 'Central store', isActive: true },
  'roof-kit': { id: 'roof-kit', outletId: 'roof', name: 'Kitchen', isActive: true },
  'pol-kit': { id: 'pol-kit', outletId: 'pol', name: 'Kitchen', isActive: true },
};

function setup(opts: { allowLiquor?: boolean } = {}) {
  const items: Record<string, any> = {
    gravy: { id: 'gravy', name: 'Gravy base', baseUnit: 'G', isActive: true, isLiquor: false, avgCost: D('0.18'), supplyGstPercent: D(5) },
    patty: { id: 'patty', name: 'Burger patty', baseUnit: 'PC', isActive: true, isLiquor: false, avgCost: D(45), supplyGstPercent: null },
    rum: { id: 'rum', name: 'Rum', baseUnit: 'ML', isActive: true, isLiquor: true, avgCost: D(2), supplyGstPercent: null },
  };
  const state = { indents: new Map<string, any>(), seq: 0, notifications: [] as any[], posted: [] as any[], hookCalls: [] as string[], onHand: { gravy: D(18000), patty: D(100), rum: D(1000) } as Record<string, Prisma.Decimal> };

  const repo: any = {
    transaction: async (fn: any) => fn(tx),
    findOutlet: async (id: string) => OUTLETS[id] ?? null,
    findOutletsByIds: async (ids: string[]) => ids.map((i) => OUTLETS[i]).filter(Boolean),
    findLocation: async (id: string) => LOCATIONS[id] ?? null,
    findLocationsByIds: async (ids: string[]) => ids.map((i) => LOCATIONS[i]).filter(Boolean),
    activeLocationIds: async (outletId: string) => Object.values(LOCATIONS).filter((l: any) => l.outletId === outletId).map((l: any) => l.id),
    findItems: async (ids: string[]) => ids.map((i) => items[i]).filter(Boolean),
    levelsAt: async () => [],
    parLevelsAt: async () => [
      { stockItemId: 'gravy', onHand: D(2000), parLevel: D(8000) },
      { stockItemId: 'patty', onHand: D(10), parLevel: D(50) },
      { stockItemId: 'rum', onHand: D(0), parLevel: D(5000) },
    ],
    stockedItemIds: async () => new Set(['gravy', 'patty', 'rum']),
    findUsers: async () => [],
    createNotification: async (_t: any, d: any) => state.notifications.push(d),
    findIndent: async (id: string) => state.indents.get(id) ?? null,
    listIndents: async (where: any) =>
      [...state.indents.values()].filter(
        (i) =>
          (!where.toOutletId || i.toOutletId === where.toOutletId) &&
          (!where.fromOutletId || i.fromOutletId === where.fromOutletId) &&
          (!where.status || (where.status.not ? i.status !== where.status.not : i.status === where.status)),
      ),
    boardIndents: async () => [...state.indents.values()].filter((i) => ['SUBMITTED', 'ACCEPTED'].includes(i.status)),
    createIndent: async (_t: any, data: any) => {
      const id = `i${++state.seq}`;
      const row = {
        ...data, id, createdAt: new Date(), updatedAt: new Date(), submittedAt: null, acceptedAt: null, acceptedById: null,
        dispatchedAt: null, dispatchedById: null, receivedAt: null, receivedById: null, rejectReason: null, fromLocationId: null,
        supplyInvoiceNo: null, subtotal: null, cgst: null, sgst: null, igst: null, total: null,
        lines: data.lines.create.map((l: any, n: number) => ({ id: `${id}-l${n}`, indentId: id, qtyApproved: null, qtyDispatched: null, qtyReceived: null, unitCost: null, unitPrice: null, gstPercent: null, shortReason: null, ...l })),
      };
      state.indents.set(id, row);
      return row;
    },
    moveStatus: async (_t: any, id: string, from: string[], data: any) => {
      const row = state.indents.get(id);
      if (!from.includes(row.status)) return false;
      Object.assign(row, data);
      return true;
    },
    replaceLines: async (_t: any, id: string, lines: any[]) => {
      state.indents.get(id).lines = lines.map((l, n) => ({ id: `${id}-n${n}`, indentId: id, qtyApproved: null, qtyDispatched: null, qtyReceived: null, unitCost: null, unitPrice: null, gstPercent: null, shortReason: null, ...l }));
    },
    updateLine: async (_t: any, lineId: string, data: any) => {
      for (const row of state.indents.values()) for (const l of row.lines) if (l.id === lineId) Object.assign(l, data);
    },
  };
  const docs: any = { next: jest.fn(async (_t: any, _tn: string, key: string) => ({ IND: 1, SUP: 1 } as any)[key] ?? 1) };
  const ledger: any = {
    onHand: async (_t: any, _loc: string, item: string) => state.onHand[item] ?? D(0),
    post: jest.fn(async (_t: any, ctx: any, inputs: any[]) => { state.posted.push({ ctx, inputs }); return []; }),
  };
  const realtime: any = { publish: jest.fn() };
  const config: any = { get: async () => ({ franchisorStateCode: '33', royaltyGstPercent: '18.00', defaultSupplyGstPercent: '5.00', allowLiquorInterOutlet: opts.allowLiquor ?? false }) };
  const perms: any = { check: (u: any, key: string, min: string) => { const order = ['NONE', 'VIEW', 'EDIT']; return order.indexOf(u.permissions[key]?.level ?? 'NONE') >= order.indexOf(min); } };
  const audit: any = { record: jest.fn(async () => undefined) };
  const hooks: any = {
    onIndentDispatched: async (_t: any, id: string) => { state.hookCalls.push(`out:${id}`); },
    onIndentReceived: async (_t: any, id: string) => { state.hookCalls.push(`in:${id}`); },
  };
  const svc = new IndentsService(repo, docs, ledger, realtime, config, perms, audit, hooks);
  return { svc, state, ledger, realtime, items };
}

const last = <T>(xs: T[]): T => xs[xs.length - 1];
const roof = authAt('roof');
const ck = authAt('ck');
const pol = authAt('pol');

async function submitted(s: ReturnType<typeof setup>, requester = roof, to = 'roof-kit', lines = [{ stockItemId: 'gravy', qty: 6000 }, { stockItemId: 'patty', qty: 40 }]) {
  const d = await s.svc.create({ fromOutletId: 'ck', toLocationId: to, neededBy: '2026-11-26', lines } as any, requester);
  await s.svc.submit(d.id, requester);
  return d.id;
}

describe('IndentsService requester', () => {
  it('creates a DRAFT IND-0001, merging duplicate items', async () => {
    const s = setup();
    const d = await s.svc.create({ fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-26', lines: [{ stockItemId: 'gravy', qty: 1000 }, { stockItemId: 'gravy', qty: '500' }] } as any, roof);
    expect(d.number).toBe('IND-0001');
    expect(d.status).toBe('DRAFT');
    expect(d.lines).toHaveLength(1);
    expect(d.lines[0].qtyRequested).toBe('1500.000');
    expect(d.isFranchise).toBe(false);
  });

  it('refuses a bad supplier, location, lines, items and quantities', async () => {
    const s = setup();
    const base = { fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-26', lines: [{ stockItemId: 'gravy', qty: 1 }] } as any;
    expect(await codeOf(s.svc.create({ ...base, fromOutletId: 'roof' }, roof))).toBe('SUPPLIER_INVALID');
    expect(await codeOf(s.svc.create({ ...base, fromOutletId: 'pol' }, roof))).toBe('SUPPLIER_INVALID');
    expect(await codeOf(s.svc.create({ ...base, fromOutletId: 'nope' }, roof))).toBe('SUPPLIER_INVALID');
    expect(await codeOf(s.svc.create({ ...base, toLocationId: 'ck-store' }, roof))).toBe('LOCATION_INVALID');
    expect(await codeOf(s.svc.create({ ...base, lines: [] }, roof))).toBe('EMPTY_INDENT');
    expect(await codeOf(s.svc.create({ ...base, lines: [{ stockItemId: 'ghost', qty: 1 }] }, roof))).toBe('INVALID_REFERENCE');
    expect(await codeOf(s.svc.create({ ...base, lines: [{ stockItemId: 'gravy', qty: 0 }] }, roof))).toBe('VALIDATION_FAILED');
    expect(await codeOf(s.svc.create({ ...base, neededBy: undefined }, roof))).toBe('VALIDATION_FAILED');
  });

  it('refuses liquor to a franchise always, and between company outlets unless allowed', async () => {
    const lines = [{ stockItemId: 'rum', qty: 10 }];
    const mk = (to: string) => ({ fromOutletId: 'ck', toLocationId: to, neededBy: '2026-11-26', lines }) as any;
    expect(await codeOf(setup().svc.create(mk('roof-kit'), roof))).toBe('LIQUOR_TRANSFER_NOT_ALLOWED');
    expect(await codeOf(setup({ allowLiquor: true }).svc.create(mk('roof-kit'), roof))).toBeNull();
    expect(await codeOf(setup({ allowLiquor: true }).svc.create(mk('pol-kit'), pol))).toBe('LIQUOR_TRANSFER_NOT_ALLOWED');
  });

  it('updates only a DRAFT, submits (notifying the supplier) and cancels', async () => {
    const s = setup();
    const d = await s.svc.create({ fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-26', lines: [{ stockItemId: 'gravy', qty: 1000 }] } as any, roof);
    const u = await s.svc.update(d.id, { fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-27', note: 'x', lines: [{ stockItemId: 'patty', qty: 5 }] } as any, roof);
    expect(u.neededBy).toBe('2026-11-27');
    expect(u.lines.map((l) => l.stockItemId)).toEqual(['patty']);
    const sub = await s.svc.submit(d.id, roof);
    expect(sub.status).toBe('SUBMITTED');
    expect(s.state.notifications[0]).toMatchObject({ outletId: 'ck', permissionKey: 'supply.dispatch' });
    expect(s.realtime.publish).toHaveBeenCalled();
    const ev = s.realtime.publish.mock.calls[0][0];
    expect(ev.map((e: any) => e.outletId).sort()).toEqual(['ck', 'roof']);
    expect(ev[0]).toMatchObject({ event: 'supply.indent', payload: { id: d.id, status: 'SUBMITTED' } });
    expect(await codeOf(s.svc.update(d.id, { fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-27', lines: [{ stockItemId: 'gravy', qty: 1 }] } as any, roof))).toBe('INVALID_STATUS');
    expect(await codeOf(s.svc.submit(d.id, roof))).toBe('INVALID_STATUS');
    expect((await s.svc.cancel(d.id, roof)).status).toBe('CANCELLED');
    expect(await codeOf(s.svc.cancel(d.id, roof))).toBe('INVALID_STATUS');
  });

  it('snapshots isFranchise at submit; only the requester may write; strangers get 404', async () => {
    const s = setup();
    const id = await submitted(s, pol, 'pol-kit');
    expect((await s.svc.get(id, pol)).isFranchise).toBe(true);
    expect(await codeOf(s.svc.cancel(id, ck))).toBe('INDENT_FORBIDDEN');
    expect(await codeOf(s.svc.cancel(id, authAt('main')))).toBe('INDENT_NOT_FOUND');
    expect(await codeOf(s.svc.get('missing', pol))).toBe('INDENT_NOT_FOUND');
  });

  it('checks the permission side on list and get; the supplier cannot see drafts', async () => {
    const s = setup();
    const d = await s.svc.create({ fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-26', lines: [{ stockItemId: 'gravy', qty: 1 }] } as any, roof);
    expect(await codeOf(s.svc.list({ direction: 'in' }, authAt('ck', { 'supply.dispatch': 'NONE' })))).toBe('PERMISSION_DENIED');
    expect(await codeOf(s.svc.list({ direction: 'out' }, authAt('roof', { 'supply.indent': 'NONE' })))).toBe('PERMISSION_DENIED');
    expect((await s.svc.list({ direction: 'in' }, ck)).data).toHaveLength(0);
    expect((await s.svc.list({ direction: 'in', status: 'DRAFT' }, ck)).data).toHaveLength(0);
    expect((await s.svc.list({}, roof)).data).toHaveLength(1);
    expect(await codeOf(s.svc.get(d.id, ck))).toBe('INDENT_NOT_FOUND');
  });

  it('suggests from par: items below par that the supplier stocks, never blocked liquor', async () => {
    const s = setup();
    const r = await s.svc.suggest({ toLocationId: 'roof-kit', fromOutletId: 'ck' }, roof);
    expect(r.lines.map((l) => [l.name, l.qty, l.unit])).toEqual([['Burger patty', '40.000', 'pc'], ['Gravy base', '6000.000', 'g']]);
    expect(await codeOf(s.svc.suggest({ toLocationId: 'ck-store', fromOutletId: 'ck' }, roof))).toBe('LOCATION_INVALID');
  });
});

describe('IndentsService supplier (exit test step 3)', () => {
  it('shows the indent on the board with a combined pick list', async () => {
    const s = setup();
    await submitted(s);
    const b = await s.svc.board({}, ck);
    expect(b.indents).toHaveLength(1);
    expect(b.pickList.map((p) => [p.name, p.qty, p.indents])).toEqual([['Burger patty', '40.000', 1], ['Gravy base', '6000.000', 1]]);
  });

  it('accepts with trimming and rejects over-approval', async () => {
    const s = setup();
    const id = await submitted(s);
    const lines = (await s.svc.get(id, ck)).lines;
    expect(await codeOf(s.svc.accept(id, { lines: [{ lineId: lines[0].id, qtyApproved: 7000 }] } as any, ck))).toBe('QTY_OVER_REQUESTED');
    expect(await codeOf(s.svc.accept(id, { lines: [{ lineId: 'zzz', qtyApproved: 1 }] } as any, ck))).toBe('LINE_NOT_FOUND');
    expect(await codeOf(s.svc.accept(id, { lines: [] } as any, roof))).toBe('INDENT_FORBIDDEN');
    const a = await s.svc.accept(id, { lines: [{ lineId: lines[0].id, qtyApproved: 5000 }, { lineId: lines[1].id, qtyApproved: 0 }] } as any, ck);
    expect(a.status).toBe('ACCEPTED');
    expect(a.lines.map((l) => l.qtyApproved)).toEqual(['5000.000', '0.000']);
    expect(await codeOf(s.svc.accept(id, { lines: [] } as any, ck))).toBe('INVALID_STATUS');
  });

  it('rejects with a reason and notifies the requester', async () => {
    const s = setup();
    const id = await submitted(s);
    const r = await s.svc.reject(id, { reason: 'Out of season' }, ck);
    expect(r.status).toBe('REJECTED');
    expect(r.rejectReason).toBe('Out of season');
    expect(last(s.state.notifications)).toMatchObject({ outletId: 'roof', permissionKey: 'supply.indent' });
    expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck))).toBe('INVALID_STATUS');
  });

  it('dispatches (implying accept), moves stock out and posts the hook', async () => {
    const s = setup();
    const id = await submitted(s);
    const d = await s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck);
    expect(d.status).toBe('DISPATCHED');
    expect(d.fromLocation).toEqual({ id: 'ck-store', name: 'Central store' });
    expect(d.lines.map((l) => [l.qtyDispatched, l.unitCost, l.unitPrice, l.gstPercent])).toEqual([
      ['6000.000', '0.180000', '0.180000', null],
      ['40.000', '45.000000', '45.000000', null],
    ]);
    const inputs = s.state.posted[0].inputs;
    expect(inputs.map((i: any) => [i.type, i.qty.toString(), i.refType, i.refId, i.locationId])).toEqual([
      ['TRANSFER_OUT', '-6000', 'INDENT', id, 'ck-store'],
      ['TRANSFER_OUT', '-40', 'INDENT', id, 'ck-store'],
    ]);
    expect(s.state.posted[0].ctx.outletId).toBe('ck');
    expect(s.state.hookCalls).toEqual([`out:${id}`]);
    expect(last(s.state.notifications)).toMatchObject({ outletId: 'roof' });
  });

  it('dispatch rules: location, over approved, nothing, insufficient stock', async () => {
    const s = setup();
    const id = await submitted(s);
    const lines = (await s.svc.get(id, ck)).lines;
    expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'roof-kit', lines: [] } as any, ck))).toBe('LOCATION_INVALID');
    expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [{ lineId: lines[0].id, qty: 6001 }] } as any, ck))).toBe('QTY_OVER_APPROVED');
    expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [{ lineId: 'q', qty: 1 }] } as any, ck))).toBe('LINE_NOT_FOUND');
    expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: lines.map((l) => ({ lineId: l.id, qty: 0 })) } as any, ck))).toBe('NOTHING_TO_DISPATCH');
    s.state.onHand.patty = D(10);
    expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck))).toBe('INSUFFICIENT_STOCK');
  });

  it('a franchise dispatch sets the price (cost + 10 %) and GST per line', async () => {
    const s = setup();
    const id = await submitted(s, pol, 'pol-kit', [{ stockItemId: 'gravy', qty: 20000 }]);
    const d = await s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck);
    expect(d.lines[0]).toMatchObject({ unitCost: '0.180000', unitPrice: '0.198000', gstPercent: '5.00' });
    // the franchise requester does not see the supplier's cost
    const asPol = await s.svc.get(id, pol);
    expect(asPol.lines[0].unitCost).toBeNull();
    expect(asPol.lines[0].unitPrice).toBe('0.198000');
    expect(asPol.lines[0].onHandFrom).toBeNull();
  });

  it('refuses a franchise dispatch without an agreement', async () => {
    const s = setup();
    const id = await submitted(s, pol, 'pol-kit', [{ stockItemId: 'gravy', qty: 20000 }]);
    const saved = OUTLETS.pol.franchise;
    OUTLETS.pol.franchise = null;
    try {
      expect(await codeOf(s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck))).toBe('FRANCHISE_AGREEMENT_MISSING');
    } finally {
      OUTLETS.pol.franchise = saved;
    }
  });
});

describe('IndentsService receive', () => {
  async function dispatched(s: ReturnType<typeof setup>) {
    const id = await submitted(s);
    await s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck);
    return id;
  }

  it('receives 6 kg and 38 pc (2 damaged): stock in at the sender cost, shortage notified', async () => {
    const s = setup();
    const id = await dispatched(s);
    const lines = (await s.svc.get(id, roof)).lines;
    const r = await s.svc.receive(id, { lines: [{ lineId: lines[0].id, qtyReceived: 6000 }, { lineId: lines[1].id, qtyReceived: 38, shortReason: 'DAMAGED' }] } as any, roof);
    expect(r.status).toBe('RECEIVED');
    expect(r.lines.map((l) => [l.qtyReceived, l.qtyShort, l.shortReason])).toEqual([['6000.000', '0.000', null], ['38.000', '2.000', 'DAMAGED']]);
    const inputs = s.state.posted[1].inputs;
    expect(inputs.map((i: any) => [i.type, i.qty.toString(), i.unitCost.toString(), i.locationId])).toEqual([
      ['TRANSFER_IN', '6000', '0.18', 'roof-kit'],
      ['TRANSFER_IN', '38', '45', 'roof-kit'],
    ]);
    expect(s.state.posted[1].ctx.outletId).toBe('roof');
    expect(s.state.hookCalls).toContain(`in:${id}`);
    expect(last(s.state.notifications)).toMatchObject({ outletId: 'ck', type: 'alert' });
    expect(r.supplyInvoiceNo).toBeNull();
  });

  it('rules: more than dispatched, short needs a reason, unknown line, status, side', async () => {
    const s = setup();
    const id = await dispatched(s);
    const lines = (await s.svc.get(id, roof)).lines;
    expect(await codeOf(s.svc.receive(id, { lines: [{ lineId: lines[1].id, qtyReceived: 41 }] } as any, roof))).toBe('RECEIVE_MORE_THAN_DISPATCHED');
    expect(await codeOf(s.svc.receive(id, { lines: [{ lineId: lines[1].id, qtyReceived: 38 }] } as any, roof))).toBe('SHORT_REASON_REQUIRED');
    expect(await codeOf(s.svc.receive(id, { lines: [{ lineId: 'nope', qtyReceived: 1 }] } as any, roof))).toBe('LINE_NOT_FOUND');
    expect(await codeOf(s.svc.receive(id, { lines: [] } as any, ck))).toBe('INDENT_FORBIDDEN');
    // unlisted lines count as received in full
    expect((await s.svc.receive(id, { lines: [] } as any, roof)).status).toBe('RECEIVED');
    expect(await codeOf(s.svc.receive(id, { lines: [] } as any, roof))).toBe('INVALID_STATUS');
    const fresh = setup();
    const draft = await fresh.svc.create({ fromOutletId: 'ck', toLocationId: 'roof-kit', neededBy: '2026-11-26', lines: [{ stockItemId: 'gravy', qty: 1 }] } as any, roof);
    expect(await codeOf(fresh.svc.receive(draft.id, { lines: [] } as any, roof))).toBe('INVALID_STATUS');
  });

  it('franchise receipt issues SUP-0001: 3,960 + 99 + 99 = 4,158', async () => {
    const s = setup();
    const id = await submitted(s, pol, 'pol-kit', [{ stockItemId: 'gravy', qty: 20000 }]);
    await s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck);
    const r = await s.svc.receive(id, { lines: [] } as any, pol);
    expect([r.supplyInvoiceNo, r.subtotal, r.cgst, r.sgst, r.igst, r.total]).toEqual(['SUP-0001', '3960.00', '99.00', '99.00', '0.00', '4158.00']);
    expect(r.isFranchise).toBe(true);
  });

  it('franchise bills the received quantity; nothing received means no invoice', async () => {
    const s = setup();
    const id = await submitted(s, pol, 'pol-kit', [{ stockItemId: 'gravy', qty: 20000 }]);
    await s.svc.dispatch(id, { fromLocationId: 'ck-store', lines: [] } as any, ck);
    const lines = (await s.svc.get(id, pol)).lines;
    const r = await s.svc.receive(id, { lines: [{ lineId: lines[0].id, qtyReceived: 0, shortReason: 'SHORT_SHIPPED' }] } as any, pol);
    expect(r.supplyInvoiceNo).toBeNull();
    expect(r.total).toBe('0.00');
  });
});
