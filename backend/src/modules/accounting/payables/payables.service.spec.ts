import { Prisma } from '@prisma/client';
import { AccountingHooks } from '../accounting-hooks';
import { auth, codeOf, D, dateOnly, FakeLedger } from './accounting-test-kit';
import { PayablesService } from './payables.service';

/** In-memory PayablesRepository: only what PayablesService calls. */
class FakeRepo {
  bills: any[] = [];
  payments: any[] = [];
  allocations: any[] = [];
  movements: any[] = [];
  counters: Record<string, number> = {};
  vendors = [
    { id: 'v1', name: 'Sunrise Traders', gstin: '33AAAAA0000A1Z5', paymentTermsDays: 15 },
    { id: 'v2', name: 'Metro Spirits', gstin: null, paymentTermsDays: 30 },
  ];
  accounts: any[] = [
    { id: 'acc:EXP_REPAIRS', type: 'EXPENSE', isGroup: false, active: true, systemKey: 'EXP_REPAIRS', name: 'Repairs' },
    { id: 'acc:6000', type: 'EXPENSE', isGroup: true, active: true, systemKey: null, name: 'Opex' },
    { id: 'acc:AP', type: 'LIABILITY', isGroup: false, active: true, systemKey: 'AP', name: 'AP' },
  ];
  locks: string[][] = [];
  constructor(private ledger: FakeLedger) {}

  transaction = async <T>(fn: (tx: any) => Promise<T>) => fn(this.ledger.tx());
  outletTimezone = async () => 'Asia/Kolkata';
  findVendor = async (id: string) => this.vendors.find((v) => v.id === id) ?? null;
  vendorNames = async (ids: string[]) => new Map(this.vendors.filter((v) => ids.includes(v.id)).map((v) => [v.id, v.name]));
  findAccount = async (id: string) => this.accounts.find((a) => a.id === id) ?? null;
  accountsByIds = async (ids: string[]) =>
    ids.map((id) => ({ id, systemKey: this.accounts.find((a) => a.id === id)?.systemKey ?? id.replace(/^acc:/, '') }));
  listBills = async (f: any) =>
    this.bills.filter((b) => (!f.status || b.status === f.status) && (!f.vendorId || b.vendorId === f.vendorId) && (!f.dueBefore || b.dueDate <= f.dueBefore));
  openBills = async () => this.bills.filter((b) => b.status === 'OPEN' || b.status === 'PARTLY_PAID');
  findBill = async (id: string) => this.bills.find((b) => b.id === id) ?? null;
  findBillByInvoice = async (vendorId: string, no: string) => this.bills.find((b) => b.vendorId === vendorId && b.vendorInvoiceNo === no) ?? null;
  lockBills = async (_tx: unknown, ids: string[]) => void this.locks.push(ids);
  lockOpenBillsOfVendor = async (_tx: unknown, vendorId: string) => void this.locks.push([`vendor:${vendorId}`]);
  openBillsOfVendor = async (_tx: unknown, vendorId: string) =>
    this.bills.filter((b) => b.vendorId === vendorId && (b.status === 'OPEN' || b.status === 'PARTLY_PAID')).sort((a, b) => a.dueDate.getTime() - b.dueDate.getTime());
  createBill = async (_tx: unknown, data: any) => {
    const row = { id: `b${this.bills.length + 1}`, debitNotes: D(0), paid: D(0), createdAt: new Date('2026-12-01T00:00:00Z'), ...data };
    this.bills.push(row);
    return row;
  };
  updateBill = async (_tx: unknown, id: string, data: any) => {
    const b = this.bills.find((x) => x.id === id);
    for (const [k, v] of Object.entries(data)) if (v !== undefined) b[k] = v;
    return b;
  };
  allocationsOfBill = async (billId: string) =>
    this.allocations.filter((a) => a.billId === billId).map((a) => ({ ...a, payment: this.payments.find((p) => p.id === a.paymentId) }));
  debitNotesOfGrn = async () => [];
  findGrn = async () => null;
  nextNumber = async (_tx: unknown, _t: string, key: string) => (this.counters[key] = (this.counters[key] ?? 0) + 1);
  createPayment = async (_tx: unknown, data: any) => {
    const row = { id: `p${this.payments.length + 1}`, allocations: [], ...data };
    this.payments.push(row);
    return row;
  };
  createAllocations = async (_tx: unknown, rows: any[]) => {
    this.allocations.push(...rows);
    for (const r of rows) this.payments.find((p) => p.id === r.paymentId).allocations.push(r);
  };
  listPayments = async (f: any) => this.payments.filter((p) => !f.vendorId || p.vendorId === f.vendorId);
  billNumbers = async (ids: string[]) => this.bills.filter((b) => ids.includes(b.id)).map((b) => ({ id: b.id, number: b.number }));
  createDrawerMovement = async (_tx: unknown, data: any) => void this.movements.push(data);
}

const config: any = { get: async () => ({ defaultPaymentTermsDays: 30 }) };
const setup: any = { ensureChart: async () => undefined };

function build(opts: { hooks?: Partial<AccountingHooks> } = {}) {
  const ledger = new FakeLedger();
  const repo = new FakeRepo(ledger);
  const svc = new PayablesService(repo as any, ledger as any, config, setup, opts.hooks as any);
  return { svc, repo, ledger };
}

/** A GRN-style bill (as A-B's onGrnPosted creates it) with its BILL journal. */
async function grnBill(repo: FakeRepo, ledger: FakeLedger, over: Record<string, any> = {}) {
  const bill = await repo.createBill(null, {
    tenantId: 't1', outletId: 'o1', number: 'BILL-0042', vendorId: 'v1', grnId: 'g1', vendorInvoiceNo: 'INV-77',
    billDate: dateOnly('2026-11-20'), dueDate: dateOnly('2026-12-05'), taxableValue: D(11800), gstAmount: D(0), total: D(11800),
    status: 'OPEN', ...over,
  });
  await ledger.post(null, {
    tenantId: 't1', outletId: 'o1', date: bill.billDate, source: 'BILL', sourceId: bill.id, narration: 'GRN',
    lines: [
      { accountKey: 'INVENTORY_LIQUOR', debit: D(8000) },
      { accountKey: 'INVENTORY_OTHER', debit: D(3800) },
      { accountKey: 'AP', credit: D(11800), partyType: 'VENDOR', partyId: 'v1' },
    ],
  });
  return bill;
}

describe('PayablesService.createManual', () => {
  it('posts Dr expense + GST input (CGST/SGST) / Cr AP and numbers the bill from the vendor terms', async () => {
    const { svc, repo, ledger } = build();
    const res: any = await svc.createManual(
      { vendorId: 'v1', billDate: '2026-12-01', taxableValue: 10000, gstAmount: 1801, accountId: 'acc:EXP_REPAIRS', vendorInvoiceNo: 'R-1' },
      auth,
    );
    expect(res.number).toBe('BILL-0001');
    expect(res.dueDate).toBe('2026-12-16'); // 15 days
    expect(res.total).toBe('11801.00');
    expect(res.outstanding).toBe('11801.00');
    const e = ledger.entries[0];
    expect(e.source).toBe('BILL');
    expect(e.sourceId).toBe(repo.bills[0].id);
    expect(e.lines.map((l) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2)])).toEqual([
      ['acc:EXP_REPAIRS', '10000.00', '0.00'],
      ['acc:GST_INPUT_CGST', '900.50', '0.00'],
      ['acc:GST_INPUT_SGST', '900.50', '0.00'],
      ['acc:AP', '0.00', '11801.00'],
    ]);
    expect(e.lines[3].partyId).toBe('v1');
  });

  it('puts all GST in IGST for an inter-state bill and honours an explicit due date', async () => {
    const { svc, ledger } = build();
    const res: any = await svc.createManual(
      { vendorId: 'v2', billDate: '2026-12-01', dueDate: '2026-12-10', taxableValue: 1000, gstAmount: 180, accountId: 'acc:EXP_REPAIRS', interState: true },
      auth,
    );
    expect(res.dueDate).toBe('2026-12-10');
    expect(ledger.entries[0].lines.find((l) => l.accountId === 'acc:GST_INPUT_IGST')?.debit.toFixed(2)).toBe('180.00');
  });

  it('refuses a group account, an unknown vendor, a duplicate invoice and a due date before the bill date', async () => {
    const { svc } = build();
    const base = { vendorId: 'v1', billDate: '2026-12-01', taxableValue: 100, gstAmount: 0, accountId: 'acc:EXP_REPAIRS' };
    expect((await codeOf(svc.createManual({ ...base, accountId: 'acc:6000' }, auth))).code).toBe('BILL_ACCOUNT_INVALID');
    expect((await codeOf(svc.createManual({ ...base, accountId: 'acc:AP' }, auth))).code).toBe('BILL_ACCOUNT_INVALID');
    expect((await codeOf(svc.createManual({ ...base, vendorId: 'nope' }, auth))).status).toBe(404);
    expect((await codeOf(svc.createManual({ ...base, dueDate: '2026-11-01' }, auth))).code).toBe('DUE_BEFORE_BILL');
    await svc.createManual({ ...base, vendorInvoiceNo: 'X1' }, auth);
    expect((await codeOf(svc.createManual({ ...base, vendorInvoiceNo: 'X1' }, auth))).code).toBe('DUPLICATE_INVOICE');
  });

  it('refuses a locked bill date before anything is written', async () => {
    const { svc, repo } = build({ hooks: { assertOpen: async () => { throw Object.assign(new Error('x'), { getStatus: () => 409, getResponse: () => ({ code: 'DAY_LOCKED' }) }); } } });
    const r = await codeOf(svc.createManual({ vendorId: 'v1', billDate: '2026-12-01', taxableValue: 100, gstAmount: 0, accountId: 'acc:EXP_REPAIRS' }, auth));
    expect(r.code).toBe('DAY_LOCKED');
    expect(repo.bills).toHaveLength(0);
  });
});

describe('PayablesService.update (edit re-post)', () => {
  it('enters GST from the paper invoice: reverses the GRN journal and re-posts under :v2 with the inventory split kept', async () => {
    const { svc, repo, ledger } = build();
    const bill = await grnBill(repo, ledger);
    const res: any = await svc.update(bill.id, { gstAmount: 2124 }, auth);

    expect(res.total).toBe('13924.00');
    expect(res.gstAmount).toBe('2124.00');
    expect(ledger.entries).toHaveLength(3); // original, reversal, new
    expect(ledger.entries[1].reversalOfId).toBe(ledger.entries[0].id);
    const fresh = ledger.entries[2];
    expect(fresh.sourceId).toBe(`${bill.id}:v2`);
    expect(fresh.lines.map((l) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2)])).toEqual([
      ['acc:INVENTORY_LIQUOR', '8000.00', '0.00'],
      ['acc:INVENTORY_OTHER', '3800.00', '0.00'],
      ['acc:GST_INPUT_CGST', '1062.00', '0.00'],
      ['acc:GST_INPUT_SGST', '1062.00', '0.00'],
      ['acc:AP', '0.00', '13924.00'],
    ]);
    // Net effect on the books: AP owes 13,924, inventory 11,800, GST input 2,124.
    expect(ledger.balance('AP').toFixed(2)).toBe('-13924.00');
    expect(ledger.balance('GST_INPUT_CGST').plus(ledger.balance('GST_INPUT_SGST')).toFixed(2)).toBe('2124.00');
  });

  it('scales a split inventory proportionally when the taxable value changes, and uses :v3 on the next edit', async () => {
    const { svc, repo, ledger } = build();
    const bill = await grnBill(repo, ledger);
    await svc.update(bill.id, { taxableValue: 11000 }, auth);
    const v2 = ledger.entries[2];
    expect(v2.sourceId).toBe(`${bill.id}:v2`);
    const debits = v2.lines.filter((l) => l.debit.gt(0)).map((l) => l.debit.toFixed(2));
    expect(debits).toEqual(['7457.63', '3542.37']); // 11000 * 8000/11800 and 11000 * 3800/11800, rounded
    await svc.update(bill.id, { taxableValue: 12000 }, auth);
    expect(ledger.live('BILL')).toHaveLength(1);
    expect(ledger.live('BILL')[0].sourceId).toBe(`${bill.id}:v3`);
  });

  it('does not re-post for a notes or invoice-number change', async () => {
    const { svc, repo, ledger } = build();
    const bill = await grnBill(repo, ledger);
    const res: any = await svc.update(bill.id, { notes: 'checked', vendorInvoiceNo: 'INV-78' }, auth);
    expect(res.notes).toBe('checked');
    expect(res.vendorInvoiceNo).toBe('INV-78');
    expect(ledger.entries).toHaveLength(1);
  });

  it('keeps the payment terms when only the bill date moves', async () => {
    const { svc, repo, ledger } = build();
    const bill = await grnBill(repo, ledger); // 20 Nov, due 5 Dec = 15 days
    const res: any = await svc.update(bill.id, { billDate: '2026-11-22' }, auth);
    expect(res.dueDate).toBe('2026-12-07');
    expect(ledger.entries[ledger.entries.length - 1].date.toISOString().slice(0, 10)).toBe('2026-11-22');
  });

  it('refuses a total below what is paid (BILL_BELOW_PAID), counting debit notes', async () => {
    const { svc, repo, ledger } = build();
    const bill = await grnBill(repo, ledger, { paid: D(10000), debitNotes: D(590), status: 'PARTLY_PAID' });
    const r = await codeOf(svc.update(bill.id, { taxableValue: 10500 }, auth)); // 10500 - 590 = 9910 < 10000
    expect(r.status).toBe(400);
    expect(r.code).toBe('BILL_BELOW_PAID');
    expect(r.details).toEqual({ paid: '10000.00', minimumTotal: '10590.00' });
    expect(ledger.entries).toHaveLength(1);
  });

  it('refuses DAY_LOCKED when the bill date is locked and leaves the bill and journals untouched', async () => {
    const { svc, repo, ledger } = build({
      hooks: { assertOpen: async (_o: string, d: Date) => { if (d.toISOString().slice(0, 10) === '2026-11-20') throw Object.assign(new Error('x'), { getStatus: () => 409, getResponse: () => ({ code: 'DAY_LOCKED' }) }); } },
    });
    const bill = await grnBill(repo, ledger);
    expect((await codeOf(svc.update(bill.id, { gstAmount: 100 }, auth))).code).toBe('DAY_LOCKED');
    expect(repo.bills[0].gstAmount.toFixed(2)).toBe('0.00');
    // A header-only edit is still allowed on a locked day.
    await svc.update(bill.id, { notes: 'ok' }, auth);
  });

  it('posts a fresh journal under the bare id when the bill never had one, and refuses a cancelled bill', async () => {
    const { svc, repo, ledger } = build();
    const bill = await repo.createBill(null, {
      tenantId: 't1', outletId: 'o1', number: 'BILL-0001', vendorId: 'v1', grnId: 'g9', billDate: dateOnly('2026-11-20'),
      dueDate: dateOnly('2026-12-05'), taxableValue: D(500), gstAmount: D(0), total: D(500), status: 'OPEN',
    });
    await svc.update(bill.id, { gstAmount: 90 }, auth);
    expect(ledger.entries).toHaveLength(1);
    expect(ledger.entries[0].sourceId).toBe(bill.id);
    expect(ledger.entries[0].lines[0].accountId).toBe('acc:INVENTORY_OTHER');
    repo.bills[0].status = 'CANCELLED';
    expect((await codeOf(svc.update(bill.id, { gstAmount: 10 }, auth))).code).toBe('BILL_CANCELLED');
  });
});

describe('PayablesService.createPayment', () => {
  async function threeBills(repo: FakeRepo) {
    // due dates: b2 oldest, then b1, then b3
    await repo.createBill(null, { number: 'BILL-1', vendorId: 'v1', outletId: 'o1', billDate: dateOnly('2026-10-01'), dueDate: dateOnly('2026-11-10'), taxableValue: D(5000), gstAmount: D(0), total: D(5000), status: 'OPEN' });
    await repo.createBill(null, { number: 'BILL-2', vendorId: 'v1', outletId: 'o1', billDate: dateOnly('2026-09-01'), dueDate: dateOnly('2026-10-01'), taxableValue: D(3000), gstAmount: D(0), total: D(3000), status: 'OPEN' });
    await repo.createBill(null, { number: 'BILL-3', vendorId: 'v1', outletId: 'o1', billDate: dateOnly('2026-11-20'), dueDate: dateOnly('2026-12-20'), taxableValue: D(4000), gstAmount: D(0), total: D(4000), status: 'OPEN' });
    await repo.createBill(null, { number: 'BILL-X', vendorId: 'v2', outletId: 'o1', billDate: dateOnly('2026-09-01'), dueDate: dateOnly('2026-10-01'), taxableValue: D(999), gstAmount: D(0), total: D(999), status: 'OPEN' });
  }
  const pay = (over: Record<string, any> = {}) => ({ vendorId: 'v1', date: '2026-12-01', amount: 6000, paidFrom: 'BANK' as const, mode: 'NEFT' as const, reference: 'UTR1', ...over });

  it('allocates oldest due first, marks bills paid / partly paid and posts Dr AP / Cr Bank', async () => {
    const { svc, repo, ledger } = build();
    await threeBills(repo);
    const res: any = await svc.createPayment(pay(), auth);

    expect(res.number).toBe('VP-0001');
    expect(res.allocations.map((a: any) => [a.billNumber, a.amount])).toEqual([['BILL-2', '3000.00'], ['BILL-1', '3000.00']]);
    expect(repo.bills.map((b) => [b.number, b.paid.toFixed(2), b.status])).toEqual([
      ['BILL-1', '3000.00', 'PARTLY_PAID'],
      ['BILL-2', '3000.00', 'PAID'],
      ['BILL-3', '0.00', 'OPEN'],
      ['BILL-X', '0.00', 'OPEN'],
    ]);
    const e = ledger.entries[0];
    expect(e.source).toBe('VENDOR_PAYMENT');
    expect(e.lines.map((l) => [l.accountId, l.debit.toFixed(2), l.credit.toFixed(2)])).toEqual([
      ['acc:AP', '6000.00', '0.00'],
      ['acc:BANK', '0.00', '6000.00'],
    ]);
    expect(e.lines[0].partyId).toBe('v1');
    expect(repo.movements).toHaveLength(0);
    expect(repo.locks).toEqual([['vendor:v1']]);
  });

  it('applies explicit allocations first and the rest oldest first', async () => {
    const { svc, repo } = build();
    await threeBills(repo);
    const b3 = repo.bills[2].id;
    const res: any = await svc.createPayment(pay({ amount: 5000, allocations: [{ billId: b3, amount: 4000 }] }), auth);
    expect(res.allocations.map((a: any) => [a.billNumber, a.amount])).toEqual([['BILL-3', '4000.00'], ['BILL-2', '1000.00']]);
  });

  it('refuses an overpayment and an allocation to another vendor bill, writing nothing', async () => {
    const { svc, repo, ledger } = build();
    await threeBills(repo);
    const over = await codeOf(svc.createPayment(pay({ amount: 12001 }), auth)); // owes 12,000
    expect(over.status).toBe(400);
    expect(over.code).toBe('OVERPAYMENT');
    const other = await codeOf(svc.createPayment(pay({ amount: 100, allocations: [{ billId: repo.bills[3].id, amount: 100 }] }), auth));
    expect(other.code).toBe('ALLOCATION_INVALID');
    expect(repo.payments).toHaveLength(0);
    expect(ledger.entries).toHaveLength(0);
    // paying exactly what is owed is fine
    await svc.createPayment(pay({ amount: 12000 }), auth);
    expect(repo.bills.slice(0, 3).every((b) => b.status === 'PAID')).toBe(true);
  });

  it('a cash payment from the drawer also records a PAID_OUT movement without a second journal', async () => {
    const { svc, repo, ledger } = build();
    await threeBills(repo);
    await svc.createPayment(pay({ amount: 1000, paidFrom: 'CASH', mode: 'CASH', reference: undefined }), auth);
    expect(repo.movements).toHaveLength(1);
    expect(repo.movements[0]).toMatchObject({ type: 'PAID_OUT', counterKey: 'AP', refType: 'VENDOR_PAYMENT', outletId: 'o1' });
    expect((repo.movements[0].amount as Prisma.Decimal).toFixed(2)).toBe('1000.00');
    expect(ledger.entries).toHaveLength(1);
  });

  it('refuses a locked payment date (DAY_LOCKED from the ledger rolls the whole payment back in the real transaction)', async () => {
    const { svc, repo, ledger } = build();
    await threeBills(repo);
    ledger.lockedDates.add('2026-12-01');
    expect((await codeOf(svc.createPayment(pay(), auth))).code).toBe('DAY_LOCKED');
  });
});

describe('exit test steps 2 and 3: GRN-0101 bill, debit note, part payment, ageing', () => {
  it('BILL-0042 of 13,924 less a 590 debit note owes 13,334; a 10,000 NEFT leaves 3,334 PARTLY_PAID, in the ageing', async () => {
    const { svc, repo, ledger } = build();
    const bill = await grnBill(repo, ledger, {
      dueDate: dateOnly('2026-12-05'), taxableValue: D(11800), gstAmount: D(2124), total: D(13924), debitNotes: D(590),
    });
    const listed: any = await svc.list({}, auth);
    expect(listed.data[0].outstanding).toBe('13334.00');

    const res: any = await svc.createPayment({ vendorId: 'v1', date: '2026-11-25', amount: 10000, paidFrom: 'BANK', mode: 'NEFT', reference: 'NEFT123' }, auth);
    expect(res.allocations).toEqual([{ billId: bill.id, billNumber: 'BILL-0042', amount: '10000.00' }]);

    const detail: any = await svc.detail(bill.id, auth);
    expect(detail.status).toBe('PARTLY_PAID');
    expect(detail.outstanding).toBe('3334.00');
    expect(detail.allocations).toHaveLength(1);

    const ageing: any = await svc.ageing({ asOf: '2026-11-30' }, auth); // not yet due: current bucket
    expect(ageing.vendors).toHaveLength(1);
    expect(ageing.vendors[0]).toMatchObject({ vendorName: 'Sunrise Traders', current: '3334.00', d1_30: '0.00', total: '3334.00' });
    const late: any = await svc.ageing({ asOf: '2026-12-20' }, auth); // 15 days past due
    expect(late.totals).toMatchObject({ current: '0.00', d1_30: '3334.00', total: '3334.00' });
  });
});

describe('PayablesService.list / ageing', () => {
  it('filters by status, vendor and due date and returns the ageing of the open bills listed', async () => {
    const { svc, repo } = build();
    const mk = (n: string, vendorId: string, due: string, total: number, status = 'OPEN', paid = 0) =>
      repo.createBill(null, { number: n, vendorId, outletId: 'o1', billDate: dateOnly('2026-09-01'), dueDate: dateOnly(due), taxableValue: D(total), gstAmount: D(0), total: D(total), paid: D(paid), status });
    await mk('B1', 'v1', '2026-11-25', 1000); // 5 days late on 30 Nov (d1_30)
    await mk('B2', 'v1', '2026-09-15', 2000); // 76 days late (d61_90)
    await mk('B3', 'v2', '2026-12-30', 500); // current
    await mk('B4', 'v2', '2026-09-01', 800, 'PAID', 800);
    const today = '2026-11-30';
    const all: any = await svc.ageing({ asOf: today }, auth);
    expect(all.totals).toMatchObject({ current: '500.00', d1_30: '1000.00', d31_60: '0.00', d61_90: '2000.00', d90p: '0.00', total: '3500.00' });
    expect(all.vendors.map((v: any) => [v.vendorName, v.total])).toEqual([['Metro Spirits', '500.00'], ['Sunrise Traders', '3000.00']]);

    expect((await svc.list({ status: 'PAID' }, auth)).data.map((b) => b.number)).toEqual(['B4']);
    expect((await svc.list({ vendorId: 'v1' }, auth)).data.map((b) => b.number)).toEqual(['B1', 'B2']);
    expect((await svc.list({ dueBefore: '2026-11-30' }, auth)).data.map((b) => b.number)).toEqual(['B1', 'B2', 'B4']);
  });
});
