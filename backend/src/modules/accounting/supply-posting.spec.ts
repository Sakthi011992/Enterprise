import { Prisma } from '@prisma/client';
import { FakeAccountingRepo, lineOf, setupMock, totals } from './accounting-test-kit';
import { LedgerService } from './ledger.service';
import { SupplyPostingService, supplyTotals } from './supply-posting';

const D = (v: number | string) => new Prisma.Decimal(v);
const tx = {} as any;
const at = new Date('2026-11-25T10:00:00Z');

function indent(over: Record<string, unknown>, lines: any[]) {
  return {
    id: 'i1', tenantId: 't1', number: 'IND-0001', fromOutletId: 'ck', toOutletId: 'roof', isFranchise: false,
    dispatchedAt: at, dispatchedById: 'u1', receivedAt: at, receivedById: 'u2',
    supplyInvoiceNo: null, subtotal: null, cgst: null, sgst: null, igst: null, total: null,
    fromOutlet: { id: 'ck', name: 'Central kitchen' }, toOutlet: { id: 'roof', name: 'Rooftop bar' },
    lines, ...over,
  };
}

function setup(row: any) {
  const repo = new FakeAccountingRepo();
  const ledger = new LedgerService(repo as any, setupMock);
  const supplyRepo = { findIndent: async () => row } as any;
  const svc = new SupplyPostingService(supplyRepo, repo as any, ledger, { bindSupplyPoster: jest.fn() } as any);
  return { repo, svc };
}

const sumKey = (repo: FakeAccountingRepo, key: string) => {
  let net = D(0);
  for (const e of repo.entries) for (const l of e.lines) if (l.accountId === repo.idOf(key)) net = net.plus(D(l.debit)).minus(D(l.credit));
  return net.toFixed(2);
};

describe('company outlet supply (exit test step 3)', () => {
  // 6 kg gravy (6000 g at 0.18) + 40 pc patty at 45 = 1,080 + 1,800; Rooftop receives 6000 g and 38 pc
  const lines = [
    { stockItemId: 'gravy', unitCost: D('0.18'), unitPrice: D('0.18'), qtyDispatched: D(6000), qtyReceived: D(6000) },
    { stockItemId: 'patty', unitCost: D(45), unitPrice: D(45), qtyDispatched: D(40), qtyReceived: D(38) },
  ];

  it('dispatch: Dr clearing / Cr inventory at the supplier', async () => {
    const { repo, svc } = setup(indent({}, lines));
    await svc.onIndentDispatched(tx, 'i1');
    const e = repo.entries[0];
    expect([e.source, e.sourceId, e.outletId]).toEqual(['INTER_OUTLET', 'i1:out', 'ck']);
    expect(lineOf(repo, e, 'INTER_OUTLET_CLEARING')).toEqual({ debit: '2880.00', credit: '0.00' });
    expect(lineOf(repo, e, 'INVENTORY_OTHER')).toEqual({ debit: '0.00', credit: '2880.00' });
  });

  it('receipt and shortage; clearing nets to 0', async () => {
    const { repo, svc } = setup(indent({}, lines));
    await svc.onIndentDispatched(tx, 'i1');
    await svc.onIndentReceived(tx, 'i1');
    const bySource = (id: string) => repo.entries.find((e) => e.sourceId === id);
    const inn = bySource('i1:in');
    expect(inn.outletId).toBe('roof');
    expect(lineOf(repo, inn, 'INVENTORY_OTHER')!.debit).toBe('2790.00'); // 1080 + 38 x 45
    expect(lineOf(repo, inn, 'INTER_OUTLET_CLEARING')!.credit).toBe('2790.00');
    const short = bySource('i1:short');
    expect(short.outletId).toBe('ck');
    expect(lineOf(repo, short, 'WASTAGE')!.debit).toBe('90.00'); // 2 pc x 45
    expect(lineOf(repo, short, 'INTER_OUTLET_CLEARING')!.credit).toBe('90.00');
    expect(sumKey(repo, 'INTER_OUTLET_CLEARING')).toBe('0.00');
    for (const e of repo.entries) expect(totals(e).debit.toFixed(2)).toBe(totals(e).credit.toFixed(2));
  });

  it('is idempotent and skips the shortage entry when nothing is short', async () => {
    const full = lines.map((l) => ({ ...l, qtyReceived: l.qtyDispatched }));
    const { repo, svc } = setup(indent({}, full));
    await svc.onIndentReceived(tx, 'i1');
    await svc.onIndentReceived(tx, 'i1');
    expect(repo.entries.map((e) => e.sourceId)).toEqual(['i1:in']);
  });

  it('splits liquor and other inventory', async () => {
    const { repo, svc } = setup(indent({}, lines));
    repo.liquor.add('patty');
    await svc.onIndentDispatched(tx, 'i1');
    const e = repo.entries[0];
    expect(lineOf(repo, e, 'INVENTORY_LIQUOR')!.credit).toBe('1800.00');
    expect(lineOf(repo, e, 'INVENTORY_OTHER')!.credit).toBe('1080.00');
  });

  it('does nothing before dispatch / receipt', async () => {
    const { repo, svc } = setup(indent({ dispatchedAt: null, receivedAt: null }, lines));
    await svc.onIndentDispatched(tx, 'i1');
    await svc.onIndentReceived(tx, 'i1');
    expect(repo.entries).toHaveLength(0);
  });

  it('moves a locked day to today', async () => {
    const { repo, svc } = setup(indent({}, lines));
    repo.lock('ck', '2026-11-25');
    await svc.onIndentDispatched(tx, 'i1');
    expect(repo.entries[0].date.toISOString().slice(0, 10)).not.toBe('2026-11-25');
  });
});

describe('franchise supply (exit test step 4)', () => {
  // 20 kg gravy: cost 180/kg (0.18/g), price 198/kg
  const lines = [{ stockItemId: 'gravy', unitCost: D('0.18'), unitPrice: D('0.198'), qtyDispatched: D(20000), qtyReceived: D(20000) }];
  const row = indent(
    { isFranchise: true, toOutlet: { id: 'pol', name: 'Pollachi' }, toOutletId: 'pol', supplyInvoiceNo: 'SUP-0001', subtotal: D(3960), cgst: D(99), sgst: D(99), igst: D(0), total: D(4158) },
    lines,
  );

  it('posts the bill, the COGS, and the franchisee mirror', async () => {
    const { repo, svc } = setup(row);
    await svc.onIndentDispatched(tx, 'i1');
    await svc.onIndentReceived(tx, 'i1');
    const bill = repo.entries.find((e) => e.sourceId === 'i1:bill');
    expect([bill.source, bill.outletId]).toEqual(['FRANCHISE_SUPPLY', 'ck']);
    expect(lineOf(repo, bill, 'FRANCHISE_RECEIVABLE')!.debit).toBe('4158.00');
    expect(lineOf(repo, bill, 'SUPPLY_SALES')!.credit).toBe('3960.00');
    expect(lineOf(repo, bill, 'GST_OUTPUT_CGST')!.credit).toBe('99.00');
    expect(lineOf(repo, bill, 'GST_OUTPUT_SGST')!.credit).toBe('99.00');
    expect(lineOf(repo, bill, 'COGS_OTHER')!.debit).toBe('3600.00');
    expect(lineOf(repo, bill, 'INTER_OUTLET_CLEARING')!.credit).toBe('3600.00');

    const mirror = repo.entries.find((e) => e.sourceId === 'i1:mirror');
    expect(mirror.outletId).toBe('pol');
    expect(lineOf(repo, mirror, 'INVENTORY_OTHER')!.debit).toBe('3960.00');
    expect(lineOf(repo, mirror, 'GST_INPUT_CGST')!.debit).toBe('99.00');
    expect(lineOf(repo, mirror, 'GST_INPUT_SGST')!.debit).toBe('99.00');
    expect(lineOf(repo, mirror, 'FRANCHISOR_PAYABLE')!.credit).toBe('4158.00');

    expect(repo.entries.some((e) => e.sourceId === 'i1:in')).toBe(false);
    expect(repo.entries.some((e) => e.sourceId === 'i1:short')).toBe(false);
    expect(sumKey(repo, 'INTER_OUTLET_CLEARING')).toBe('0.00');
  });

  it('uses IGST for an inter-state franchise', async () => {
    const r = { ...row, cgst: D(0), sgst: D(0), igst: D(198), total: D(4158) };
    const { repo, svc } = setup(r);
    await svc.onIndentReceived(tx, 'i1');
    const bill = repo.entries.find((e) => e.sourceId === 'i1:bill');
    expect(lineOf(repo, bill, 'GST_OUTPUT_IGST')!.credit).toBe('198.00');
    const mirror = repo.entries.find((e) => e.sourceId === 'i1:mirror');
    expect(lineOf(repo, mirror, 'GST_INPUT_IGST')!.debit).toBe('198.00');
  });

  it('bills the received quantity and books the shortage as wastage', async () => {
    const short = [{ ...lines[0], qtyReceived: D(18000) }];
    const r = { ...row, lines: short, subtotal: D(3564), cgst: D('89.1'), sgst: D('89.1'), total: D('3742.2') };
    const { repo, svc } = setup(r);
    await svc.onIndentReceived(tx, 'i1');
    const bill = repo.entries.find((e) => e.sourceId === 'i1:bill');
    expect(lineOf(repo, bill, 'COGS_OTHER')!.debit).toBe('3240.00');
    expect(repo.entries.find((e) => e.sourceId === 'i1:short')).toBeDefined();
    expect(sumKey(repo, 'INTER_OUTLET_CLEARING')).toBe('-3600.00'); // the dispatch entry is not posted in this test
  });
});

describe('supplyTotals', () => {
  it('short = dispatched - received per line, so clearing always nets to zero', () => {
    const t = supplyTotals([
      { liquor: false, unitCost: D('0.333333'), unitPrice: null, qtyDispatched: D(10), qtyReceived: D(7) },
    ]);
    expect(t.dispatched.other.plus(t.short.other.neg()).toFixed(2)).toBe(t.received.other.toFixed(2));
  });
});
