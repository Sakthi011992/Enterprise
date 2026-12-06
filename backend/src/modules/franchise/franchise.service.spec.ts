import { codeOf, lineOf } from '../accounting/accounting-test-kit';
import { build, companyAuth, franchiseAuth, MAIN, POL, ROOF, TENANT } from './franchise-test-kit';

const detailsOf = (p: Promise<unknown>) => p.then(() => null, (e) => (e as any).getResponse().details);

describe('royalty statement (exit test 5)', () => {
  it('previews November: net sales 12,40,000 -> 74,400 + 24,800, GST 8,928 + 8,928, total 1,17,056', async () => {
    const { svc, repo } = build();
    repo.lockNovember();
    const p = await svc.preview(companyAuth, { outletId: POL, month: '2026-11' });
    expect(p).toMatchObject({
      outletId: POL,
      month: '2026-11',
      periodStart: '2026-11-01',
      periodEnd: '2026-11-30',
      netSales: '1240000.00',
      royaltyPercent: '6.00',
      royaltyAmount: '74400.00',
      marketingPercent: '2.00',
      marketingAmount: '24800.00',
      gstPercent: '18.00',
      cgst: '8928.00',
      sgst: '8928.00',
      igst: '0.00',
      total: '117056.00',
      unlockedDays: [],
    });
  });

  it('lists the unlocked days in the preview and counts only locked closes', async () => {
    const { svc, repo } = build();
    repo.lockNovember(POL, ['2026-11-29', '2026-11-30']);
    const p = await svc.preview(companyAuth, { outletId: POL, month: '2026-11' });
    expect(p.unlockedDays).toEqual(['2026-11-29', '2026-11-30']);
    expect(p.netSales).toBe('1158000.00'); // 12,40,000 - 2 x 41,000
  });

  it('starts the period at the agreement start date', async () => {
    const { svc, repo } = build();
    repo.outlets[1].franchise.startDate = new Date('2026-11-15T00:00:00Z');
    repo.lockNovember();
    const p = await svc.preview(companyAuth, { outletId: POL, month: '2026-11' });
    expect(p.periodStart).toBe('2026-11-15');
    expect(p.unlockedDays).toEqual([]);
    expect(await codeOf(svc.preview(companyAuth, { outletId: POL, month: '2026-10' }))).toBe('MONTH_BEFORE_AGREEMENT');
  });

  it('uses IGST when the franchisee is in another state', async () => {
    const { svc, repo } = build();
    repo.outlets[1].stateCode = '29';
    repo.lockNovember();
    const p = await svc.preview(companyAuth, { outletId: POL, month: '2026-11' });
    expect(p).toMatchObject({ cgst: '0.00', sgst: '0.00', igst: '17856.00', total: '117056.00' });
  });

  it('refuses a company outlet', async () => {
    const { svc } = build();
    expect(await codeOf(svc.preview(companyAuth, { outletId: MAIN, month: '2026-11' }))).toBe('OUTLET_SCOPE'); // not a franchise outlet in scope
  });

  it('creates a DRAFT with FRS-0001 and refuses a second live statement (STATEMENT_EXISTS)', async () => {
    const { svc, repo } = build();
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    expect(st).toMatchObject({ number: 'FRS-0001', status: 'DRAFT', total: '117056.00', due: '117056.00', amountPaid: '0.00' });
    expect(await codeOf(svc.create(companyAuth, { outletId: POL, month: '2026-11' }))).toBe('STATEMENT_EXISTS');
  });

  it('refuses to issue with DAYS_NOT_CLOSED (with the dates), then issues once they are locked and posts both journals', async () => {
    const { svc, repo, acct } = build();
    repo.lockNovember(POL, ['2026-11-30']);
    const draft = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    expect(await detailsOf(svc.issue(companyAuth, draft.id))).toEqual({ dates: ['2026-11-30'] });
    expect(await codeOf(svc.issue(companyAuth, draft.id))).toBe('DAYS_NOT_CLOSED');
    expect(acct.entries).toHaveLength(0);

    repo.closes.push({ outletId: POL, businessDate: new Date('2026-11-30T00:00:00Z'), totals: { gross: '42000.00', discounts: '1000.00' }, lockedAt: new Date() });
    const issued = await svc.issue(companyAuth, draft.id);
    expect(issued).toMatchObject({ status: 'ISSUED', netSales: '1240000.00', total: '117056.00' });
    expect(issued.issuedAt).not.toBeNull();

    // Franchisor: Dr Franchise receivable 1,17,056 / Cr Royalty income 74,400 / Cr Marketing fee income 24,800 / Cr GST output 8,928 + 8,928.
    const head = acct.entries.find((e) => e.source === 'ROYALTY' && e.sourceId === draft.id);
    expect(head.outletId).toBeNull();
    expect(lineOf(acct, head, 'FRANCHISE_RECEIVABLE')).toEqual({ debit: '117056.00', credit: '0.00' });
    expect(lineOf(acct, head, 'ROYALTY_INCOME')).toEqual({ debit: '0.00', credit: '74400.00' });
    expect(lineOf(acct, head, 'MARKETING_FEE_INCOME')).toEqual({ debit: '0.00', credit: '24800.00' });
    expect(lineOf(acct, head, 'GST_OUTPUT_CGST')).toEqual({ debit: '0.00', credit: '8928.00' });
    expect(lineOf(acct, head, 'GST_OUTPUT_SGST')).toEqual({ debit: '0.00', credit: '8928.00' });
    expect(lineOf(acct, head, 'GST_OUTPUT_IGST')).toBeNull();

    // Franchisee (POL book): Dr Royalty & franchise fees 99,200 / Dr GST input 8,928 + 8,928 / Cr Franchisor payable 1,17,056.
    const mirror = acct.entries.find((e) => e.source === 'ROYALTY' && e.sourceId === `${draft.id}:mirror`);
    expect(mirror.outletId).toBe(POL);
    expect(lineOf(acct, mirror, 'EXP_ROYALTY')).toEqual({ debit: '99200.00', credit: '0.00' });
    expect(lineOf(acct, mirror, 'GST_INPUT_CGST')).toEqual({ debit: '8928.00', credit: '0.00' });
    expect(lineOf(acct, mirror, 'GST_INPUT_SGST')).toEqual({ debit: '8928.00', credit: '0.00' });
    expect(lineOf(acct, mirror, 'FRANCHISOR_PAYABLE')).toEqual({ debit: '0.00', credit: '117056.00' });
  });

  it('only a draft can be issued', async () => {
    const { svc, repo } = build();
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    await svc.issue(companyAuth, st.id);
    expect(await codeOf(svc.issue(companyAuth, st.id))).toBe('STATEMENT_NOT_DRAFT');
  });

  it('moves the postings to the next open date when today is locked', async () => {
    const { svc, repo, acct } = build();
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    const today = new Date(Date.now() + 5.5 * 3_600_000 - 5 * 3_600_000).toISOString().slice(0, 10);
    acct.lock(MAIN, today); // any locked outlet blocks a journal without an outlet
    await svc.issue(companyAuth, st.id);
    const head = acct.entries.find((e) => e.sourceId === st.id);
    expect(head.date.toISOString().slice(0, 10)).toBe(new Date(Date.parse(`${today}T00:00:00Z`) + 86_400_000).toISOString().slice(0, 10));
  });
});

describe('void', () => {
  it('reverses both journals, marks VOID, frees the month for a new statement', async () => {
    const { svc, repo, acct } = build();
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    await svc.issue(companyAuth, st.id);

    const v = await svc.voidStatement(companyAuth, st.id, 'wrong sales');
    expect(v.status).toBe('VOID');
    expect(v.month).toBe('2026-11#void-1');
    const reversals = acct.entries.filter((e) => e.reversalOfId);
    expect(reversals).toHaveLength(2);
    expect(lineOf(acct, reversals[0], 'FRANCHISE_RECEIVABLE')).toEqual({ debit: '0.00', credit: '117056.00' });

    const again = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    expect(again.number).toBe('FRS-0002');
    await svc.issue(companyAuth, again.id); // posts afresh after the reversal
    expect(acct.entries.filter((e) => e.source === 'ROYALTY' && !e.reversalOfId && e.sourceId?.startsWith('st-2'))).toHaveLength(2);
  });

  it('refuses a draft, a void one, and one with receipts', async () => {
    const { svc, repo } = build();
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    expect(await codeOf(svc.voidStatement(companyAuth, st.id))).toBe('STATEMENT_NOT_ISSUED');
    await svc.issue(companyAuth, st.id);
    await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '1000', method: 'BANK' } as any);
    expect(await codeOf(svc.voidStatement(companyAuth, st.id))).toBe('STATEMENT_HAS_RECEIPTS');
  });
});

describe('receipts', () => {
  async function issued() {
    const ctx = build();
    ctx.repo.lockNovember();
    const st = await ctx.svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    await ctx.svc.issue(companyAuth, st.id);
    return { ...ctx, st };
  }

  it('a receipt of 1,17,056 by bank pays the statement and posts both journals', async () => {
    const { svc, acct, st } = await issued();
    const r = await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '117056.00', method: 'BANK', reference: 'UTR123' } as any);
    expect(r).toMatchObject({ amount: '117056.00', method: 'BANK', statementStatus: 'PAID', reference: 'UTR123' });
    expect((await svc.get(companyAuth, st.id))).toMatchObject({ status: 'PAID', amountPaid: '117056.00', due: '0.00' });

    const head = acct.entries.find((e) => e.source === 'FRANCHISE_RECEIPT' && e.sourceId === r.id);
    expect(head.outletId).toBeNull();
    expect(lineOf(acct, head, 'BANK')).toEqual({ debit: '117056.00', credit: '0.00' });
    expect(lineOf(acct, head, 'FRANCHISE_RECEIVABLE')).toEqual({ debit: '0.00', credit: '117056.00' });
    const mirror = acct.entries.find((e) => e.source === 'FRANCHISE_RECEIPT' && e.sourceId === `${r.id}:mirror`);
    expect(mirror.outletId).toBe(POL);
    expect(lineOf(acct, mirror, 'FRANCHISOR_PAYABLE')).toEqual({ debit: '117056.00', credit: '0.00' });
    expect(lineOf(acct, mirror, 'BANK')).toEqual({ debit: '0.00', credit: '117056.00' });
  });

  it('cash goes to Cash, UPI to Bank', async () => {
    const { svc, acct, st } = await issued();
    const cash = await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '1000', method: 'CASH' } as any);
    const upi = await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '2000', method: 'UPI' } as any);
    expect(lineOf(acct, acct.entries.find((e) => e.sourceId === cash.id), 'CASH')).toEqual({ debit: '1000.00', credit: '0.00' });
    expect(lineOf(acct, acct.entries.find((e) => e.sourceId === upi.id), 'BANK')).toEqual({ debit: '2000.00', credit: '0.00' });
  });

  it('refuses more than is due with AMOUNT_OVER_DUE and keeps the statement ISSUED while part-paid', async () => {
    const { svc, st, acct } = await issued();
    const before = acct.entries.length;
    expect(await codeOf(svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '117056.01', method: 'BANK' } as any))).toBe('AMOUNT_OVER_DUE');
    expect(acct.entries.length).toBe(before);

    const part = await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '100000', method: 'BANK' } as any);
    expect(part.statementStatus).toBe('ISSUED');
    expect(await svc.get(companyAuth, st.id)).toMatchObject({ status: 'ISSUED', due: '17056.00' });
    expect(await codeOf(svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-02', amount: '17056.01', method: 'BANK' } as any))).toBe('AMOUNT_OVER_DUE');
    const rest = await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-03', amount: '17056', method: 'BANK' } as any);
    expect(rest.statementStatus).toBe('PAID');
    expect(await codeOf(svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-03', amount: '1', method: 'BANK' } as any))).toBe('AMOUNT_OVER_DUE');
  });

  it('refuses a draft statement, a statement of another outlet, and both targets at once', async () => {
    const ctx = build();
    ctx.repo.lockNovember();
    const draft = await ctx.svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    const pay = (extra: object) => ctx.svc.createReceipt(companyAuth, { outletId: POL, date: '2026-12-02', amount: '10', method: 'BANK', ...extra } as any);
    expect(await codeOf(pay({ statementId: draft.id }))).toBe('STATEMENT_NOT_ISSUED');
    expect(await codeOf(pay({ statementId: 'nope' }))).toBe('STATEMENT_NOT_FOUND');
    expect(await codeOf(pay({ statementId: draft.id, indentId: 'i1' }))).toBe('RECEIPT_TARGET_AMBIGUOUS');
  });

  it('pays a supply invoice, refuses overpaying it, and accepts money on account', async () => {
    const { svc, repo } = await issued();
    repo.indents.push({ id: 'i1', toOutletId: POL, supplyInvoiceNo: 'SUP-0001', receivedAt: new Date('2026-11-20T08:00:00Z'), total: new (require('@prisma/client').Prisma.Decimal)('4158') });
    expect(await codeOf(svc.createReceipt(companyAuth, { outletId: POL, indentId: 'i1', date: '2026-12-02', amount: '5000', method: 'BANK' } as any))).toBe('AMOUNT_OVER_DUE');
    await svc.createReceipt(companyAuth, { outletId: POL, indentId: 'i1', date: '2026-12-02', amount: '158', method: 'BANK' } as any);
    expect(await codeOf(svc.createReceipt(companyAuth, { outletId: POL, indentId: 'i1', date: '2026-12-02', amount: '4001', method: 'BANK' } as any))).toBe('AMOUNT_OVER_DUE');
    expect(await codeOf(svc.createReceipt(companyAuth, { outletId: POL, indentId: 'i2', date: '2026-12-02', amount: '1', method: 'BANK' } as any))).toBe('SUPPLY_INVOICE_NOT_FOUND');
    const onAccount = await svc.createReceipt(companyAuth, { outletId: POL, date: '2026-12-02', amount: '500', method: 'CASH' } as any);
    expect(onAccount.statementId).toBeNull();
    expect(onAccount.statementStatus).toBeNull();
  });
});

describe('statement of account', () => {
  it('lists supply invoices, statements and receipts with a running balance; SUP-0001 stays open', async () => {
    const { svc, repo } = build();
    const { Prisma } = require('@prisma/client');
    repo.indents.push({ id: 'i1', toOutletId: POL, supplyInvoiceNo: 'SUP-0001', receivedAt: new Date('2026-11-20T08:00:00Z'), total: new Prisma.Decimal('4158') });
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    await svc.issue(companyAuth, st.id);
    await svc.createReceipt(companyAuth, { outletId: POL, statementId: st.id, date: '2026-12-10', amount: '117056', method: 'BANK', reference: 'UTR1' } as any);

    const acc = await svc.account(companyAuth, POL);
    expect(acc.rows.map((r) => [r.kind, r.number, r.debit, r.credit, r.balance])).toEqual([
      ['SUPPLY', 'SUP-0001', '4158.00', '0.00', '4158.00'],
      ['STATEMENT', 'FRS-0001', '117056.00', '0.00', '121214.00'],
      ['RECEIPT', 'UTR1', '0.00', '117056.00', '4158.00'],
    ]);
    expect(acc.balance).toBe('4158.00');
    expect(acc.openItems).toEqual([expect.objectContaining({ kind: 'SUPPLY', number: 'SUP-0001', due: '4158.00' })]);
  });

  it('needs an outlet for a company session with several franchises, and returns an empty balance for none', async () => {
    const { svc, repo } = build();
    expect((await svc.account(companyAuth, POL)).balance).toBe('0.00');
    repo.outlets.push({ ...repo.outlets[1], id: 'pol2', name: 'Other franchise' });
    const ctx = build([MAIN, POL]);
    ctx.repo.outlets.push({ ...ctx.repo.outlets[1], id: 'pol2', name: 'Other franchise' });
    expect(await codeOf(ctx.svc.account(companyAuth))).toBe('OUTLET_SCOPE'); // pol2 not in this user's scope, only POL: one visible outlet
  });
});

describe('scope', () => {
  it('a franchise session sees only its own outlet: list, detail, account', async () => {
    const { svc, repo } = build([POL]);
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    const list = await svc.list(franchiseAuth, {});
    expect(list.data.map((s) => s.id)).toEqual([st.id]);
    expect((await svc.get(franchiseAuth, st.id)).id).toBe(st.id);
    expect((await svc.account(franchiseAuth)).outletId).toBe(POL);
  });

  it('a franchise session asking for another outlet gets OUTLET_SCOPE', async () => {
    const { svc, repo } = build([POL]);
    repo.outlets.push({ ...repo.outlets[1], id: 'pol2', name: 'Other franchise' });
    expect(await codeOf(svc.list(franchiseAuth, { outletId: 'pol2' }))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.account(franchiseAuth, 'pol2'))).toBe('OUTLET_SCOPE');
  });

  it("a company session cannot reach an outlet outside its scope", async () => {
    const { svc } = build([MAIN]);
    expect(await codeOf(svc.preview(companyAuth, { outletId: POL, month: '2026-11' }))).toBe('OUTLET_SCOPE');
    expect(await codeOf(svc.list(companyAuth, { outletId: POL }))).toBe('OUTLET_SCOPE');
    expect((await svc.list(companyAuth, {})).data).toEqual([]);
  });
});

describe('pdf', () => {
  it('renders the statement with the franchisee legal name and GSTIN', async () => {
    const { svc, repo, pdf } = build();
    repo.lockNovember();
    const st = await svc.create(companyAuth, { outletId: POL, month: '2026-11' });
    const file = await svc.statementPdf(companyAuth, st.id);
    expect(file).toMatchObject({ filename: 'FRS-0001.pdf', contentType: 'application/pdf' });
    expect(pdf.render).toHaveBeenCalledWith(expect.objectContaining({ franchisee: 'Green Valley Hospitality LLP', gstin: '33AAAAA0000A1Z5', franchisor: 'Pubstack Hospitality', total: '117056.00', showCgst: true, showIgst: false }));
  });
});

// keep the tenant id import used by the kit documented here
void TENANT;
void ROOF;
