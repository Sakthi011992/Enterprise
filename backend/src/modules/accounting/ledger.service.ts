import { Injectable } from '@nestjs/common';
import { JournalEntry, JournalLine, JournalSource } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';
import { AccountingSetupService } from '../accounting-config/accounting-setup.service';
import { assertBalanced, isoDate, money, MoneyInput } from './accounting-math';
import { AccountingRepository, AccountRow, Tx } from './accounting.repository';

export type JournalEntryWithLines = JournalEntry & { lines: JournalLine[] };

export interface PostLineInput {
  /** systemKey of the account ("CASH", "AP", ...). Give exactly one of accountKey / accountId. */
  accountKey?: string;
  accountId?: string;
  debit?: MoneyInput;
  credit?: MoneyInput;
  partyType?: 'VENDOR' | 'CUSTOMER';
  partyId?: string;
  memo?: string;
}

export interface PostJournalInput {
  tenantId: string;
  outletId?: string | null;
  /** The accounting date: a date-only Date or 'YYYY-MM-DD'. */
  date: Date | string;
  source: JournalSource;
  /** Natural key of the thing being posted (dayClose id, bill id, ...). Posting the same (source, sourceId) again returns the first entry. */
  sourceId?: string | null;
  narration: string;
  lines: PostLineInput[];
  createdById?: string | null;
}

/**
 * Sources that may post (and be reversed) on a locked day: the day close itself, the stock journals it triggers,
 * and bank-settlement matches (statement lines mostly fall on locked days; a settlement is not a sale).
 * Phase 8 H-C: TIP_PAYOUT (the weekly tips lock is dated the week's last day, which is usually already day-closed).
 */
export const LOCK_EXEMPT_SOURCES: readonly JournalSource[] = ['DAY_CLOSE', 'COGS', 'WASTAGE', 'BANK_MATCH', 'TIP_PAYOUT'];

const KEY_CACHE_MS = 60_000;

/** Date-only (UTC midnight) value of a Date or 'YYYY-MM-DD'. */
export function toLedgerDate(v: Date | string): Date {
  return new Date(`${isoDate(v)}T00:00:00.000Z`);
}

/** 409 DAY_LOCKED for a date-only value. */
export function dayLockedError(date: Date | string) {
  const iso = isoDate(date);
  return apiError(409, 'DAY_LOCKED', `${iso} is locked`, { date: iso });
}

/** "JV-000123". */
export function journalNumber(n: number): string {
  return `JV-${String(n).padStart(6, '0')}`;
}

function nextJournalNumber(last: string | null): string {
  const m = last ? /^JV-(\d+)$/.exec(last) : null;
  return journalNumber(m ? Number(m[1]) + 1 : 1);
}

/** Per-tenant journal posting (PLAN 2.5). All writes run in the caller's transaction. */
@Injectable()
export class LedgerService {
  private keyCache = new Map<string, { at: number; ids: Map<string, string> }>();

  constructor(
    private repo: AccountingRepository,
    private setup: AccountingSetupService,
  ) {}

  /**
   * Posts a balanced journal.
   * - Idempotent on (source, sourceId): when an entry for that pair exists it is returned untouched (nothing is
   *   re-validated or re-checked). A reversed entry has its sourceId retired, so a source can be posted again after
   *   `reverse` (edit = reverse + post).
   * - `accountKey` is resolved through the system key (cached per tenant); group and inactive accounts are refused
   *   (`ACCOUNT_IS_GROUP`, `ACCOUNT_INACTIVE`, unknown: `ACCOUNT_NOT_FOUND`, all 400).
   * - `assertBalanced` (`JOURNAL_UNBALANCED` 400).
   * - Every source except DAY_CLOSE / COGS / WASTAGE / BANK_MATCH / TIP_PAYOUT refuses a locked day (`DAY_LOCKED` 409). A journal without an
   *   outletId is refused when any outlet of the tenant has the date locked.
   * - Numbered JV-000001 per tenant. The numbering lock is an advisory transaction lock, so concurrent posts queue
   *   instead of clashing; the unique index (tenantId, number) remains the safety net.
   */
  async post(tx: Tx, input: PostJournalInput): Promise<JournalEntryWithLines> {
    const { tenantId } = input;
    for (const [i, l] of input.lines.entries()) {
      if (!!l.accountKey === !!l.accountId) {
        throw apiError(400, 'JOURNAL_LINE_ACCOUNT', `Line ${i + 1} needs exactly one of accountKey or accountId`, { line: i + 1 });
      }
    }
    await this.setup.ensureChart(tenantId);
    const date = toLedgerDate(input.date);
    const sourceId = input.sourceId ?? null;

    await this.repo.lockJournalNumbering(tx, tenantId);
    if (sourceId) {
      const existing = await this.repo.findEntryBySource(tx, tenantId, input.source, sourceId);
      if (existing) return existing;
    }

    assertBalanced(input.lines);
    const accountIds = await this.resolveAccounts(tx, tenantId, input.lines);

    if (!LOCK_EXEMPT_SOURCES.includes(input.source)) {
      await this.assertDateOpen(tenantId, input.outletId ?? null, date, tx);
    }

    const number = nextJournalNumber(await this.repo.lastJournalNumber(tx, tenantId));
    return this.repo.createEntry(tx, {
      tenantId,
      outletId: input.outletId ?? null,
      number,
      date,
      source: input.source,
      sourceId,
      narration: input.narration,
      reversalOfId: null,
      createdById: input.createdById ?? null,
      lines: input.lines.map((l, i) => ({
        accountId: accountIds[i],
        debit: money(l.debit),
        credit: money(l.credit),
        partyType: l.partyType ?? null,
        partyId: l.partyId ?? null,
        memo: l.memo ?? null,
      })),
    });
  }

  /**
   * Posts the mirror image of an entry (debits and credits swapped), dated like the original unless `opts.date` is
   * given, and links it with `reversalOfId`. Journals are immutable, so this is the only way to undo one.
   * - 404 `JOURNAL_NOT_FOUND`; 409 `ALREADY_REVERSED`; 409 `JOURNAL_IS_REVERSAL` (a reversal cannot be
   *   reversed); 409 `JOURNAL_RECONCILED` when a line is matched to a bank line.
   * - A locked day refuses the reversal (`DAY_LOCKED`) except for DAY_CLOSE / COGS / WASTAGE / BANK_MATCH / TIP_PAYOUT entries.
   * - The reversal keeps the original's source; its sourceId is `${original.sourceId ?? original.id}#rev-${number}`.
   * - The original's (source, sourceId) is retagged `<sourceId>~reversed~<number>`: the schema's unique index on
   *   (tenantId, source, sourceId) allows one row per pair, so this is what lets a fresh `post()` with the original
   *   pair create a NEW entry (post -> reverse -> post). A reversed entry is therefore never returned by idempotency.
   */
  async reverse(tx: Tx, entryId: string, reason: string, opts: { date?: Date | string; createdById?: string | null } = {}): Promise<JournalEntryWithLines> {
    const entry = await this.repo.findEntryById(entryId, tx);
    if (!entry) throw apiError(404, 'JOURNAL_NOT_FOUND', 'Journal not found');
    await this.repo.lockJournalNumbering(tx, entry.tenantId);
    if (entry.reversalOfId) throw apiError(409, 'JOURNAL_IS_REVERSAL', 'A reversal cannot be reversed');
    if (await this.repo.findReversalOf(tx, entry.tenantId, entry.id)) {
      throw apiError(409, 'ALREADY_REVERSED', 'This journal is already reversed');
    }
    if (entry.lines.some((l) => l.bankLineId)) {
      throw apiError(409, 'JOURNAL_RECONCILED', 'This journal is matched to a bank line; unmatch it first');
    }
    const date = opts.date ? toLedgerDate(opts.date) : entry.date;
    if (!LOCK_EXEMPT_SOURCES.includes(entry.source)) {
      await this.assertDateOpen(entry.tenantId, entry.outletId, date, tx);
    }

    const number = nextJournalNumber(await this.repo.lastJournalNumber(tx, entry.tenantId));
    const reversal = await this.repo.createEntry(tx, {
      tenantId: entry.tenantId,
      outletId: entry.outletId,
      number,
      date,
      source: entry.source,
      sourceId: `${entry.sourceId ?? entry.id}#rev-${entry.number}`,
      narration: `Reversal of ${entry.number}: ${reason}`,
      reversalOfId: entry.id,
      createdById: opts.createdById ?? null,
      lines: entry.lines.map((l) => ({
        accountId: l.accountId,
        debit: l.credit,
        credit: l.debit,
        partyType: l.partyType,
        partyId: l.partyId,
        memo: l.memo,
      })),
    });
    if (entry.sourceId) await this.repo.retireSourceId(tx, entry.id, `${entry.sourceId}~reversed~${entry.number}`);
    return reversal;
  }

  /** Reverses the live entry of (source, sourceId); null when there is none (never posted, or already reversed). */
  async reverseBySource(
    tx: Tx,
    tenantId: string,
    source: JournalSource,
    sourceId: string,
    reason: string,
    opts: { date?: Date | string; createdById?: string | null } = {},
  ): Promise<JournalEntryWithLines | null> {
    const entry = await this.repo.findEntryBySource(tx, tenantId, source, sourceId);
    return entry ? this.reverse(tx, entry.id, reason, opts) : null;
  }

  /** The live entry of (source, sourceId), or null. */
  findBySource(tx: Tx, tenantId: string, source: JournalSource, sourceId: string): Promise<JournalEntryWithLines | null> {
    return this.repo.findEntryBySource(tx, tenantId, source, sourceId);
  }

  /** "BILL-0042" / "VP-0019": the next number of a per-tenant document series (DocumentCounter key `BILL` or `VP`). */
  async nextDocNumber(tx: Tx, tenantId: string, key: 'BILL' | 'VP'): Promise<string> {
    const n = await this.repo.nextCounter(tx, tenantId, key);
    return `${key}-${String(n).padStart(4, '0')}`;
  }

  /** A day is locked when the outlet's Z DayClose for that date has `lockedAt`. */
  isLocked(outletId: string, date: Date | string, tx?: Tx): Promise<boolean> {
    return this.repo.isDayLocked(outletId, toLedgerDate(date), tx);
  }

  /** Throws 409 DAY_LOCKED. Without an outlet, any locked outlet of the tenant counts. */
  async assertDateOpen(tenantId: string, outletId: string | null, date: Date | string, tx?: Tx): Promise<void> {
    const d = toLedgerDate(date);
    const locked = outletId ? await this.repo.isDayLocked(outletId, d, tx) : await this.repo.isAnyDayLocked(tenantId, d, tx);
    if (locked) throw dayLockedError(d);
  }

  /** Account id of a system key for the tenant (cached 60 s); `ACCOUNT_NOT_FOUND` when the chart lacks it. */
  async accountIdOf(tenantId: string, accountKey: string, tx?: Tx): Promise<string> {
    const ids = await this.keyMap(tenantId, tx);
    const id = ids.get(accountKey);
    if (id) return id;
    const fresh = await this.keyMap(tenantId, tx, true);
    const again = fresh.get(accountKey);
    if (!again) throw apiError(400, 'ACCOUNT_NOT_FOUND', `No account with system key ${accountKey}`, { accountKey });
    return again;
  }

  private async keyMap(tenantId: string, tx?: Tx, force = false): Promise<Map<string, string>> {
    const hit = this.keyCache.get(tenantId);
    if (hit && !force && Date.now() - hit.at < KEY_CACHE_MS) return hit.ids;
    const rows = await this.repo.accountsWithSystemKey(tenantId, tx);
    const ids = new Map<string, string>();
    for (const r of rows) if (r.systemKey) ids.set(r.systemKey, r.id);
    this.keyCache.set(tenantId, { at: Date.now(), ids });
    return ids;
  }

  /** Account ids for the lines, in order; rejects unknown, group and inactive accounts. */
  private async resolveAccounts(tx: Tx, tenantId: string, lines: PostLineInput[]): Promise<string[]> {
    const ids: string[] = [];
    for (const l of lines) ids.push(l.accountId ?? (await this.accountIdOf(tenantId, l.accountKey as string, tx)));
    const rows = await this.repo.accountsByIds(tenantId, [...new Set(ids)], tx);
    const byId = new Map<string, AccountRow>(rows.map((r) => [r.id, r]));
    ids.forEach((id, i) => {
      const a = byId.get(id);
      const label = lines[i].accountKey ?? id;
      if (!a) throw apiError(400, 'ACCOUNT_NOT_FOUND', `Account ${label} not found`, { line: i + 1 });
      if (a.isGroup) throw apiError(400, 'ACCOUNT_IS_GROUP', `${a.code} ${a.name} is a group account; post to one of its accounts`, { line: i + 1, accountId: a.id });
      if (!a.active) throw apiError(400, 'ACCOUNT_INACTIVE', `${a.code} ${a.name} is inactive`, { line: i + 1, accountId: a.id });
    });
    return ids;
  }
}
