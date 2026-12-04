import { LedgerService } from './ledger.service';
import { codeOf, FakeAccountingRepo, OUTLET, setupMock, TENANT, totals } from './accounting-test-kit';

const tx = {} as any;

function make() {
  const repo = new FakeAccountingRepo();
  const ledger = new LedgerService(repo as any, setupMock);
  const base = (over: Record<string, unknown> = {}) => ({
    tenantId: TENANT,
    outletId: OUTLET,
    date: '2026-11-20',
    source: 'MANUAL' as const,
    narration: 'test',
    lines: [
      { accountKey: 'CASH', debit: '100.00' },
      { accountKey: 'SALES_FOOD', credit: '100.00' },
    ],
    ...over,
  });
  return { repo, ledger, base };
}

describe('LedgerService.post', () => {
  it('posts a balanced journal and numbers JV-000001, JV-000002', async () => {
    const { ledger, base } = make();
    const a = await ledger.post(tx, base());
    const b = await ledger.post(tx, base());
    expect(a.number).toBe('JV-000001');
    expect(b.number).toBe('JV-000002');
    expect(totals(a).debit.toFixed(2)).toBe('100.00');
    expect(a.date.toISOString().slice(0, 10)).toBe('2026-11-20');
  });

  it('is idempotent on (source, sourceId): the first entry comes back, nothing new is written', async () => {
    const { ledger, repo, base } = make();
    const a = await ledger.post(tx, base({ source: 'BILL', sourceId: 'bill-1' }));
    const b = await ledger.post(tx, base({ source: 'BILL', sourceId: 'bill-1', lines: [{ accountKey: 'CASH', debit: 5 }, { accountKey: 'SALES_FOOD', credit: 5 }] }));
    expect(b.id).toBe(a.id);
    expect(repo.entries).toHaveLength(1);
    // another source with the same id is a different entry
    const c = await ledger.post(tx, base({ source: 'DEBIT_NOTE', sourceId: 'bill-1' }));
    expect(c.id).not.toBe(a.id);
  });

  it('allows many MANUAL journals without a sourceId', async () => {
    const { ledger, repo, base } = make();
    await ledger.post(tx, base());
    await ledger.post(tx, base());
    expect(repo.entries).toHaveLength(2);
  });

  it('rejects unbalanced and one-sided journals', async () => {
    const { ledger, base } = make();
    expect(await codeOf(ledger.post(tx, base({ lines: [{ accountKey: 'CASH', debit: 100 }, { accountKey: 'SALES_FOOD', credit: 99.99 }] })))).toBe('JOURNAL_UNBALANCED');
    expect(await codeOf(ledger.post(tx, base({ lines: [{ accountKey: 'CASH', debit: 100 }] })))).toBe('JOURNAL_UNBALANCED');
    expect(await codeOf(ledger.post(tx, base({ lines: [{ accountKey: 'CASH', debit: 100, credit: 100 }, { accountKey: 'SALES_FOOD', credit: 0 }] })))).toBe('JOURNAL_UNBALANCED');
  });

  it('refuses group, inactive and unknown accounts, and a line with both key and id', async () => {
    const { ledger, repo, base } = make();
    const lines = (k: string, id?: string) => [{ accountKey: k, ...(id ? { accountId: id } : {}), debit: 10 }, { accountKey: 'SALES_FOOD', credit: 10 }];
    expect(await codeOf(ledger.post(tx, base({ lines: [{ accountId: 'a-1200', debit: 10 }, { accountKey: 'SALES_FOOD', credit: 10 }] })))).toBe('ACCOUNT_IS_GROUP');
    repo.accounts.find((a) => a.systemKey === 'PETTY_CASH').active = false;
    expect(await codeOf(ledger.post(tx, base({ lines: lines('PETTY_CASH') })))).toBe('ACCOUNT_INACTIVE');
    expect(await codeOf(ledger.post(tx, base({ lines: lines('NOPE') })))).toBe('ACCOUNT_NOT_FOUND');
    expect(await codeOf(ledger.post(tx, base({ lines: lines('CASH', 'a-1010') })))).toBe('JOURNAL_LINE_ACCOUNT');
  });

  it('refuses locked dates for every source except DAY_CLOSE, COGS, WASTAGE, BANK_MATCH and TIP_PAYOUT', async () => {
    const { ledger, repo, base } = make();
    repo.lock(OUTLET, '2026-11-20');
    for (const source of ['MANUAL', 'BILL', 'DEBIT_NOTE', 'VENDOR_PAYMENT', 'EXPENSE', 'CASH_MOVEMENT', 'HOUSE_SETTLEMENT', 'OPENING'] as const) {
      expect(await codeOf(ledger.post(tx, base({ source, sourceId: `s-${source}` })))).toBe('DAY_LOCKED');
    }
    for (const source of ['DAY_CLOSE', 'COGS', 'WASTAGE', 'BANK_MATCH', 'TIP_PAYOUT'] as const) {
      expect(await codeOf(ledger.post(tx, base({ source, sourceId: `s-${source}` })))).toBeNull();
    }
    // another day is open
    expect(await codeOf(ledger.post(tx, base({ date: '2026-11-21' })))).toBeNull();
  });

  it('a journal without an outlet is refused when any outlet has the date locked', async () => {
    const { ledger, repo, base } = make();
    repo.lock('o2', '2026-11-20');
    expect(await codeOf(ledger.post(tx, base({ outletId: null })))).toBe('DAY_LOCKED');
    expect(await codeOf(ledger.post(tx, base({ outletId: OUTLET })))).toBeNull();
  });

  it('numbers documents BILL-0001, VP-0001', async () => {
    const { ledger } = make();
    expect(await ledger.nextDocNumber(tx, TENANT, 'BILL')).toBe('BILL-0001');
    expect(await ledger.nextDocNumber(tx, TENANT, 'BILL')).toBe('BILL-0002');
    expect(await ledger.nextDocNumber(tx, TENANT, 'VP')).toBe('VP-0001');
  });
});

describe('LedgerService.reverse', () => {
  it('posts the mirror image, linked and dated like the original', async () => {
    const { ledger, base } = make();
    const a = await ledger.post(tx, base({ source: 'BILL', sourceId: 'b1' }));
    const r = await ledger.reverse(tx, a.id, 'wrong vendor');
    expect(r.reversalOfId).toBe(a.id);
    expect(r.source).toBe('BILL');
    expect(r.sourceId).toBe(`b1#rev-${a.number}`);
    expect(r.date).toEqual(a.date);
    expect(r.lines.find((l: any) => l.accountId === 'a-1010')!.credit.toString()).toBe('100');
    expect(r.narration).toContain('wrong vendor');
  });

  it('post -> reverse -> post of the same (source, sourceId) creates a NEW entry', async () => {
    const { ledger, repo, base } = make();
    const a = await ledger.post(tx, base({ source: 'EXPENSE', sourceId: 'x1' }));
    await ledger.reverse(tx, a.id, 'edit');
    const c = await ledger.post(tx, base({ source: 'EXPENSE', sourceId: 'x1' }));
    expect(c.id).not.toBe(a.id);
    expect(c.sourceId).toBe('x1');
    expect(repo.entries).toHaveLength(3);
    // and the live entry of that source is the new one
    expect((await ledger.findBySource(tx, TENANT, 'EXPENSE', 'x1'))!.id).toBe(c.id);
  });

  it('refuses a second reversal, a reversal of a reversal and unknown ids', async () => {
    const { ledger, base } = make();
    const a = await ledger.post(tx, base());
    const r = await ledger.reverse(tx, a.id, 'x');
    expect(await codeOf(ledger.reverse(tx, a.id, 'again'))).toBe('ALREADY_REVERSED');
    expect(await codeOf(ledger.reverse(tx, r.id, 'undo'))).toBe('JOURNAL_IS_REVERSAL');
    expect(await codeOf(ledger.reverse(tx, 'nope', 'x'))).toBe('JOURNAL_NOT_FOUND');
  });

  it('a locked day refuses reversal except DAY_CLOSE / COGS / WASTAGE / BANK_MATCH', async () => {
    const { ledger, repo, base } = make();
    const manual = await ledger.post(tx, base());
    const dc = await ledger.post(tx, base({ source: 'DAY_CLOSE', sourceId: 'dc1' }));
    const bm = await ledger.post(tx, base({ source: 'BANK_MATCH', sourceId: 'bm1' }));
    repo.lock(OUTLET, '2026-11-20');
    expect(await codeOf(ledger.reverse(tx, manual.id, 'x'))).toBe('DAY_LOCKED');
    expect(await codeOf(ledger.reverse(tx, dc.id, 'unlock'))).toBeNull();
    expect(await codeOf(ledger.reverse(tx, bm.id, 'unmatch'))).toBeNull();
  });

  it('refuses a journal with a reconciled bank line', async () => {
    const { ledger, repo, base } = make();
    const a = await ledger.post(tx, base());
    repo.entries[0].lines[0].bankLineId = 'bank-1';
    expect(await codeOf(ledger.reverse(tx, a.id, 'x'))).toBe('JOURNAL_RECONCILED');
  });

  it('reverseBySource returns null when nothing is live, and reverses the live one once', async () => {
    const { ledger, base } = make();
    expect(await ledger.reverseBySource(tx, TENANT, 'DAY_CLOSE', 'dc1', 'unlock')).toBeNull();
    await ledger.post(tx, base({ source: 'DAY_CLOSE', sourceId: 'dc1' }));
    expect(await ledger.reverseBySource(tx, TENANT, 'DAY_CLOSE', 'dc1', 'unlock')).not.toBeNull();
    expect(await ledger.reverseBySource(tx, TENANT, 'DAY_CLOSE', 'dc1', 'unlock')).toBeNull();
  });
});
