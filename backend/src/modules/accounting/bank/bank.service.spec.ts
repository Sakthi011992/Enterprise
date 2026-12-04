import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { BankService } from './bank.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const day = (s: string) => new Date(`${s}T00:00:00.000Z`);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string; details?: Record<string, unknown> };
const auth = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} } as unknown as AuthUser;

const ACCOUNTS = [
  { id: 'a-bank', systemKey: 'BANK', type: 'ASSET', isGroup: false, name: 'Bank' },
  { id: 'a-card', systemKey: 'CARD_CLEARING', type: 'ASSET', isGroup: false, name: 'Card clearing' },
  { id: 'a-upi', systemKey: 'UPI_CLEARING', type: 'ASSET', isGroup: false, name: 'UPI clearing' },
  { id: 'a-fee', systemKey: 'BANK_CHARGES', type: 'EXPENSE', isGroup: false, name: 'Bank charges' },
  { id: 'a-util', systemKey: 'EXP_UTILITIES', type: 'EXPENSE', isGroup: false, name: 'Utilities' },
  { id: 'a-ap', systemKey: 'AP', type: 'LIABILITY', isGroup: false, name: 'Accounts payable' },
];

interface JL {
  id: string;
  entryId: string;
  accountId: string;
  debit: Prisma.Decimal;
  credit: Prisma.Decimal;
  memo: string | null;
  bankLineId: string | null;
  entry: { id: string; date: Date; narration: string; number: string; source: string; outletId: string | null; reversalOfId: string | null };
}
interface BL {
  id: string;
  importId: string;
  accountKey: string;
  date: Date;
  description: string;
  reference: string | null;
  debit: Prisma.Decimal;
  credit: Prisma.Decimal;
  balance: Prisma.Decimal | null;
  status: 'UNMATCHED' | 'MATCHED' | 'IGNORED';
  hash: string;
  createdAt: Date;
}

/** An in-memory stand-in for the repository and the ledger, enough to run import and reconciliation end to end. */
function build() {
  const bank: BL[] = [];
  const jls: JL[] = [];
  const entries = new Map<string, JL['entry'] & { sourceId: string | null }>();
  const posts: any[] = [];
  const reversed: string[] = [];
  const expenses: any[] = [];
  let seq = 0;
  const acc = (id: string) => ACCOUNTS.find((a) => a.id === id);

  /** A ledger entry as other modules would have posted it. */
  function seed(opts: { id: string; date: string; narration: string; source: string; sourceId?: string; lines: { account: string; debit?: number; credit?: number; memo?: string }[]; reversalOfId?: string }) {
    const entry = { id: opts.id, date: day(opts.date), narration: opts.narration, number: `JV-${opts.id}`, source: opts.source, outletId: 'o1', reversalOfId: opts.reversalOfId ?? null, sourceId: opts.sourceId ?? opts.id };
    entries.set(entry.id, entry);
    opts.lines.forEach((l, i) =>
      jls.push({ id: `${opts.id}-l${i}`, entryId: entry.id, accountId: l.account, debit: D(l.debit ?? 0), credit: D(l.credit ?? 0), memo: l.memo ?? null, bankLineId: null, entry }),
    );
  }

  const repo: any = {
    transaction: (fn: (tx: unknown) => unknown) => fn({}),
    accountsBySystemKeys: async (_tx: unknown, keys: string[]) => ACCOUNTS.filter((a) => keys.includes(a.systemKey)),
    accountsByIds: async (_tx: unknown, ids: string[]) => ACCOUNTS.filter((a) => ids.includes(a.id)),
    existingHashes: async (_tx: unknown, hashes: string[]) => new Set(bank.filter((b) => hashes.includes(b.hash)).map((b) => b.hash)),
    createLines: async (_tx: unknown, data: any[]) => {
      for (const d of data) bank.push({ id: `bl${++seq}`, status: 'UNMATCHED', createdAt: new Date(2026, 10, 25, 0, 0, seq), balance: null, ...d });
      return data.length;
    },
    findLine: async (_tx: unknown, id: string) => bank.find((b) => b.id === id) ?? null,
    findLinesByImport: async (_tx: unknown, importId: string) => bank.filter((b) => b.importId === importId),
    listLines: async (_tx: unknown, where: any) => bank.filter((b) => !where.status || b.status === where.status),
    countByStatus: async () => ({ UNMATCHED: bank.filter((b) => b.status === 'UNMATCHED').length, MATCHED: bank.filter((b) => b.status === 'MATCHED').length, IGNORED: bank.filter((b) => b.status === 'IGNORED').length }),
    updateLine: async (_tx: unknown, id: string, data: any) => Object.assign(bank.find((b) => b.id === id) as BL, data),
    openLines: async (_tx: unknown, accountId: string, from: Date, to: Date, side?: 'DEBIT' | 'CREDIT') => {
      const rev = new Set([...entries.values()].map((e) => e.reversalOfId).filter(Boolean));
      return jls.filter(
        (l) =>
          l.accountId === accountId &&
          !l.bankLineId &&
          l.entry.date >= from &&
          l.entry.date <= to &&
          !l.entry.reversalOfId &&
          !rev.has(l.entryId) &&
          (side === 'DEBIT' ? l.debit.gt(0) : side === 'CREDIT' ? l.credit.gt(0) : true),
      );
    },
    journalLinesByIds: async (_tx: unknown, ids: string[]) => jls.filter((l) => ids.includes(l.id)),
    reversedEntryIds: async (_tx: unknown, ids: string[]) => new Set([...entries.values()].filter((e) => e.reversalOfId && ids.includes(e.reversalOfId)).map((e) => e.reversalOfId as string)),
    setBankLineId: async (_tx: unknown, ids: string[], bankLineId: string | null) => jls.filter((l) => ids.includes(l.id)).forEach((l) => (l.bankLineId = bankLineId)),
    clearBankLineId: async (_tx: unknown, bankLineId: string) => jls.filter((l) => l.bankLineId === bankLineId).forEach((l) => (l.bankLineId = null)),
    linesReconciledWith: async (_tx: unknown, ids: string[]) => jls.filter((l) => l.bankLineId && ids.includes(l.bankLineId)),
    linesOfEntry: async (_tx: unknown, entryId: string) => jls.filter((l) => l.entryId === entryId),
    findBankMatchEntry: async (_tx: unknown, bankLineId: string) => [...entries.values()].find((e) => e.source === 'BANK_MATCH' && e.sourceId === bankLineId) ?? null,
    retagEntry: async (_tx: unknown, entryId: string, sourceId: string) => Object.assign(entries.get(entryId) as object, { sourceId }),
    createExpense: async (_tx: unknown, data: any) => {
      const e = { id: `ex${expenses.length + 1}`, ...data };
      expenses.push(e);
      return e;
    },
  };

  const ledger: any = {
    post: jest.fn(async (_tx: unknown, input: any) => {
      posts.push(input);
      const id = `je${posts.length}`;
      const resolve = (l: any) => (l.accountId ?? ACCOUNTS.find((a) => a.systemKey === l.accountKey)?.id) as string;
      seed({ id, date: input.date.toISOString().slice(0, 10), narration: input.narration, source: input.source, sourceId: input.sourceId, lines: input.lines.map((l: any) => ({ account: resolve(l), debit: l.debit ? Number(l.debit) : 0, credit: l.credit ? Number(l.credit) : 0, memo: l.memo })) });
      // `seed` stores exact decimals only for numbers; keep the posted Decimal values.
      input.lines.forEach((l: any, i: number) => {
        const row = jls.find((j) => j.id === `${id}-l${i}`) as JL;
        row.debit = l.debit ? D(l.debit.toString()) : D(0);
        row.credit = l.credit ? D(l.credit.toString()) : D(0);
      });
      return { id };
    }),
    reverse: jest.fn(async (_tx: unknown, entryId: string) => {
      reversed.push(entryId);
      // Like LedgerService.reverse: the original's sourceId is retagged so the (source, sourceId) key is free again.
      const orig = entries.get(entryId) as { sourceId?: string | null } | undefined;
      if (orig) orig.sourceId = `${orig.sourceId ?? entryId}~reversed~1`;
      seed({ id: `rev-${entryId}`, date: '2026-11-25', narration: 'reversal', source: 'MANUAL', reversalOfId: entryId, lines: [{ account: 'a-bank', debit: 1 }, { account: 'a-ap', credit: 1 }] });
      return { id: `rev-${entryId}` };
    }),
  };
  const config: any = {
    get: jest.fn(async () => ({ expenseCategories: [{ key: 'utilities', name: 'Utilities', accountId: 'a-util' }] })),
  };
  const setup: any = { ensureChart: jest.fn() };
  const svc = new BankService(repo, config, setup, ledger);
  return { svc, bank, jls, entries, posts, ledger, reversed, expenses, seed, setup };
}

const HDFC = [
  'Date,Narration,Chq./Ref.No.,Value Dt,Withdrawal Amt.,Deposit Amt.,Closing Balance',
  '21/11/2026,NEFT-SUNRISE TRADERS-N123,N123,21/11/2026,"10,000.00",,"2,90,000.00"',
  '19/11/2026,ACH D- TNEB ELECTRICITY BOARD,ACH77,19/11/2026,"62,400.00",,"3,00,000.00"',
  '22/11/2026,POS SETTLEMENT HDFC EDC 0042,SET42,22/11/2026,,"91,610.00","3,91,610.00"',
  '22/11/2026,ATM WDL,,22/11/2026,777.00,,"3,90,833.00"',
  'not-a-date,JUNK,,,5.00,,',
].join('\n');
const file = (text: string) => ({ buffer: Buffer.from(text, 'utf8') });

/** The ledger side of the exit-test day: NEFT payment, electricity expense, card sales cleared at day close. */
function seedPilotLedger(h: ReturnType<typeof build>) {
  h.seed({ id: 'vp1', date: '2026-11-20', narration: 'Vendor payment VP-0019 Sunrise Traders NEFT N123', source: 'VENDOR_PAYMENT', lines: [{ account: 'a-ap', debit: 10000 }, { account: 'a-bank', credit: 10000 }] });
  h.seed({ id: 'ex1', date: '2026-11-18', narration: 'Utilities: Electricity board', source: 'EXPENSE', lines: [{ account: 'a-util', debit: 62400 }, { account: 'a-bank', credit: 62400 }] });
  h.seed({ id: 'dc1', date: '2026-11-20', narration: 'Day close 2026-11-20', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 92300 }, { account: 'a-upi', debit: 15000 }] });
}

describe('BankService.importCsv', () => {
  it('imports an HDFC statement, reports the unreadable row, and auto-matches the pilot lines', async () => {
    const h = build();
    seedPilotLedger(h);

    const res = await h.svc.importCsv(auth, file(HDFC));

    expect(res.imported).toBe(4);
    expect(res.duplicates).toBe(0);
    expect(res.errors).toHaveLength(1);
    expect(res.autoMatched).toEqual({ direct: 2, clearing: 1 });

    const by = (d: string) => h.bank.find((b) => b.description.includes(d)) as BL;
    expect(by('SUNRISE').status).toBe('MATCHED');
    expect(by('TNEB').status).toBe('MATCHED');
    expect(by('POS SETTLEMENT').status).toBe('MATCHED');
    expect(by('ATM').status).toBe('UNMATCHED');
    expect(h.setup.ensureChart).toHaveBeenCalledWith('t1');
  });

  it('posts the card settlement as Dr bank + Dr bank charges / Cr card clearing and reconciles the lines', async () => {
    const h = build();
    seedPilotLedger(h);

    await h.svc.importCsv(auth, file(HDFC));

    expect(h.posts).toHaveLength(1);
    const post = h.posts[0];
    expect(post).toMatchObject({ source: 'BANK_MATCH', tenantId: 't1' });
    expect(post.date).toEqual(day('2026-11-22'));
    const num = (x: Prisma.Decimal | undefined) => x?.toFixed(2);
    expect(post.lines.map((l: any) => [l.accountKey, num(l.debit), num(l.credit)])).toEqual([
      ['BANK', '91610.00', undefined],
      ['BANK_CHARGES', '690.00', undefined],
      ['CARD_CLEARING', undefined, '92300.00'],
    ]);
    // The clearing line and the new bank line carry the statement line id.
    const settlement = h.bank.find((b) => b.description.includes('POS SETTLEMENT')) as BL;
    const marked = h.jls.filter((l) => l.bankLineId === settlement.id).map((l) => l.accountId).sort();
    expect(marked).toEqual(['a-bank', 'a-card']);
    expect(post.sourceId).toBe(settlement.id);
  });

  it('counts a second import of the same file as duplicates and does not match again', async () => {
    const h = build();
    seedPilotLedger(h);
    await h.svc.importCsv(auth, file(HDFC));

    const again = await h.svc.importCsv(auth, file(HDFC));

    expect(again.imported).toBe(0);
    expect(again.duplicates).toBe(4);
    expect(h.bank).toHaveLength(4);
    expect(h.posts).toHaveLength(1);
  });

  it('keeps two identical lines of one file and parses an SBI-style layout', async () => {
    const h = build();
    const sbi = [
      'Account Statement',
      'Txn Date,Value Date,Description,Ref No./Cheque No.,Debit,Credit,Balance',
      '02-Nov-26,02-Nov-26,UPI/PHONEPE/123,UPI123,100.00,,900.00',
      '02-Nov-26,02-Nov-26,UPI/PHONEPE/123,UPI123,100.00,,800.00',
    ].join('\n');

    const res = await h.svc.importCsv(auth, file(sbi));

    expect(res.imported).toBe(2);
    expect(h.bank.map((b) => b.date.toISOString().slice(0, 10))).toEqual(['2026-11-02', '2026-11-02']);
  });

  it('refuses an empty upload, an oversized file and an unknown account', async () => {
    const h = build();

    expect(codeOf(await h.svc.importCsv(auth, undefined).catch((e) => e)).code).toBe('CSV_INVALID');
    expect(codeOf(await h.svc.importCsv(auth, { buffer: Buffer.alloc(2 * 1024 * 1024 + 1) }).catch((e) => e)).code).toBe('CSV_INVALID');
    expect(codeOf(await h.svc.importCsv(auth, file(HDFC), 'NOPE').catch((e) => e)).code).toBe('BANK_ACCOUNT_INVALID');
    expect(codeOf(await h.svc.importCsv(auth, file('a,b\n1,2')).catch((e) => e)).code).toBe('BANK_CSV_UNRECOGNISED');
  });

  it('leaves a settlement unmatched when the narration has no card or UPI hint', async () => {
    const h = build();
    seedPilotLedger(h);
    const csv = ['Date,Narration,Ref,Debit,Credit', '22/11/2026,NEFT FROM SOMEONE,X1,,"91,610.00"'].join('\n');

    const res = await h.svc.importCsv(auth, file(csv));

    expect(res.autoMatched).toEqual({ direct: 0, clearing: 0 });
    expect(h.bank[0].status).toBe('UNMATCHED');
  });

  it('does not guess between two identical settlement candidates', async () => {
    const h = build();
    h.seed({ id: 'dcA', date: '2026-11-19', narration: 'Day close A', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    h.seed({ id: 'dcB', date: '2026-11-21', narration: 'Day close B', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    const csv = ['Date,Narration,Ref,Debit,Credit', '20/11/2026,POS SETTLEMENT,X1,,990.00'].join('\n');

    const res = await h.svc.importCsv(auth, file(csv));

    // dcA is 1 day before, dcB is 1 day after (not eligible: after the bank date), so dcA is the only candidate.
    expect(res.autoMatched.clearing).toBe(1);

    const h2 = build();
    h2.seed({ id: 'dcA', date: '2026-11-19', narration: 'Day close A', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    h2.seed({ id: 'dcB', date: '2026-11-19', narration: 'Day close B', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    const res2 = await h2.svc.importCsv(auth, file(csv));
    expect(res2.autoMatched.clearing).toBe(0);
    expect(h2.bank[0].status).toBe('UNMATCHED');
  });
});

describe('BankService.list', () => {
  it('returns lines with suggestions for open lines and the matched journal lines', async () => {
    const h = build();
    seedPilotLedger(h);
    h.seed({ id: 'ex2', date: '2026-11-22', narration: 'Misc ATM cash', source: 'EXPENSE', lines: [{ account: 'a-util', debit: 777 }, { account: 'a-bank', credit: 777 }] });
    // The ATM line has a ledger twin on the same day, so all four lines end up matched.
    await h.svc.importCsv(auth, file(HDFC));
    const res = await h.svc.list(auth, {});

    expect(res.counts.MATCHED).toBe(4);
    const matched = res.data.find((l) => l.description.includes('SUNRISE'));
    expect(matched?.status).toBe('MATCHED');
    expect(matched?.matches).toHaveLength(1);
  });

  it('suggests ledger lines for an unmatched line, best first', async () => {
    const h = build();
    h.seed({ id: 'x1', date: '2026-11-20', narration: 'Cash deposit', source: 'MANUAL', lines: [{ account: 'a-bank', debit: 500 }, { account: 'a-ap', credit: 500 }] });
    // Same amount but 3 days apart and no common words: 50 + 15 = 65, below the auto threshold (70), above the suggestion floor.
    await h.svc.importCsv(auth, file(['Date,Narration,Ref,Debit,Credit', '23/11/2026,XYZ,,,500.00'].join('\n')));

    const res = await h.svc.list(auth, { status: 'UNMATCHED' });

    expect(res.data).toHaveLength(1);
    expect(res.data[0].suggestions).toEqual([expect.objectContaining({ journalLineId: 'x1-l0', score: 65, kind: 'DIRECT', amount: '500.00' })]);
  });

  it('suggests a clearing line for a settlement with its fee', async () => {
    const h = build();
    h.seed({ id: 'dc1', date: '2026-11-20', narration: 'Day close', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    // Two identical clearing lines make the settlement ambiguous, so it is suggested, not auto-matched.
    h.seed({ id: 'dc2', date: '2026-11-20', narration: 'Day close 2', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    await h.svc.importCsv(auth, file(['Date,Narration,Ref,Debit,Credit', '21/11/2026,POS SETTLEMENT,,,990.00'].join('\n')));

    const res = await h.svc.list(auth, { status: 'UNMATCHED' });

    expect(res.data[0].suggestions.map((s) => [s.kind, s.fee])).toEqual([['CLEARING', '10.00'], ['CLEARING', '10.00']]);
  });
});

describe('BankService.match', () => {
  async function unmatchedLine(h: ReturnType<typeof build>, csv: string) {
    await h.svc.importCsv(auth, file(csv));
    return h.bank[0];
  }

  it('matches when the selected bank lines add up to the statement amount', async () => {
    const h = build();
    h.seed({ id: 'p1', date: '2026-11-10', narration: 'Payment one', source: 'VENDOR_PAYMENT', lines: [{ account: 'a-ap', debit: 600 }, { account: 'a-bank', credit: 600 }] });
    h.seed({ id: 'p2', date: '2026-11-11', narration: 'Payment two', source: 'VENDOR_PAYMENT', lines: [{ account: 'a-ap', debit: 400 }, { account: 'a-bank', credit: 400 }] });
    const line = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '20/11/2026,CHQ BATCH,,1000.00,'].join('\n'));

    const res = await h.svc.match(auth, line.id, { journalLineIds: ['p1-l1', 'p2-l1'] });

    expect(res.status).toBe('MATCHED');
    expect(res.matches).toHaveLength(2);
    expect(h.posts).toHaveLength(0);
  });

  it('refuses lines that do not add up, with the expected and actual amounts', async () => {
    const h = build();
    h.seed({ id: 'p1', date: '2026-11-10', narration: 'Payment one', source: 'VENDOR_PAYMENT', lines: [{ account: 'a-ap', debit: 600 }, { account: 'a-bank', credit: 600 }] });
    const line = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '20/11/2026,CHQ BATCH,,1000.00,'].join('\n'));

    const err = await h.svc.match(auth, line.id, { journalLineIds: ['p1-l1'] }).catch((e) => e);

    expect(codeOf(err)).toMatchObject({ code: 'MATCH_AMOUNT_MISMATCH', details: { expected: '-1000.00', actual: '-600.00' } });
    expect(line.status).toBe('UNMATCHED');
  });

  it('refuses a ledger line that is already reconciled or reversed', async () => {
    const h = build();
    h.seed({ id: 'p1', date: '2026-11-10', narration: 'Payment one', source: 'VENDOR_PAYMENT', lines: [{ account: 'a-ap', debit: 600 }, { account: 'a-bank', credit: 600 }] });
    const line = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '20/11/2026,CHQ,,600.00,'].join('\n'));
    (h.jls.find((l) => l.id === 'p1-l1') as JL).bankLineId = 'other';

    expect(codeOf(await h.svc.match(auth, line.id, { journalLineIds: ['p1-l1'] }).catch((e) => e)).code).toBe('JOURNAL_LINE_TAKEN');

    (h.jls.find((l) => l.id === 'p1-l1') as JL).bankLineId = null;
    h.seed({ id: 'rev', date: '2026-11-12', narration: 'reversal', source: 'MANUAL', reversalOfId: 'p1', lines: [{ account: 'a-bank', debit: 600 }, { account: 'a-ap', credit: 600 }] });
    expect(codeOf(await h.svc.match(auth, line.id, { journalLineIds: ['p1-l1'] }).catch((e) => e)).code).toBe('MATCH_INVALID');
  });

  it('refuses mixed accounts, unknown lines and an unsupported account', async () => {
    const h = build();
    h.seed({ id: 'p1', date: '2026-11-10', narration: 'Payment one', source: 'VENDOR_PAYMENT', lines: [{ account: 'a-ap', debit: 600 }, { account: 'a-bank', credit: 600 }] });
    const line = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '20/11/2026,CHQ,,600.00,'].join('\n'));

    expect(codeOf(await h.svc.match(auth, line.id, { journalLineIds: ['p1-l0', 'p1-l1'] }).catch((e) => e)).code).toBe('MATCH_INVALID');
    expect(codeOf(await h.svc.match(auth, line.id, { journalLineIds: ['nope'] }).catch((e) => e)).code).toBe('JOURNAL_LINE_NOT_FOUND');
    expect(codeOf(await h.svc.match(auth, line.id, { journalLineIds: ['p1-l0'] }).catch((e) => e)).code).toBe('MATCH_ACCOUNT_INVALID');
  });

  it('settles several clearing lines with a fee', async () => {
    const h = build();
    h.seed({ id: 'dc1', date: '2026-11-18', narration: 'Day close 18', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 40000 }] });
    h.seed({ id: 'dc2', date: '2026-11-19', narration: 'Day close 19', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 60000 }] });
    const line = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '21/11/2026,SETTLEMENT BATCH,,,"99,200.00"'].join('\n'));

    const res = await h.svc.match(auth, line.id, { journalLineIds: ['dc1-l0', 'dc2-l0'] });

    expect(res.status).toBe('MATCHED');
    expect(h.posts[0].lines.map((l: any) => [l.accountKey, (l.debit ?? l.credit).toFixed(2)])).toEqual([
      ['BANK', '99200.00'],
      ['BANK_CHARGES', '800.00'],
      ['CARD_CLEARING', '100000.00'],
    ]);
  });

  it('refuses a clearing settlement with too large a difference, a money-out line, or a non-debit clearing line', async () => {
    const h = build();
    h.seed({ id: 'dc1', date: '2026-11-18', narration: 'Day close 18', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }, { account: 'a-card', credit: 50 }] });
    const big = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '21/11/2026,SETTLEMENT,,,900.00'].join('\n'));

    expect(codeOf(await h.svc.match(auth, big.id, { journalLineIds: ['dc1-l0'] }).catch((e) => e)).code).toBe('FEE_TOO_HIGH');
    expect(codeOf(await h.svc.match(auth, big.id, { journalLineIds: ['dc1-l1'] }).catch((e) => e)).code).toBe('MATCH_INVALID');

    const out = build();
    out.seed({ id: 'dc1', date: '2026-11-18', narration: 'Day close 18', source: 'DAY_CLOSE', lines: [{ account: 'a-card', debit: 1000 }] });
    const outLine = await unmatchedLine(out, ['Date,Narration,Ref,Debit,Credit', '21/11/2026,SETTLEMENT,,990.00,'].join('\n'));
    expect(codeOf(await out.svc.match(auth, outLine.id, { journalLineIds: ['dc1-l0'] }).catch((e) => e)).code).toBe('MATCH_INVALID');
  });

  it('refuses a line that is not unmatched', async () => {
    const h = build();
    const line = await unmatchedLine(h, ['Date,Narration,Ref,Debit,Credit', '20/11/2026,CHQ,,600.00,'].join('\n'));
    await h.svc.ignore(auth, line.id);

    expect(codeOf(await h.svc.match(auth, line.id, { journalLineIds: ['x'] }).catch((e) => e)).code).toBe('BANK_LINE_STATUS');
    expect(codeOf(await h.svc.match(auth, 'missing', { journalLineIds: ['x'] }).catch((e) => e)).code).toBe('BANK_LINE_NOT_FOUND');
  });
});

describe('BankService.unmatch and ignore', () => {
  it('clears the reconciled lines of a direct match without a reversal', async () => {
    const h = build();
    seedPilotLedger(h);
    await h.svc.importCsv(auth, file(HDFC));
    const neft = h.bank.find((b) => b.description.includes('SUNRISE')) as BL;

    const res = await h.svc.unmatch(auth, neft.id);

    expect(res.status).toBe('UNMATCHED');
    expect(h.jls.filter((l) => l.bankLineId === neft.id)).toHaveLength(0);
    expect(h.reversed).toHaveLength(0);
  });

  it('reverses the BANK_MATCH journal of a settlement, frees the clearing line and allows a re-match', async () => {
    const h = build();
    seedPilotLedger(h);
    await h.svc.importCsv(auth, file(HDFC));
    const pos = h.bank.find((b) => b.description.includes('POS SETTLEMENT')) as BL;

    const res = await h.svc.unmatch(auth, pos.id);

    expect(res.status).toBe('UNMATCHED');
    expect(h.ledger.reverse).toHaveBeenCalledWith(expect.anything(), 'je1', expect.any(String));
    expect(h.entries.get('je1')?.sourceId).toContain('~reversed~');
    expect(h.jls.filter((l) => l.bankLineId === pos.id)).toHaveLength(0);

    // The clearing line is open again, so a manual match posts a fresh BANK_MATCH.
    await h.svc.match(auth, pos.id, { journalLineIds: ['dc1-l0'] });
    expect(h.posts).toHaveLength(2);
    expect(h.posts[1].sourceId).toBe(pos.id);
  });

  it('ignores an unmatched line and brings an ignored one back', async () => {
    const h = build();
    await h.svc.importCsv(auth, file(['Date,Narration,Ref,Debit,Credit', '20/11/2026,ATM,,60.00,'].join('\n')));
    const line = h.bank[0];

    expect((await h.svc.ignore(auth, line.id)).status).toBe('IGNORED');
    expect(codeOf(await h.svc.ignore(auth, line.id).catch((e) => e)).code).toBe('BANK_LINE_STATUS');
    expect((await h.svc.unmatch(auth, line.id)).status).toBe('UNMATCHED');
    expect(codeOf(await h.svc.unmatch(auth, line.id).catch((e) => e)).code).toBe('BANK_LINE_STATUS');
  });
});

describe('BankService.createExpense', () => {
  const csv = ['Date,Narration,Ref,Debit,Credit', '19/11/2026,TNEB ELECTRICITY,ACH77,"62,400.00",'].join('\n');

  it('creates the expense paid from the bank, posts Dr category / Cr bank and matches the line', async () => {
    const h = build();
    await h.svc.importCsv(auth, file(csv));
    const line = h.bank[0];

    const res = await h.svc.createExpense(auth, line.id, { category: 'utilities', paidTo: ' Electricity board ' });

    expect(h.expenses[0]).toMatchObject({ tenantId: 't1', outletId: 'o1', category: 'utilities', paidTo: 'Electricity board', paidFrom: 'BANK', reference: 'ACH77', createdById: 'u1' });
    expect(h.expenses[0].amount.toFixed(2)).toBe('62400.00');
    const post = h.posts[0];
    expect(post).toMatchObject({ source: 'EXPENSE', sourceId: 'ex1', outletId: 'o1' });
    expect(post.date).toEqual(day('2026-11-19'));
    expect(post.lines.map((l: any) => [l.accountId ?? l.accountKey, (l.debit ?? l.credit).toFixed(2), l.debit ? 'Dr' : 'Cr'])).toEqual([
      ['a-util', '62400.00', 'Dr'],
      ['BANK', '62400.00', 'Cr'],
    ]);
    expect(res).toMatchObject({ status: 'MATCHED', expenseId: 'ex1', journalId: 'je1' });
    expect(h.jls.filter((l) => l.bankLineId === line.id).map((l) => l.accountId)).toEqual(['a-bank']);
  });

  it('uses a booking date when given', async () => {
    const h = build();
    await h.svc.importCsv(auth, file(csv));

    await h.svc.createExpense(auth, h.bank[0].id, { category: 'utilities', paidTo: 'TNEB', date: '2026-11-25' });

    expect(h.expenses[0].date).toEqual(day('2026-11-25'));
    expect(h.posts[0].date).toEqual(day('2026-11-25'));
  });

  it('refuses an unknown category, a money-in line and a line that is already matched', async () => {
    const h = build();
    await h.svc.importCsv(auth, file(csv));
    await h.svc.importCsv(auth, file(['Date,Narration,Ref,Debit,Credit', '19/11/2026,DEPOSIT,,,100.00'].join('\n')));
    const [out, inflow] = h.bank;

    expect(codeOf(await h.svc.createExpense(auth, out.id, { category: 'nope', paidTo: 'x' }).catch((e) => e)).code).toBe('EXPENSE_CATEGORY_INVALID');
    expect(codeOf(await h.svc.createExpense(auth, inflow.id, { category: 'utilities', paidTo: 'x' }).catch((e) => e)).code).toBe('BANK_LINE_NOT_OUTFLOW');

    await h.svc.createExpense(auth, out.id, { category: 'utilities', paidTo: 'x' });
    expect(codeOf(await h.svc.createExpense(auth, out.id, { category: 'utilities', paidTo: 'x' }).catch((e) => e)).code).toBe('BANK_LINE_STATUS');
    expect(h.expenses).toHaveLength(1);
  });
});
