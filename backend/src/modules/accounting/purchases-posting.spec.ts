import { Prisma } from '@prisma/client';
import { codeOf, FakeAccountingRepo, OUTLET, setupMock, TENANT, totals } from './accounting-test-kit';
import { LedgerService } from './ledger.service';
import { AccountingPostingService } from './posting.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const tx = {} as any;

function setup() {
  const repo = new FakeAccountingRepo();
  const ledger = new LedgerService(repo as any, setupMock);
  const config = { get: async () => ({ revenueAccountByTaxClass: {}, defaultPaymentTermsDays: 30 }) } as any;
  const svc = new AccountingPostingService(repo as any, ledger, config, { bind: jest.fn() } as any);
  repo.vendors.push({ id: 'v1', name: 'Sunrise Traders', gstin: '33ABCDE1234F1Z5', paymentTermsDays: 15 });
  repo.grns.push({
    id: 'g1', tenantId: TENANT, outletId: OUTLET, number: 'GRN-0101', vendorId: 'v1', vendorInvoiceNo: 'SR-77',
    invoiceDate: new Date('2026-11-18T00:00:00Z'), receivedOn: new Date('2026-11-18T00:00:00Z'),
    invoiceValue: D(11800), postedById: 'u1', createdById: 'u0',
  });
  repo.grnLineRows.push(
    { grnId: 'g1', stockItemId: 'rice', invoicedQty: D(10), rate: D(1000) },
    { grnId: 'g1', stockItemId: 'rum', invoicedQty: D(1), rate: D(1800) },
  );
  repo.liquor.add('rum');
  return { repo, svc, ledger };
}

describe('onGrnPosted', () => {
  it('creates the bill (due = bill date + terms) and a balanced BILL journal split liquor / other', async () => {
    const { repo, svc } = setup();
    await svc.onGrnPosted(tx, 'g1');
    expect(repo.bills).toHaveLength(1);
    const bill = repo.bills[0];
    expect(bill.number).toBe('BILL-0001');
    expect(bill.total.toFixed(2)).toBe('11800.00');
    expect(bill.status).toBe('OPEN');
    expect(bill.dueDate.toISOString().slice(0, 10)).toBe('2026-12-03'); // 18 Nov + 15 days
    expect(bill.vendorInvoiceNo).toBe('SR-77');

    const entry = repo.entries[0];
    expect(entry.source).toBe('BILL');
    expect(entry.sourceId).toBe(bill.id);
    expect(totals(entry).debit.toFixed(2)).toBe('11800.00');
    const dr = (key: string) => entry.lines.find((l: any) => l.accountId === repo.idOf(key));
    // 10,000 food + 1,800 liquor invoiced: 11,800 splits 10,000 / 1,800
    expect(dr('INVENTORY_OTHER').debit.toFixed(2)).toBe('10000.00');
    expect(dr('INVENTORY_LIQUOR').debit.toFixed(2)).toBe('1800.00');
    expect(dr('AP').credit.toFixed(2)).toBe('11800.00');
    expect(dr('AP').partyId).toBe('v1');
  });

  it('is idempotent per GRN and ignores a zero invoice value', async () => {
    const { repo, svc } = setup();
    await svc.onGrnPosted(tx, 'g1');
    await svc.onGrnPosted(tx, 'g1');
    expect(repo.bills).toHaveLength(1);
    expect(repo.entries).toHaveLength(1);

    const fresh = setup();
    fresh.repo.grns[0].invoiceValue = D(0);
    await fresh.svc.onGrnPosted(tx, 'g1');
    expect(fresh.repo.bills).toHaveLength(0);
    await fresh.svc.onGrnPosted(tx, 'missing');
  });

  it('uses the config default terms when the vendor has none', async () => {
    const { repo, svc } = setup();
    repo.vendors[0].paymentTermsDays = 0;
    await svc.onGrnPosted(tx, 'g1');
    expect(repo.bills[0].dueDate.toISOString().slice(0, 10)).toBe('2026-12-18');
  });

  it('dates the journal today when the bill date is locked, and keeps the bill date on the bill', async () => {
    const { repo, svc } = setup();
    repo.lock(OUTLET, '2026-11-18');
    expect(await codeOf(svc.onGrnPosted(tx, 'g1'))).toBeNull();
    expect(repo.bills[0].billDate.toISOString().slice(0, 10)).toBe('2026-11-18');
    expect(repo.entries[0].date.toISOString().slice(0, 10)).not.toBe('2026-11-18');
  });
});

describe('onDebitNote', () => {
  it('posts Dr AP / Cr purchase returns and drops the bill (13,924 - 590)', async () => {
    const { repo, svc } = setup();
    repo.grns[0].invoiceValue = D(13924);
    await svc.onGrnPosted(tx, 'g1');
    repo.debitNotes.push({ id: 'd1', tenantId: TENANT, outletId: OUTLET, number: 'DN-0007', vendorId: 'v1', grnId: 'g1', amount: D(590), reason: '1 x keg invoiced, not received', createdAt: new Date('2026-11-18T06:00:00Z') });
    await svc.onDebitNote(tx, 'd1');
    const bill = repo.bills[0];
    expect(bill.debitNotes.toFixed(2)).toBe('590.00');
    expect(bill.total.minus(bill.debitNotes).toFixed(2)).toBe('13334.00');
    const dn = repo.entries.find((e) => e.source === 'DEBIT_NOTE')!;
    expect(totals(dn).debit.toFixed(2)).toBe('590.00');
    expect(dn.lines.find((l: any) => l.accountId === repo.idOf('AP')).debit.toFixed(2)).toBe('590.00');
    expect(dn.lines.find((l: any) => l.accountId === repo.idOf('PURCHASE_RETURNS')).credit.toFixed(2)).toBe('590.00');
  });

  it('is idempotent per note and still posts when the GRN has no bill', async () => {
    const { repo, svc } = setup();
    await svc.onGrnPosted(tx, 'g1');
    repo.debitNotes.push({ id: 'd1', tenantId: TENANT, outletId: OUTLET, number: 'DN-1', vendorId: 'v1', grnId: 'g1', amount: D(100), reason: 'short', createdAt: new Date('2026-11-18T06:00:00Z') });
    await svc.onDebitNote(tx, 'd1');
    await svc.onDebitNote(tx, 'd1');
    expect(repo.bills[0].debitNotes.toFixed(2)).toBe('100.00');
    expect(repo.entries.filter((e) => e.source === 'DEBIT_NOTE')).toHaveLength(1);

    repo.debitNotes.push({ id: 'd2', tenantId: TENANT, outletId: OUTLET, number: 'DN-2', vendorId: 'v1', grnId: 'no-bill', amount: D(50), reason: 'x', createdAt: new Date('2026-11-18T06:00:00Z') });
    await svc.onDebitNote(tx, 'd2');
    expect(repo.entries.filter((e) => e.source === 'DEBIT_NOTE')).toHaveLength(2);
    await svc.onDebitNote(tx, 'missing');
  });

  it('a debit note equal to the bill marks it PAID', async () => {
    const { repo, svc } = setup();
    await svc.onGrnPosted(tx, 'g1');
    repo.debitNotes.push({ id: 'd1', tenantId: TENANT, outletId: OUTLET, number: 'DN-1', vendorId: 'v1', grnId: 'g1', amount: D(11800), reason: 'all', createdAt: new Date('2026-11-18T06:00:00Z') });
    await svc.onDebitNote(tx, 'd1');
    expect(repo.bills[0].status).toBe('PAID');
  });
});
