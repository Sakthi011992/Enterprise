import { codeOf, FakeAccountingRepo, OUTLET, setupMock, TENANT } from './accounting-test-kit';
import { buildTree, ChartService } from './chart.service';
import { isJournalNumberClash, JournalsService } from './journals.service';
import { LedgerService } from './ledger.service';
import { AccountingReportsService } from './reports.service';

const tx = {} as any;
const auth = { tenantId: TENANT, userId: 'u1' };

function setup() {
  const repo = new FakeAccountingRepo();
  const ledger = new LedgerService(repo as any, setupMock);
  return {
    repo,
    ledger,
    chart: new ChartService(repo as any, setupMock),
    journals: new JournalsService(repo as any, ledger),
    reports: new AccountingReportsService(repo as any, setupMock),
  };
}

const sale = (ledger: LedgerService, date: string, amount: number, sourceId?: string) =>
  ledger.post(tx, {
    tenantId: TENANT, outletId: OUTLET, date, source: sourceId ? 'DAY_CLOSE' : 'MANUAL', sourceId, narration: `sale ${date}`,
    lines: [{ accountKey: 'CASH', debit: amount }, { accountKey: 'SALES_FOOD', credit: amount }],
  });

describe('manual journals', () => {
  it('creates a balanced MANUAL journal and shows lines with account names', async () => {
    const { journals } = setup();
    const j = await journals.create(
      { date: '2026-11-20', narration: ' Owner capital ', lines: [{ accountId: 'a-1030', debit: '5000' }, { accountId: 'a-3000', credit: '5000.00' }] } as any,
      auth,
    );
    expect(j.number).toBe('JV-000001');
    expect(j.source).toBe('MANUAL');
    expect(j.narration).toBe('Owner capital');
    expect(j.total).toBe('5000.00');
    expect(j.lines.map((l) => l.accountCode)).toEqual(['1030', '3000']);
  });

  it('refuses unbalanced and locked-day journals', async () => {
    const { journals, repo } = setup();
    const dto = (credit: string) => ({ date: '2026-11-20', narration: 'x', outletId: OUTLET, lines: [{ accountId: 'a-1030', debit: '10' }, { accountId: 'a-3000', credit }] }) as any;
    expect(await codeOf(journals.create(dto('9'), auth))).toBe('JOURNAL_UNBALANCED');
    repo.lock(OUTLET, '2026-11-20');
    expect(await codeOf(journals.create(dto('10'), auth))).toBe('DAY_LOCKED');
  });

  it('reverses only MANUAL and OPENING journals from the API', async () => {
    const { journals, ledger } = setup();
    const m = await journals.create({ date: '2026-11-20', narration: 'x', lines: [{ accountId: 'a-1030', debit: '10' }, { accountId: 'a-3000', credit: '10' }] } as any, auth);
    const r = await journals.reverse(m.id, { reason: 'typo' }, auth);
    expect(r.reversalOfId).toBe(m.id);
    expect((await journals.get(m.id, auth)).reversed).toBe(true);
    expect(await codeOf(journals.reverse(m.id, { reason: 'again' }, auth))).toBe('ALREADY_REVERSED');
    const dc = await sale(ledger, '2026-11-20', 10, 'dc1');
    expect(await codeOf(journals.reverse(dc.id, { reason: 'x' }, auth))).toBe('JOURNAL_NOT_REVERSIBLE');
    expect(await codeOf(journals.reverse('nope', { reason: 'x' }, auth))).toBe('JOURNAL_NOT_FOUND');
  });

  it('lists with filters and paging', async () => {
    const { journals, ledger } = setup();
    await sale(ledger, '2026-11-18', 1);
    await sale(ledger, '2026-11-19', 2, 'dc2');
    await sale(ledger, '2026-11-20', 3);
    const all = await journals.list({ page: 1, limit: 2 } as any, auth);
    expect(all.meta.total).toBe(3);
    expect(all.data.map((j) => j.date)).toEqual(['2026-11-20', '2026-11-19']);
    expect((await journals.list({ page: 1, limit: 20, source: 'DAY_CLOSE' } as any, auth)).data).toHaveLength(1);
    expect((await journals.list({ page: 1, limit: 20, from: '2026-11-19', to: '2026-11-19' } as any, auth)).data).toHaveLength(1);
  });

  it('detects a journal-number unique clash for the retry', () => {
    expect(isJournalNumberClash({ code: 'P2002', meta: { target: ['tenantId', 'number'] } })).toBe(true);
    expect(isJournalNumberClash({ code: 'P2002', meta: { target: ['tenantId', 'source', 'sourceId'] } })).toBe(false);
    expect(isJournalNumberClash(new Error('x'))).toBe(false);
  });
});

describe('opening balances', () => {
  const dto = {
    date: '2026-04-01',
    lines: [{ accountId: 'a-1030', debit: '50000' }, { accountId: 'a-1010', debit: '5000' }, { accountId: 'a-2010', credit: '15000', partyType: 'VENDOR', partyId: 'v1' }],
  } as any;

  it('posts one OPENING journal, plugging the difference into Opening balances (3010)', async () => {
    const { journals } = setup();
    const j = await journals.openingBalances(dto, auth);
    expect(j.source).toBe('OPENING');
    expect(j.total).toBe('55000.00');
    const plug = j.lines.find((l) => l.accountCode === '3010')!;
    expect(plug.credit).toBe('40000.00');
  });

  it('is allowed once (OPENING_EXISTS) until that journal is reversed', async () => {
    const { journals } = setup();
    const j = await journals.openingBalances(dto, auth);
    expect(await codeOf(journals.openingBalances(dto, auth))).toBe('OPENING_EXISTS');
    await journals.reverse(j.id, { reason: 'redo' }, auth);
    expect(await codeOf(journals.openingBalances(dto, auth))).toBeNull();
  });

  it('needs a real balance and refuses a two-sided line', async () => {
    const { journals } = setup();
    expect(await codeOf(journals.openingBalances({ date: '2026-04-01', lines: [{ accountId: 'a-1030', debit: '0' }] } as any, auth))).toBe('VALIDATION_FAILED');
    expect(await codeOf(journals.openingBalances({ date: '2026-04-01', lines: [{ accountId: 'a-1030', debit: '1', credit: '1' }] } as any, auth))).toBe('JOURNAL_UNBALANCED');
  });
});

describe('P&L and trial balance from posted data', () => {
  async function books() {
    const s = setup();
    await sale(s.ledger, '2026-11-19', 500); // previous period
    await sale(s.ledger, '2026-11-20', 1000);
    await s.ledger.post(tx, { tenantId: TENANT, outletId: OUTLET, date: '2026-11-20', source: 'COGS', sourceId: 'dc', narration: 'cogs', lines: [{ accountKey: 'COGS_OTHER', debit: 400 }, { accountKey: 'INVENTORY_OTHER', credit: 400 }] });
    await s.ledger.post(tx, { tenantId: TENANT, outletId: OUTLET, date: '2026-11-20', source: 'MANUAL', narration: 'electricity', lines: [{ accountKey: 'EXP_UTILITIES', debit: 100 }, { accountKey: 'BANK', credit: 100 }] });
    return s;
  }

  it('P&L: income, COGS, gross margin, expenses, net, and the previous period', async () => {
    const { reports } = await books();
    const pl = await reports.pl({ from: '2026-11-20', to: '2026-11-20' }, auth);
    expect(pl.totalIncome).toBe('1000.00');
    expect(pl.totalCogs).toBe('400.00');
    expect(pl.grossProfit).toBe('600.00');
    expect(pl.grossMarginPct).toBe(60);
    expect(pl.totalExpenses).toBe('100.00');
    expect(pl.netProfit).toBe('500.00');
    expect(pl.income[0]).toMatchObject({ code: '4100', amount: '1000.00' });
    expect(pl.previous).toMatchObject({ from: '2026-11-19', to: '2026-11-19', totalIncome: '500.00', netProfit: '500.00' });
    expect(pl.comparison.totalIncomePct).toBe(100);
    expect(pl.comparison.netProfitPct).toBe(0);
  });

  it('P&L over a longer span compares with the equally long period before it, and rejects reversed dates', async () => {
    const { reports } = await books();
    const pl = await reports.pl({ from: '2026-11-19', to: '2026-11-20' }, auth);
    expect(pl.totalIncome).toBe('1500.00');
    expect(pl.previous).toMatchObject({ from: '2026-11-17', to: '2026-11-18', totalIncome: '0.00' });
    expect(pl.comparison.totalIncomePct).toBeNull();
    expect(await codeOf(reports.pl({ from: '2026-11-21', to: '2026-11-20' }, auth))).toBe('VALIDATION_FAILED');
  });

  it('trial balance balances and respects asOf and the outlet filter', async () => {
    const { reports } = await books();
    const tb = await reports.trialBalance({ asOf: '2026-11-30' }, auth);
    expect(tb.balanced).toBe(true);
    expect(tb.totalDebit).toBe(tb.totalCredit);
    expect(tb.totalDebit).toBe('2000.00'); // cash 1,500 + cogs 400 + utilities 100
    const early = await reports.trialBalance({ asOf: '2026-11-19' }, auth);
    expect(early.totalDebit).toBe('500.00');
    expect((await reports.trialBalance({ asOf: '2026-11-30', outletId: 'other' }, auth)).rows).toEqual([]);
  });
});

describe('ledger by account', () => {
  it('shows a running balance with the opening balance carried in, and a party filter', async () => {
    const { reports, ledger } = setup();
    const ap = (date: string, amount: number, side: 'credit' | 'debit', vendor: string, sourceId: string) =>
      ledger.post(tx, {
        tenantId: TENANT, outletId: OUTLET, date, source: 'BILL', sourceId, narration: 'b',
        lines: [
          { accountKey: 'INVENTORY_OTHER', [side === 'credit' ? 'debit' : 'credit']: amount },
          { accountKey: 'AP', [side]: amount, partyType: 'VENDOR', partyId: vendor },
        ],
      });
    await ap('2026-11-10', 1000, 'credit', 'v1', 'b1');
    await ap('2026-11-18', 500, 'credit', 'v2', 'b2');
    await ap('2026-11-20', 300, 'debit', 'v1', 'b3');
    const apId = 'a-2010';

    const l = await reports.ledger({ accountId: apId, from: '2026-11-15', page: 1, limit: 100 } as any, auth);
    expect(l.openingBalance).toBe('1000.00'); // liability: credit-normal
    expect(l.data.map((r) => r.balance)).toEqual(['1500.00', '1200.00']);
    expect(l.closingBalance).toBe('1200.00');
    expect(l.totalCredit).toBe('500.00');

    const v1 = await reports.ledger({ accountId: apId, partyId: 'v1', from: '2026-11-15', page: 1, limit: 100 } as any, auth);
    expect(v1.openingBalance).toBe('1000.00');
    expect(v1.data.map((r) => r.balance)).toEqual(['700.00']);
  });

  it('pages without breaking the running balance, includes sub-accounts of a group, and 404s on an unknown account', async () => {
    const { reports, ledger } = setup();
    for (let i = 1; i <= 3; i++) await sale(ledger, `2026-11-0${i}`, 100);
    const p2 = await reports.ledger({ accountId: 'a-1010', page: 2, limit: 2 } as any, auth);
    expect(p2.data.map((r) => r.balance)).toEqual(['300.00']);
    expect(p2.meta).toEqual({ page: 2, limit: 2, total: 3, totalPages: 2 });

    await ledger.post(tx, { tenantId: TENANT, outletId: OUTLET, date: '2026-11-04', source: 'MANUAL', narration: 'x', lines: [{ accountKey: 'GST_INPUT_CGST', debit: 9 }, { accountKey: 'CASH', credit: 9 }] });
    const group = await reports.ledger({ accountId: 'a-1200', page: 1, limit: 100 } as any, auth); // GST input group
    expect(group.data).toHaveLength(1);
    expect(group.data[0].accountCode).toBe('1201');
    expect(await codeOf(reports.ledger({ accountId: 'nope', page: 1, limit: 10 } as any, auth))).toBe('ACCOUNT_NOT_FOUND');
  });
});

describe('chart of accounts', () => {
  it('builds the tree with natural-side balances rolled up into groups', async () => {
    const { chart, ledger } = setup();
    await sale(ledger, '2026-11-20', 1000);
    await ledger.post(tx, { tenantId: TENANT, outletId: OUTLET, date: '2026-11-20', source: 'MANUAL', narration: 'x', lines: [{ accountKey: 'GST_INPUT_CGST', debit: 30 }, { accountKey: 'GST_INPUT_SGST', debit: 30 }, { accountKey: 'BANK', credit: 60 }] });
    const t = await chart.tree(auth, {});
    const assets = t.data.find((n) => n.code === '1000')!;
    const gst = assets.children.find((n) => n.code === '1200')!;
    expect(gst.balance).toBe('60.00');
    expect(gst.children.map((c) => c.code)).toEqual(['1201', '1202', '1203']);
    expect(assets.children.find((n) => n.code === '1010')!.balance).toBe('1000.00');
    expect(assets.children.find((n) => n.code === '1030')!.balance).toBe('-60.00');
    expect(t.data.find((n) => n.code === '4000')!.balance).toBe('1000.00'); // income is credit-normal
    const early = await chart.tree(auth, { asOf: '2026-11-19' });
    expect(early.data.find((n) => n.code === '1000')!.balance).toBe('0.00');
  });

  it('buildTree orders children by code and tolerates a missing parent', () => {
    const rows: any[] = [
      { id: 'b', code: '2', name: 'b', type: 'ASSET', parentId: 'zzz', isGroup: false, systemKey: null, tallyName: null, active: true },
      { id: 'a', code: '1', name: 'a', type: 'ASSET', parentId: null, isGroup: false, systemKey: null, tallyName: null, active: true },
    ];
    expect(buildTree(rows, new Map()).map((n) => n.code)).toEqual(['1', '2']);
  });

  it('creates accounts: unique code, same-type parent, no system key', async () => {
    const { chart } = setup();
    const a = await chart.create({ code: '6095', name: ' Pest control ', type: 'EXPENSE', parentId: 'a-6000' } as any, auth);
    expect(a).toMatchObject({ code: '6095', name: 'Pest control', systemKey: null, parentId: 'a-6000', active: true });
    expect(await codeOf(chart.create({ code: '6095', name: 'x', type: 'EXPENSE' } as any, auth))).toBe('ACCOUNT_CODE_EXISTS');
    expect(await codeOf(chart.create({ code: '9999', name: 'x', type: 'INCOME', parentId: 'a-6000' } as any, auth))).toBe('ACCOUNT_PARENT_INVALID');
    expect(await codeOf(chart.create({ code: '9998', name: 'x', type: 'INCOME', parentId: 'missing' } as any, auth))).toBe('ACCOUNT_PARENT_INVALID');
  });

  it('system accounts can be renamed (incl. Tally name) but not retyped or deactivated', async () => {
    const { chart } = setup();
    const r = await chart.update('a-4100', { name: 'Food sales (dine-in)', tallyName: 'Sales - Food' } as any, auth);
    expect(r).toMatchObject({ name: 'Food sales (dine-in)', tallyName: 'Sales - Food', systemKey: 'SALES_FOOD' });
    expect((await chart.update('a-4100', { tallyName: null } as any, auth)).tallyName).toBeNull();
    expect(await codeOf(chart.update('a-4100', { type: 'EXPENSE' } as any, auth))).toBe('ACCOUNT_SYSTEM_PROTECTED');
    expect(await codeOf(chart.update('a-4100', { active: false } as any, auth))).toBe('ACCOUNT_SYSTEM_PROTECTED');
    expect(await codeOf(chart.update('nope', { name: 'x' } as any, auth))).toBe('ACCOUNT_NOT_FOUND');
    expect(await codeOf(chart.update('a-4100', { code: '4200' } as any, auth))).toBe('ACCOUNT_CODE_EXISTS');
  });

  it('a user account keeps its type once it has postings and stays active while it has a balance', async () => {
    const { chart, ledger } = setup();
    const a = await chart.create({ code: '6095', name: 'Pest control', type: 'EXPENSE' } as any, auth);
    expect((await chart.update(a.id, { type: 'ASSET' } as any, auth)).type).toBe('ASSET'); // no postings yet
    await ledger.post(tx, { tenantId: TENANT, outletId: OUTLET, date: '2026-11-20', source: 'MANUAL', narration: 'x', lines: [{ accountId: a.id, debit: 50 }, { accountKey: 'CASH', credit: 50 }] });
    expect(await codeOf(chart.update(a.id, { type: 'EXPENSE' } as any, auth))).toBe('ACCOUNT_HAS_POSTINGS');
    expect(await codeOf(chart.update(a.id, { active: false } as any, auth))).toBe('ACCOUNT_HAS_BALANCE');
    const b = await chart.create({ code: '6096', name: 'Unused', type: 'EXPENSE' } as any, auth);
    expect((await chart.update(b.id, { active: false } as any, auth)).active).toBe(false);
  });

  it('refuses a parent that is the account itself or one of its own sub-accounts', async () => {
    const { chart } = setup();
    const p = await chart.create({ code: '6200', name: 'p', type: 'EXPENSE' } as any, auth);
    const c = await chart.create({ code: '6201', name: 'c', type: 'EXPENSE', parentId: p.id } as any, auth);
    expect(await codeOf(chart.update(p.id, { parentId: p.id } as any, auth))).toBe('ACCOUNT_PARENT_INVALID');
    expect(await codeOf(chart.update(p.id, { parentId: c.id } as any, auth))).toBe('ACCOUNT_PARENT_INVALID');
    expect((await chart.update(c.id, { parentId: null } as any, auth)).parentId).toBeNull();
  });
});
