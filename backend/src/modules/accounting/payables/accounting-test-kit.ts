/**
 * Shared fakes for the Phase 7 A-C specs: an in-memory stand-in for A-B's LedgerService (post/reverse with the same
 * idempotency, balance and lock rules the specs rely on). Not a spec file; no jest API, so the production build can compile it.
 */
import { Prisma } from '@prisma/client';
import { apiError } from '../../../common/filters/api-error';
import { assertBalanced } from '../accounting-math';

export const D = (v: number | string) => new Prisma.Decimal(v);
export const dateOnly = (iso: string) => new Date(`${iso}T00:00:00.000Z`);

export const auth: any = {
  userId: 'u1', username: 'riya', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'accountant', role: 'USER',
  permissions: {
    'accounting.payables': { level: 'EDIT', limit: null },
    'accounting.expenses': { level: 'EDIT', limit: null },
    'accounting.receivables': { level: 'EDIT', limit: null },
  },
};

export const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details, raw: e };
  }
  throw new Error('expected the call to fail');
};

export interface FakeEntry {
  id: string;
  seq: number;
  tenantId: string;
  outletId?: string | null;
  date: Date;
  source: string;
  sourceId: string | null;
  narration: string;
  reversalOfId: string | null;
  lines: { accountId: string; debit: Prisma.Decimal; credit: Prisma.Decimal; partyType: string | null; partyId: string | null; memo: string | null }[];
}

/** accountKey `X` resolves to account id `acc:X`. Dates in `lockedDates` (YYYY-MM-DD) raise DAY_LOCKED. */
export class FakeLedger {
  entries: FakeEntry[] = [];
  lockedDates = new Set<string>();
  private seq = 0;

  post = async (_tx: unknown, input: any): Promise<FakeEntry> => {
    const iso = (input.date as Date).toISOString().slice(0, 10);
    if (this.lockedDates.has(iso)) throw apiError(409, 'DAY_LOCKED', `${iso} is locked`);
    if (input.sourceId) {
      const dup = this.entries.find((e) => e.source === input.source && e.sourceId === input.sourceId);
      if (dup) return dup;
    }
    assertBalanced(input.lines.map((l: any) => ({ debit: l.debit, credit: l.credit })));
    this.seq += 1;
    const entry: FakeEntry = {
      id: `je${this.seq}`,
      seq: this.seq,
      tenantId: input.tenantId,
      outletId: input.outletId ?? null,
      date: input.date,
      source: input.source,
      sourceId: input.sourceId ?? null,
      narration: input.narration,
      reversalOfId: null,
      lines: input.lines.map((l: any) => ({
        accountId: l.accountId ?? `acc:${l.accountKey}`,
        debit: l.debit ?? D(0),
        credit: l.credit ?? D(0),
        partyType: l.partyType ?? null,
        partyId: l.partyId ?? null,
        memo: l.memo ?? null,
      })),
    };
    this.entries.push(entry);
    return entry;
  };

  /** Like A-B's: the reversal keeps the source, the original's (source, sourceId) is retired so a new post works. */
  reverse = async (_tx: unknown, entryId: string, reason: string, _opts?: unknown): Promise<FakeEntry> => {
    const orig = this.entries.find((e) => e.id === entryId);
    if (!orig) throw apiError(404, 'JOURNAL_NOT_FOUND', 'Journal not found');
    if (orig.reversalOfId) throw apiError(409, 'JOURNAL_IS_REVERSAL', 'A reversal cannot be reversed');
    if (this.entries.some((e) => e.reversalOfId === entryId)) throw apiError(409, 'ALREADY_REVERSED', 'Already reversed');
    if (this.lockedDates.has(orig.date.toISOString().slice(0, 10))) throw apiError(409, 'DAY_LOCKED', 'locked');
    this.seq += 1;
    const entry: FakeEntry = {
      ...orig,
      id: `je${this.seq}`,
      seq: this.seq,
      sourceId: `${orig.sourceId ?? orig.id}#rev`,
      narration: `Reversal: ${reason}`,
      reversalOfId: entryId,
      lines: orig.lines.map((l) => ({ ...l, debit: l.credit, credit: l.debit })),
    };
    if (orig.sourceId) orig.sourceId = `${orig.sourceId}~reversed~${orig.id}`;
    this.entries.push(entry);
    return entry;
  };

  findBySource = async (_tx: unknown, _tenantId: string, source: string, sourceId: string): Promise<FakeEntry | null> =>
    this.entries.find((e) => e.source === source && e.sourceId === sourceId) ?? null;

  reverseBySource = async (tx: unknown, tenantId: string, source: string, sourceId: string, reason: string, opts?: unknown) => {
    const e = await this.findBySource(tx, tenantId, source, sourceId);
    return e ? this.reverse(tx, e.id, reason, opts) : null;
  };

  private counters: Record<string, number> = {};
  nextDocNumber = async (_tx: unknown, _tenantId: string, key: string) => `${key}-${String((this.counters[key] = (this.counters[key] ?? 0) + 1)).padStart(4, '0')}`;

  /** Net balance (debit - credit) of an account key over all entries. */
  balance(key: string): Prisma.Decimal {
    return this.entries.reduce(
      (s, e) => e.lines.filter((l) => l.accountId === `acc:${key}`).reduce((t, l) => t.plus(l.debit).minus(l.credit), s),
      D(0),
    );
  }

  /** Live (non-reversed, non-reversal) entries of a source. */
  live(source: string): FakeEntry[] {
    const reversed = new Set(this.entries.map((e) => e.reversalOfId).filter(Boolean));
    return this.entries.filter((e) => e.source === source && !e.reversalOfId && !reversed.has(e.id));
  }
}

/** AccountingHooks stand-in: `assertOpen` refuses the ledger's locked dates with DAY_LOCKED, like A-B's. */
export const lockHooks = (ledger: FakeLedger): any => ({
  assertOpen: async (_outletId: string, d: Date) => {
    const iso = d.toISOString().slice(0, 10);
    if (ledger.lockedDates.has(iso)) throw apiError(409, 'DAY_LOCKED', `${iso} is locked`);
  },
});

/** 1 Dec 2026, 15:30 in Kolkata (business date 2026-12-01). */
export const NOW = new Date('2026-12-01T10:00:00.000Z');
export const FAKE_TIMER_OPTIONS = {
  now: NOW,
  doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'],
} as const;

export const cashierAuth: any = {
  ...auth,
  userId: 'u2',
  personaKey: 'cashier',
  permissions: {
    'accounting.expenses': { level: 'LIMITED', limit: null },
    'accounting.receivables': { level: 'LIMITED', limit: null },
  },
};

/** PermissionsService.check, over the grants on the user. */
export const fakePermissions: any = {
  check: (user: any, key: string, min: string) => {
    const order = ['NONE', 'VIEW', 'REQUEST', 'LIMITED', 'APPROVE', 'EDIT'];
    return order.indexOf(user.permissions?.[key]?.level ?? 'NONE') >= order.indexOf(min);
  },
};

/** In-memory CashRepository. */
export class FakeCashRepo {
  movements: any[] = [];
  accounts = ['CASH', 'SUSPENSE', 'CUSTOMER_DEPOSITS', 'PETTY_CASH', 'SALES_OTHER'].map((k) => ({ id: `acc:${k}`, systemKey: k, isGroup: false, active: true }));
  transaction = async <T>(fn: (tx: any) => Promise<T>) => fn({});
  outletTimezone = async () => 'Asia/Kolkata';
  findAccountByKey = async (k: string) => this.accounts.find((a) => a.systemKey === k) ?? null;
  createMovement = async (_tx: unknown, data: any) => {
    const row = { id: `m${this.movements.length + 1}`, createdAt: new Date(), ...data };
    this.movements.push(row);
    return row;
  };
  listForDate = async (outletId: string, d: Date) =>
    this.movements.filter((m) => m.outletId === outletId && m.businessDate.getTime() === d.getTime());
}
