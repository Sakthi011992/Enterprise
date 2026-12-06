import { Injectable } from '@nestjs/common';
import { JournalEntry, JournalLine, JournalSource, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { buildMeta } from '../../common/dto/pagination.dto';
import { isoDate, money } from './accounting-math';
import { AccountingRepository, AccountRow, Tx } from './accounting.repository';
import { BookScope } from './book';
import { LedgerService, PostLineInput, toLedgerDate } from './ledger.service';
import { CreateJournalDto, JournalsQueryDto, OpeningBalancesDto, ReverseJournalDto } from './dto/ledger.dto';

/** Sources whose journals the accountant may reverse from the ledger screen. The others have their own screens (or unlock). */
export const API_REVERSIBLE_SOURCES: readonly JournalSource[] = ['MANUAL', 'OPENING'];

/** Fixed sourceId of the tenant's opening-balance journal: the (source, sourceId) unique makes it once per tenant. */
export const OPENING_SOURCE_ID = 'OPENING';

const ATTEMPTS = 3;

/** True for a unique violation on the journal number: another transaction took the same number. */
export function isJournalNumberClash(e: unknown): boolean {
  const err = e as { code?: string; meta?: { target?: unknown } };
  if (err?.code !== 'P2002') return false;
  const target = err.meta?.target;
  return Array.isArray(target) ? target.includes('number') : String(target ?? '').includes('number');
}

type EntryWithLines = JournalEntry & { lines: JournalLine[] };

/** Manual journals, reversals and the opening balances. */
@Injectable()
export class JournalsService {
  constructor(
    private repo: AccountingRepository,
    private ledger: LedgerService,
  ) {}

  /** GET /accounting/journals */
  async list(q: JournalsQueryDto, auth: Pick<AuthUser, 'tenantId'>, book?: BookScope) {
    const { rows, total } = await this.repo.listEntries(
      auth.tenantId,
      {
        ...(q.source ? { source: q.source as JournalSource } : {}),
        ...(q.from ? { from: toLedgerDate(q.from) } : {}),
        ...(q.to ? { to: toLedgerDate(q.to) } : {}),
        ...(q.outletId ? { outletId: q.outletId } : {}),
        ...(book ? { book } : {}),
      },
      (q.page - 1) * q.limit,
      q.limit,
    );
    const reversed = await this.repo.reversedIdsAmong(auth.tenantId, rows.map((r) => r.id));
    return { data: rows.map((r) => summary(r, reversed.has(r.id))), meta: buildMeta(total, q.page, q.limit) };
  }

  /** GET /accounting/journals/:id: the entry with its lines (account code and name included). */
  async get(id: string, auth: Pick<AuthUser, 'tenantId'>) {
    const entry = await this.repo.findEntryById(id);
    if (!entry || entry.tenantId !== auth.tenantId) throw apiError(404, 'JOURNAL_NOT_FOUND', 'Journal not found');
    return this.detail(entry, auth.tenantId);
  }

  /**
   * POST /accounting/journals: a manual journal (source MANUAL, no sourceId, so many are allowed).
   * `JOURNAL_UNBALANCED` 400, `DAY_LOCKED` 409 when the date is locked for the outlet (or any outlet without one).
   */
  async create(dto: CreateJournalDto, auth: Pick<AuthUser, 'tenantId' | 'userId'>) {
    const lines: PostLineInput[] = dto.lines.map((l) => ({
      accountId: l.accountId,
      debit: l.debit,
      credit: l.credit,
      partyType: l.partyType,
      partyId: l.partyId,
      memo: l.memo,
    }));
    const entry = await this.withRetry((tx) =>
      this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: dto.outletId ?? null,
        date: dto.date,
        source: 'MANUAL',
        narration: dto.narration.trim(),
        lines,
        createdById: auth.userId,
      }),
    );
    return this.detail(entry, auth.tenantId);
  }

  /** POST /accounting/journals/:id/reverse: only MANUAL and OPENING journals (`JOURNAL_NOT_REVERSIBLE` 409 otherwise). */
  async reverse(id: string, dto: ReverseJournalDto, auth: Pick<AuthUser, 'tenantId' | 'userId'>) {
    const existing = await this.repo.findEntryById(id);
    if (!existing || existing.tenantId !== auth.tenantId) throw apiError(404, 'JOURNAL_NOT_FOUND', 'Journal not found');
    if (!API_REVERSIBLE_SOURCES.includes(existing.source)) {
      throw apiError(409, 'JOURNAL_NOT_REVERSIBLE', 'Reverse this from the screen that created it (day close: unlock the day)', { source: existing.source });
    }
    const entry = await this.withRetry((tx) => this.ledger.reverse(tx, id, dto.reason.trim(), { createdById: auth.userId }));
    return this.detail(entry, auth.tenantId);
  }

  /**
   * POST /accounting/opening-balances: one OPENING journal per tenant (`OPENING_EXISTS` 409; reversing it frees the
   * slot). The lines are the account balances at the books' start; when they do not balance, the difference goes to
   * the "Opening balances" account (3010) so the journal always balances.
   */
  async openingBalances(dto: OpeningBalancesDto, auth: Pick<AuthUser, 'tenantId' | 'userId'>) {
    const lines = dto.lines
      .map((l) => ({ accountId: l.accountId, debit: money(l.debit), credit: money(l.credit), partyType: l.partyType, partyId: l.partyId, memo: 'Opening balance' }))
      .filter((l) => l.debit.gt(0) || l.credit.gt(0));
    if (lines.length === 0) throw apiError(400, 'VALIDATION_FAILED', 'Enter at least one balance', { field: 'lines' });
    if (lines.some((l) => l.debit.gt(0) && l.credit.gt(0))) {
      throw apiError(400, 'JOURNAL_UNBALANCED', 'A line cannot have both a debit and a credit');
    }

    const entry = await this.withRetry(async (tx) => {
      if (await this.ledger.findBySource(tx, auth.tenantId, 'OPENING', OPENING_SOURCE_ID)) {
        throw apiError(409, 'OPENING_EXISTS', 'Opening balances were already entered; reverse that journal to enter them again');
      }
      const net = lines.reduce((a, l) => a.plus(money(l.debit)).minus(money(l.credit)), new Prisma.Decimal(0));
      const plug: PostLineInput[] = net.isZero()
        ? []
        : [{ accountKey: 'OPENING', ...(net.gt(0) ? { credit: net } : { debit: net.neg() }), memo: 'Balancing figure' }];
      const all: PostLineInput[] = [...lines, ...plug];
      return this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: null,
        date: dto.date,
        source: 'OPENING',
        sourceId: OPENING_SOURCE_ID,
        narration: `Opening balances as of ${isoDate(dto.date)}`,
        lines: all,
        createdById: auth.userId,
      });
    });
    return this.detail(entry, auth.tenantId);
  }

  /** Runs `fn` in a transaction, retrying when another transaction took the same journal number (P2002). */
  private async withRetry<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    for (let attempt = 1; ; attempt++) {
      try {
        return await this.repo.transaction(fn);
      } catch (e) {
        if (attempt < ATTEMPTS && isJournalNumberClash(e)) continue;
        throw e;
      }
    }
  }

  private async detail(entry: EntryWithLines, tenantId: string) {
    const accounts = await this.repo.accountsByIds(tenantId, [...new Set(entry.lines.map((l) => l.accountId))]);
    const byId = new Map<string, AccountRow>(accounts.map((a) => [a.id, a]));
    const reversal = await this.repo.reversedIdsAmong(tenantId, [entry.id]);
    return {
      ...summary(entry, reversal.has(entry.id)),
      lines: entry.lines.map((l) => ({
        id: l.id,
        accountId: l.accountId,
        accountCode: byId.get(l.accountId)?.code ?? null,
        accountName: byId.get(l.accountId)?.name ?? null,
        debit: money(l.debit).toFixed(2),
        credit: money(l.credit).toFixed(2),
        partyType: l.partyType,
        partyId: l.partyId,
        memo: l.memo,
        bankLineId: l.bankLineId,
      })),
    };
  }
}

function summary(e: EntryWithLines, reversed: boolean) {
  const debit = e.lines.reduce((a, l) => a.plus(money(l.debit)), new Prisma.Decimal(0));
  return {
    id: e.id,
    number: e.number,
    date: isoDate(e.date),
    source: e.source,
    sourceId: e.sourceId,
    outletId: e.outletId,
    narration: e.narration,
    reversalOfId: e.reversalOfId,
    reversed,
    total: debit.toFixed(2),
    lineCount: e.lines.length,
    createdById: e.createdById,
    createdAt: e.createdAt.toISOString(),
  };
}
