import { bookEntryWhere, effectiveBook, entryInBook, parseBook } from './book';
import { AccountingBookService } from './book.service';
import { codeOf, FakeAccountingRepo, setupMock, TENANT } from './accounting-test-kit';
import { AccountingReportsService } from './reports.service';
import { ChartService } from './chart.service';
import { JournalsService } from './journals.service';
import { LedgerService } from './ledger.service';

const MAIN = '11111111-1111-1111-1111-111111111111';
const POL = '22222222-2222-2222-2222-222222222222';
const ROOF = '33333333-3333-3333-3333-333333333333';
const tx = {} as any;

describe('parseBook', () => {
  it('defaults to the company book', () => {
    expect(parseBook(undefined)).toEqual({ kind: 'company' });
    expect(parseBook('')).toEqual({ kind: 'company' });
    expect(parseBook('company')).toEqual({ kind: 'company' });
  });

  it('reads outlet:<id>', () => {
    expect(parseBook(`outlet:${POL}`)).toEqual({ kind: 'outlet', outletId: POL });
  });

  it('refuses anything else with BOOK_INVALID', () => {
    for (const bad of ['outlet:', 'outlet:abc', 'franchise', `company:${POL}`]) {
      expect(() => parseBook(bad)).toThrow();
      try {
        parseBook(bad);
      } catch (e) {
        expect((e as any).getResponse().code).toBe('BOOK_INVALID');
      }
    }
  });
});

describe('effectiveBook / entryInBook', () => {
  it('company book keeps entries without an outlet and company outlets, drops franchise outlets', () => {
    const book = effectiveBook({ kind: 'company' }, { outletId: MAIN, ownership: 'COMPANY_OWNED' }, [POL]);
    expect(book).toEqual({ kind: 'company', franchiseOutletIds: [POL] });
    expect(entryInBook(book, null)).toBe(true);
    expect(entryInBook(book, MAIN)).toBe(true);
    expect(entryInBook(book, POL)).toBe(false);
  });

  it('an outlet book holds only that outlet', () => {
    const book = effectiveBook({ kind: 'outlet', outletId: POL }, { outletId: MAIN, ownership: 'COMPANY_OWNED' }, []);
    expect(entryInBook(book, POL)).toBe(true);
    expect(entryInBook(book, null)).toBe(false);
    expect(entryInBook(book, MAIN)).toBe(false);
  });

  it('forces a franchise session to its own outlet whatever it asked for', () => {
    const own = { outletId: POL, ownership: 'FRANCHISE' as const };
    expect(effectiveBook({ kind: 'company' }, own, [POL])).toEqual({ kind: 'outlet', outletId: POL });
    expect(effectiveBook({ kind: 'outlet', outletId: MAIN }, own, [POL])).toEqual({ kind: 'outlet', outletId: POL });
  });
});

describe('bookEntryWhere', () => {
  it('is empty for no book and no outlet, and the old outlet filter without a book', () => {
    expect(bookEntryWhere(undefined)).toEqual({});
    expect(bookEntryWhere(undefined, MAIN)).toEqual({ outletId: MAIN });
  });

  it('spells the company book as "no outlet or not a franchise outlet" (NOT IN alone would drop NULL)', () => {
    expect(bookEntryWhere({ kind: 'company', franchiseOutletIds: [POL] })).toEqual({
      AND: [{ OR: [{ outletId: null }, { outletId: { notIn: [POL] } }] }],
    });
  });

  it('adds nothing for a company book without franchise outlets, and narrows by outlet inside the book', () => {
    expect(bookEntryWhere({ kind: 'company', franchiseOutletIds: [] })).toEqual({});
    expect(bookEntryWhere({ kind: 'company', franchiseOutletIds: [] }, ROOF)).toEqual({ AND: [{ outletId: ROOF }] });
    expect(bookEntryWhere({ kind: 'outlet', outletId: POL }, POL)).toEqual({ AND: [{ outletId: POL }, { outletId: POL }] });
  });
});

describe('AccountingBookService', () => {
  function build() {
    const repo = new FakeAccountingRepo();
    repo.ownerships.set(MAIN, 'COMPANY_OWNED');
    repo.ownerships.set(ROOF, 'COMPANY_OWNED');
    repo.ownerships.set(POL, 'FRANCHISE');
    return { repo, svc: new AccountingBookService(repo as any) };
  }

  it('gives a company session the company book by default', async () => {
    const { svc } = build();
    expect(await svc.resolve({ tenantId: TENANT, outletId: MAIN }, undefined)).toEqual({ kind: 'company', franchiseOutletIds: [POL] });
  });

  it('lets a company session read one outlet book, and 404s an unknown outlet', async () => {
    const { svc } = build();
    expect(await svc.resolve({ tenantId: TENANT, outletId: MAIN }, `outlet:${POL}`)).toEqual({ kind: 'outlet', outletId: POL });
    expect(await codeOf(svc.resolve({ tenantId: TENANT, outletId: MAIN }, 'outlet:99999999-9999-9999-9999-999999999999'))).toBe('OUTLET_NOT_FOUND');
  });

  it('forces a franchise session to its own book (company asked, other outlet asked)', async () => {
    const { svc } = build();
    const pol = { tenantId: TENANT, outletId: POL };
    expect(await svc.resolve(pol, 'company')).toEqual({ kind: 'outlet', outletId: POL });
    expect(await svc.resolve(pol, undefined)).toEqual({ kind: 'outlet', outletId: POL });
    expect(await svc.resolve(pol, `outlet:${MAIN}`)).toEqual({ kind: 'outlet', outletId: POL });
  });
});

describe('reports read through the book', () => {
  function build() {
    const repo = new FakeAccountingRepo();
    repo.ownerships.set(MAIN, 'COMPANY_OWNED');
    repo.ownerships.set(POL, 'FRANCHISE');
    const ledger = new LedgerService(repo as any, setupMock);
    return {
      repo,
      ledger,
      books: new AccountingBookService(repo as any),
      reports: new AccountingReportsService(repo as any, setupMock),
      chart: new ChartService(repo as any, setupMock),
      journals: new JournalsService(repo as any, ledger),
    };
  }

  const sale = (ledger: LedgerService, outletId: string | null, amount: number, sourceId: string) =>
    ledger.post(tx, {
      tenantId: TENANT, outletId, date: '2026-11-20', source: 'DAY_CLOSE', sourceId, narration: sourceId,
      lines: [{ accountKey: 'CASH', debit: amount }, { accountKey: 'SALES_FOOD', credit: amount }],
    });

  async function seed(b: ReturnType<typeof build>) {
    await sale(b.ledger, MAIN, 1000, 'main');
    await sale(b.ledger, POL, 400, 'pol');
    // Royalty income posted by head office (no outlet): in the company book.
    await b.ledger.post(tx, {
      tenantId: TENANT, outletId: null, date: '2026-11-21', source: 'ROYALTY', sourceId: 's1', narration: 'royalty',
      lines: [{ accountKey: 'FRANCHISE_RECEIVABLE', debit: 100 }, { accountKey: 'ROYALTY_INCOME', credit: 100 }],
    });
    // The franchisee's mirror of it: royalty expense in the POL book.
    await b.ledger.post(tx, {
      tenantId: TENANT, outletId: POL, date: '2026-11-21', source: 'ROYALTY', sourceId: 's1:mirror', narration: 'royalty mirror',
      lines: [{ accountKey: 'EXP_ROYALTY', debit: 100 }, { accountKey: 'FRANCHISOR_PAYABLE', credit: 100 }],
    });
  }

  const plIncome = (pl: any, code: string) => pl.income.find((l: any) => l.code === code)?.amount ?? '0.00';

  it('company P&L excludes Pollachi sales and includes royalty income', async () => {
    const b = build();
    await seed(b);
    const book = await b.books.resolve({ tenantId: TENANT, outletId: MAIN }, undefined);
    const pl = await b.reports.pl({ from: '2026-11-01', to: '2026-11-30' }, { tenantId: TENANT }, book);
    expect(plIncome(pl, '4100')).toBe('1000.00');
    expect(plIncome(pl, '4980')).toBe('100.00');
    expect(pl.expenses.find((l: any) => l.code === '6130')).toBeUndefined();
    expect(pl.book).toBe('company');
  });

  it('the Pollachi book shows its sales and the royalty expense only', async () => {
    const b = build();
    await seed(b);
    const book = await b.books.resolve({ tenantId: TENANT, outletId: MAIN }, `outlet:${POL}`);
    const pl = await b.reports.pl({ from: '2026-11-01', to: '2026-11-30' }, { tenantId: TENANT }, book);
    expect(plIncome(pl, '4100')).toBe('400.00');
    expect(plIncome(pl, '4980')).toBe('0.00');
    expect(pl.expenses.find((l: any) => l.code === '6130')?.amount).toBe('100.00');
    expect(pl.book).toBe(`outlet:${POL}`);
  });

  it('a franchise session cannot read the company book: it gets its own', async () => {
    const b = build();
    await seed(b);
    const book = await b.books.resolve({ tenantId: TENANT, outletId: POL }, 'company');
    const tb = await b.reports.trialBalance({ asOf: '2026-11-30' }, { tenantId: TENANT }, book);
    expect(tb.book).toBe(`outlet:${POL}`);
    expect(tb.totalDebit).toBe('500.00');
    expect(tb.rows.find((r) => r.code === '4980')).toBeUndefined();
  });

  it('applies to the ledger, the chart balances and the journal list', async () => {
    const b = build();
    await seed(b);
    const company = await b.books.resolve({ tenantId: TENANT, outletId: MAIN }, 'company');
    const led = await b.reports.ledger({ accountId: b.repo.idOf('SALES_FOOD'), page: 1, limit: 100 } as any, { tenantId: TENANT }, company);
    expect(led.data).toHaveLength(1);
    expect(led.closingBalance).toBe('1000.00');

    const tree = await b.chart.tree({ tenantId: TENANT }, {}, company);
    const flat = JSON.stringify(tree.data);
    expect(flat).toContain('1000.00');

    const list = await b.journals.list({ page: 1, limit: 20 } as any, { tenantId: TENANT }, company);
    expect(list.data.map((j: any) => j.outletId)).not.toContain(POL);
    expect(list.data).toHaveLength(2);
  });

  it('the legacy outletId filter keeps working inside the chosen book', async () => {
    const b = build();
    await seed(b);
    const company = await b.books.resolve({ tenantId: TENANT, outletId: MAIN }, 'company');
    const tb = await b.reports.trialBalance({ asOf: '2026-11-30', outletId: POL }, { tenantId: TENANT }, company);
    expect(tb.rows).toEqual([]);
  });
});
