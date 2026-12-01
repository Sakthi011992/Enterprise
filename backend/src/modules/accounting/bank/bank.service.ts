import { Injectable, Logger, Optional } from '@nestjs/common';
import { BankLineStatus, BankStatementLine, JournalEntry, JournalLine, LedgerAccount, Prisma } from '@prisma/client';
import { randomUUID } from 'crypto';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { toDateOnly } from '../../../common/pricing/business-date';
import { AccountingConfigService } from '../../accounting-config/accounting-config.service';
import { AccountingSetupService } from '../../accounting-config/accounting-setup.service';
import { bankMatchScore, BankLineLike, bestMatches, isoDate, MatchCandidate, money, parseBankCsvDetailed } from '../accounting-math';
import { LedgerService } from '../ledger.service';
import {
  bankSideTotal,
  CLEARING_KEYS,
  ClearingKey,
  clearingFee,
  clearingHint,
  directionOf,
  hashRows,
  shiftDate,
  withinFeeLimit,
} from './bank-match';
import { BankRepository } from './bank.repository';
import { BankLinesQueryDto, CreateExpenseFromLineDto, MatchBankLineDto } from './dto/bank.dto';

export const MAX_BANK_CSV_BYTES = 2 * 1024 * 1024;
/** Statement lines are compared with ledger entries this many days either side. */
const MATCH_WINDOW_DAYS = 3;
/** A card/UPI settlement arrives up to this many days after the day close that put the money in clearing. */
const CLEARING_LOOKBACK_DAYS = 10;
const LIST_LIMIT = 500;
const MAX_SUGGESTIONS = 3;
const CLEARING_SUGGESTION_SCORE = 60;
const SUGGESTION_MIN_SCORE = 50;

type Tx = Prisma.TransactionClient;
type LineWithEntry = JournalLine & { entry: JournalEntry };

export interface BankSuggestion {
  journalLineId: string;
  score: number;
  narration: string;
  kind: 'DIRECT' | 'CLEARING';
  amount: string;
  date: string;
  entryNumber: string;
  /** CLEARING only: what the bank would be short of the clearing line. */
  fee?: string;
}

const lineLike = (l: BankStatementLine): BankLineLike => {
  const d = directionOf(l, 'STATEMENT');
  return { id: l.id, date: l.date, amount: d.amount, direction: d.direction, description: l.description, reference: l.reference };
};
const candidateLike = (l: LineWithEntry): MatchCandidate => {
  const d = directionOf(l, 'LEDGER');
  return { id: l.id, date: l.entry.date, amount: d.amount, direction: d.direction, narration: [l.entry.narration, l.memo].filter(Boolean).join(' '), reference: l.memo };
};

/** Bank statement import and reconciliation (PLAN 2.7). */
@Injectable()
export class BankService {
  private readonly logger = new Logger(BankService.name);

  constructor(
    private repo: BankRepository,
    private config: AccountingConfigService,
    private setup: AccountingSetupService,
    @Optional() private ledger?: LedgerService,
  ) {}

  private needLedger(): LedgerService {
    if (!this.ledger) throw apiError(503, 'LEDGER_UNAVAILABLE', 'The ledger is not available');
    return this.ledger;
  }

  private async bankAccount(tx: Tx, key: string): Promise<LedgerAccount> {
    const [acc] = await this.repo.accountsBySystemKeys(tx, [key]);
    if (!acc || acc.isGroup || acc.type !== 'ASSET') throw apiError(400, 'BANK_ACCOUNT_INVALID', `"${key}" is not a bank account`, { accountKey: key });
    return acc;
  }

  // ---------------------------------------------------------------------------------------------------- import

  /** Imports a statement CSV: new lines are saved (known ones counted as duplicates), then auto-matched. */
  async importCsv(auth: AuthUser, file: { buffer: Buffer } | undefined, accountKey = 'BANK') {
    if (!file?.buffer?.length) throw apiError(400, 'CSV_INVALID', 'Upload a CSV file');
    if (file.buffer.length > MAX_BANK_CSV_BYTES) throw apiError(400, 'CSV_INVALID', 'The file is larger than 2 MB');

    const parsed = parseBankCsvDetailed(file.buffer.toString('utf8'));
    await this.setup.ensureChart(auth.tenantId);
    const importId = randomUUID();
    const rows = hashRows(parsed.rows);

    const imported = await this.repo.transaction(async (tx) => {
      await this.bankAccount(tx, accountKey);
      const known = await this.repo.existingHashes(tx, rows.map((r) => r.hash));
      const fresh = rows.filter((r) => !known.has(r.hash));
      await this.repo.createLines(
        tx,
        fresh.map((r) => ({
          tenantId: auth.tenantId,
          importId,
          accountKey,
          date: toDateOnly(r.date),
          description: r.description,
          reference: r.reference,
          debit: r.debit,
          credit: r.credit,
          balance: r.balance,
          hash: r.hash,
        })),
      );
      return fresh.length;
    });

    let autoMatched = { direct: 0, clearing: 0 };
    if (imported > 0) {
      try {
        autoMatched = await this.autoMatch(auth, importId, accountKey);
      } catch (e) {
        this.logger.warn(`Bank import ${importId} saved but auto-match failed: ${(e as Error).message}`);
      }
    }
    return {
      importId,
      imported,
      duplicates: rows.length - imported,
      errors: parsed.errors,
      autoMatched,
    };
  }

  /** One-to-one matches against bank-account ledger lines, then card/UPI settlements against clearing lines. */
  async autoMatch(auth: AuthUser, importId: string, accountKey: string): Promise<{ direct: number; clearing: number }> {
    // Direct matches: database updates only, one transaction.
    const left = await this.repo.transaction(async (tx) => {
      const lines = (await this.repo.findLinesByImport(tx, importId)).filter((l) => l.status === 'UNMATCHED');
      if (!lines.length) return { direct: 0, remaining: [] as BankStatementLine[] };
      const acc = await this.bankAccount(tx, accountKey);
      const dates = lines.map((l) => l.date.getTime());
      const from = shiftDate(new Date(Math.min(...dates)), -MATCH_WINDOW_DAYS);
      const to = shiftDate(new Date(Math.max(...dates)), MATCH_WINDOW_DAYS);
      const candidates = await this.repo.openLines(tx, acc.id, from, to);
      const pairs = bestMatches(lines.map(lineLike), candidates.map(candidateLike));
      for (const p of pairs) {
        await this.repo.setBankLineId(tx, [p.candidateId], p.lineId);
        await this.repo.updateLine(tx, p.lineId, { status: 'MATCHED' });
      }
      const done = new Set(pairs.map((p) => p.lineId));
      return { direct: pairs.length, remaining: lines.filter((l) => !done.has(l.id)) };
    });

    // Settlements post a journal, so each gets its own transaction and a failure only skips that line.
    let clearing = 0;
    for (const line of left.remaining) {
      if (directionOf(line, 'STATEMENT').direction !== 'IN') continue;
      const hint = clearingHint(line.description);
      if (!hint.length) continue;
      try {
        const ok = await this.repo.transaction(async (tx) => {
          const pick = await this.pickClearing(tx, line, hint);
          if (!pick) return false;
          await this.settleClearing(tx, auth, line, [pick.line], pick.account);
          return true;
        });
        if (ok) clearing++;
      } catch (e) {
        this.logger.warn(`Auto-match of bank line ${line.id} skipped: ${(e as Error).message}`);
      }
    }
    return { direct: left.direct, clearing };
  }

  /** The one clearing line a settlement most plausibly clears; null when none fits or the choice is ambiguous. */
  private async pickClearing(tx: Tx, line: BankStatementLine, hint: ClearingKey[]): Promise<{ line: LineWithEntry; account: LedgerAccount } | null> {
    const bankAmount = directionOf(line, 'STATEMENT').amount;
    const accounts = await this.repo.accountsBySystemKeys(tx, hint);
    for (const key of hint) {
      const account = accounts.find((a) => a.systemKey === key);
      if (!account) continue;
      const open = await this.repo.openLines(tx, account.id, shiftDate(line.date, -CLEARING_LOOKBACK_DAYS), line.date, 'DEBIT');
      const fits = open
        .filter((l) => l.entry.source === 'DAY_CLOSE' && withinFeeLimit(l.debit, bankAmount))
        .map((l) => ({
          l,
          gap: Math.abs(Math.round((line.date.getTime() - l.entry.date.getTime()) / 86_400_000)),
          fee: money(l.debit).minus(bankAmount),
        }))
        .sort((a, b) => a.gap - b.gap || a.fee.comparedTo(b.fee));
      if (!fits.length) continue;
      if (fits.length > 1 && fits[0].gap === fits[1].gap && fits[0].fee.eq(fits[1].fee)) return null; // ambiguous: leave it to a person
      return { line: fits[0].l, account };
    }
    return null;
  }

  // ---------------------------------------------------------------------------------------------------- list

  async list(auth: AuthUser, q: BankLinesQueryDto) {
    await this.setup.ensureChart(auth.tenantId);
    return this.repo.transaction(async (tx) => {
      const lines = await this.repo.listLines(
        tx,
        { status: q.status as BankLineStatus | undefined, from: q.from ? toDateOnly(q.from) : undefined, to: q.to ? toDateOnly(q.to) : undefined },
        LIST_LIMIT,
      );
      const counts = await this.repo.countByStatus(tx);

      const suggestions = new Map<string, BankSuggestion[]>();
      const open = lines.filter((l) => l.status === 'UNMATCHED');
      for (const key of new Set(open.map((l) => l.accountKey))) {
        const group = open.filter((l) => l.accountKey === key);
        const [acc] = await this.repo.accountsBySystemKeys(tx, [key]);
        if (!acc) continue;
        const dates = group.map((l) => l.date.getTime());
        const candidates = await this.repo.openLines(tx, acc.id, shiftDate(new Date(Math.min(...dates)), -MATCH_WINDOW_DAYS), shiftDate(new Date(Math.max(...dates)), MATCH_WINDOW_DAYS));
        const byId = new Map(candidates.map((c) => [c.id, c]));
        for (const l of group) {
          const like = lineLike(l);
          const scored = candidates
            .map((c) => ({ c, score: bankMatchScore(like, candidateLike(c)) }))
            .filter((s) => s.score >= SUGGESTION_MIN_SCORE)
            .sort((a, b) => b.score - a.score)
            .slice(0, MAX_SUGGESTIONS)
            .map((s) => this.suggestion(byId.get(s.c.id)!, s.score, 'DIRECT'));
          suggestions.set(l.id, scored);
        }
      }
      for (const l of open) {
        const d = directionOf(l, 'STATEMENT');
        const hint = d.direction === 'IN' ? clearingHint(l.description) : [];
        if (!hint.length) continue;
        const accounts = await this.repo.accountsBySystemKeys(tx, hint);
        const extra: BankSuggestion[] = [];
        for (const a of accounts) {
          const cand = await this.repo.openLines(tx, a.id, shiftDate(l.date, -CLEARING_LOOKBACK_DAYS), l.date, 'DEBIT');
          for (const c of cand) {
            if (c.entry.source === 'DAY_CLOSE' && withinFeeLimit(c.debit, d.amount)) {
              extra.push(this.suggestion(c, CLEARING_SUGGESTION_SCORE, 'CLEARING', money(c.debit).minus(d.amount)));
            }
          }
        }
        extra.sort((a, b) => b.date.localeCompare(a.date));
        suggestions.set(l.id, [...(suggestions.get(l.id) ?? []), ...extra.slice(0, 2)]);
      }

      const matchedIds = lines.filter((l) => l.status === 'MATCHED').map((l) => l.id);
      const reconciled = await this.repo.linesReconciledWith(tx, matchedIds);
      const matches = new Map<string, { journalLineId: string; entryId: string; number: string; narration: string }[]>();
      for (const r of reconciled) {
        const arr = matches.get(r.bankLineId as string) ?? [];
        arr.push({ journalLineId: r.id, entryId: r.entryId, number: r.entry.number, narration: r.entry.narration });
        matches.set(r.bankLineId as string, arr);
      }

      return {
        data: lines.map((l) => this.view(l, suggestions.get(l.id) ?? [], matches.get(l.id) ?? [])),
        counts,
      };
    });
  }

  private suggestion(l: LineWithEntry, score: number, kind: 'DIRECT' | 'CLEARING', fee?: Prisma.Decimal): BankSuggestion {
    const amount = kind === 'CLEARING' ? money(l.debit) : directionOf(l, 'LEDGER').amount;
    return {
      journalLineId: l.id,
      score,
      narration: l.entry.narration,
      kind,
      amount: amount.toFixed(2),
      date: isoDate(l.entry.date),
      entryNumber: l.entry.number,
      ...(fee ? { fee: fee.toFixed(2) } : {}),
    };
  }

  private view(l: BankStatementLine, suggestions: BankSuggestion[] = [], matches: unknown[] = []) {
    const d = directionOf(l, 'STATEMENT');
    return {
      id: l.id,
      importId: l.importId,
      accountKey: l.accountKey,
      date: isoDate(l.date),
      description: l.description,
      reference: l.reference,
      debit: money(l.debit).toFixed(2),
      credit: money(l.credit).toFixed(2),
      balance: l.balance === null ? null : money(l.balance).toFixed(2),
      direction: d.direction,
      amount: d.amount.toFixed(2),
      status: l.status,
      suggestions,
      matches,
    };
  }

  // ---------------------------------------------------------------------------------------------------- match

  /**
   * Manual match. Either bank-account ledger lines whose bank-side amounts add up to the statement amount, or
   * clearing-account lines (Card / UPI clearing) for a settlement: a BANK_MATCH journal books the fee difference.
   */
  async match(auth: AuthUser, id: string, dto: MatchBankLineDto) {
    await this.setup.ensureChart(auth.tenantId);
    return this.repo.transaction(async (tx) => {
      const line = await this.requireLine(tx, id, ['UNMATCHED']);
      const picked = await this.repo.journalLinesByIds(tx, dto.journalLineIds);
      if (picked.length !== new Set(dto.journalLineIds).size) throw apiError(404, 'JOURNAL_LINE_NOT_FOUND', 'A selected ledger line was not found');
      if (picked.some((p) => p.bankLineId)) throw apiError(409, 'JOURNAL_LINE_TAKEN', 'A selected ledger line is already reconciled');
      const reversed = await this.repo.reversedEntryIds(tx, [...new Set(picked.map((p) => p.entryId))]);
      if (picked.some((p) => p.entry.reversalOfId || reversed.has(p.entryId))) {
        throw apiError(400, 'MATCH_INVALID', 'A selected ledger line belongs to a reversed journal');
      }

      const accountIds = [...new Set(picked.map((p) => p.accountId))];
      if (accountIds.length !== 1) throw apiError(400, 'MATCH_INVALID', 'Select ledger lines of a single account');
      const [account] = await this.repo.accountsByIds(tx, accountIds);
      const stmt = directionOf(line, 'STATEMENT');

      if (account?.systemKey === line.accountKey) {
        const signed = bankSideTotal(picked);
        const expected = stmt.direction === 'IN' ? stmt.amount : stmt.amount.neg();
        if (!signed.eq(expected)) {
          throw apiError(400, 'MATCH_AMOUNT_MISMATCH', 'The selected lines do not add up to the bank amount', {
            expected: expected.toFixed(2),
            actual: signed.toFixed(2),
          });
        }
        await this.repo.setBankLineId(tx, picked.map((p) => p.id), line.id);
        await this.repo.updateLine(tx, line.id, { status: 'MATCHED' });
      } else if (account?.systemKey && (CLEARING_KEYS as string[]).includes(account.systemKey)) {
        if (stmt.direction !== 'IN') throw apiError(400, 'MATCH_INVALID', 'A settlement must be money received');
        if (picked.some((p) => !money(p.debit).gt(0) || money(p.credit).gt(0))) {
          throw apiError(400, 'MATCH_INVALID', 'Select the clearing lines that were debited at day close');
        }
        await this.settleClearing(tx, auth, line, picked, account);
      } else {
        throw apiError(400, 'MATCH_ACCOUNT_INVALID', 'Select lines of the bank account, or of Card / UPI clearing');
      }
      return this.reload(tx, line.id);
    });
  }

  /** Posts the BANK_MATCH journal (Dr bank + Dr bank charges / Cr clearing) and reconciles every line involved. */
  private async settleClearing(tx: Tx, auth: AuthUser, line: BankStatementLine, picked: LineWithEntry[], clearing: LedgerAccount): Promise<void> {
    const ledger = this.needLedger();
    const bankAmount = directionOf(line, 'STATEMENT').amount;
    const cleared = picked.reduce((a, p) => a.plus(money(p.debit)), new Prisma.Decimal(0));
    const fee = clearingFee(cleared, bankAmount);
    const bankAcc = await this.bankAccount(tx, line.accountKey);

    const entry = await ledger.post(tx, {
      tenantId: auth.tenantId,
      outletId: picked[0].entry.outletId ?? auth.outletId,
      date: line.date,
      source: 'BANK_MATCH',
      sourceId: line.id,
      narration: `Bank settlement: ${line.description}`.slice(0, 200),
      lines: [
        { accountKey: line.accountKey, debit: bankAmount, memo: line.reference ?? undefined },
        ...(fee.gt(0) ? [{ accountKey: 'BANK_CHARGES', debit: fee, memo: 'Settlement fee' }] : []),
        { accountKey: clearing.systemKey as string, credit: cleared },
      ],
    });
    const posted = await this.repo.linesOfEntry(tx, entry.id);
    const bankJl = posted.find((p) => p.accountId === bankAcc.id && money(p.debit).gt(0));
    await this.repo.setBankLineId(tx, [...picked.map((p) => p.id), ...(bankJl ? [bankJl.id] : [])], line.id);
    await this.repo.updateLine(tx, line.id, { status: 'MATCHED' });
  }

  /** Undo a match (or an ignore). A BANK_MATCH journal made by the match is reversed. */
  async unmatch(auth: AuthUser, id: string) {
    return this.repo.transaction(async (tx) => {
      const line = await this.requireLine(tx, id, ['MATCHED', 'IGNORED']);
      if (line.status === 'MATCHED') {
        const entry = await this.repo.findBankMatchEntry(tx, line.id);
        if (entry) {
          await this.needLedger().reverse(tx, entry.id, `Bank line unmatched: ${line.description}`.slice(0, 200));
          // Free the (source, sourceId) key so the line can be matched again.
          await this.repo.retagEntry(tx, entry.id, `${line.id}#unmatched-${Date.now()}`);
        }
        await this.repo.clearBankLineId(tx, line.id);
      }
      await this.repo.updateLine(tx, line.id, { status: 'UNMATCHED' });
      return this.reload(tx, line.id);
    });
  }

  async ignore(auth: AuthUser, id: string) {
    return this.repo.transaction(async (tx) => {
      const line = await this.requireLine(tx, id, ['UNMATCHED']);
      await this.repo.updateLine(tx, line.id, { status: 'IGNORED' });
      return this.reload(tx, line.id);
    });
  }

  /**
   * A money-out line with no ledger counterpart becomes an expense paid from the bank: the Expense row, its EXPENSE
   * journal (Dr the category account / Cr bank), and the line matched to that journal's bank line. The expense
   * module is A-C's; this writes the same rows directly so the planner can route it through A-C's service later.
   */
  async createExpense(auth: AuthUser, id: string, dto: CreateExpenseFromLineDto) {
    const ledger = this.needLedger();
    await this.setup.ensureChart(auth.tenantId);
    const cfg = await this.config.get(auth.tenantId);
    const category = cfg.expenseCategories.find((c) => c.key === dto.category);
    if (!category || !category.accountId) throw apiError(400, 'EXPENSE_CATEGORY_INVALID', 'Unknown expense category', { category: dto.category });

    return this.repo.transaction(async (tx) => {
      const line = await this.requireLine(tx, id, ['UNMATCHED']);
      const stmt = directionOf(line, 'STATEMENT');
      if (stmt.direction !== 'OUT') throw apiError(400, 'BANK_LINE_NOT_OUTFLOW', 'Only money paid out can become an expense');
      const bankAcc = await this.bankAccount(tx, line.accountKey);
      const date = dto.date ? toDateOnly(dto.date) : line.date;

      const expense = await this.repo.createExpense(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date,
        category: category.key,
        paidTo: dto.paidTo.trim(),
        amount: stmt.amount,
        gstAmount: new Prisma.Decimal(0),
        paidFrom: 'BANK',
        reference: line.reference,
        notes: `From bank statement: ${line.description}`.slice(0, 500),
        createdById: auth.userId,
      });
      const entry = await ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date,
        source: 'EXPENSE',
        sourceId: expense.id,
        narration: `${category.name}: ${dto.paidTo.trim()}`.slice(0, 200),
        lines: [
          { accountId: category.accountId, debit: stmt.amount, memo: dto.paidTo.trim() },
          { accountKey: line.accountKey, credit: stmt.amount, memo: line.reference ?? undefined },
        ],
      });
      const posted = await this.repo.linesOfEntry(tx, entry.id);
      const bankJl = posted.find((p) => p.accountId === bankAcc.id && money(p.credit).gt(0));
      if (bankJl) await this.repo.setBankLineId(tx, [bankJl.id], line.id);
      await this.repo.updateLine(tx, line.id, { status: 'MATCHED' });
      return { ...(await this.reload(tx, line.id)), expenseId: expense.id, journalId: entry.id };
    });
  }

  // ---------------------------------------------------------------------------------------------------- helpers

  private async requireLine(tx: Tx, id: string, allowed: BankLineStatus[]): Promise<BankStatementLine> {
    const line = await this.repo.findLine(tx, id);
    if (!line) throw apiError(404, 'BANK_LINE_NOT_FOUND', 'Bank line not found');
    if (!allowed.includes(line.status)) {
      throw apiError(409, 'BANK_LINE_STATUS', `This bank line is ${line.status.toLowerCase()}`, { status: line.status });
    }
    return line;
  }

  private async reload(tx: Tx, id: string) {
    const line = await this.repo.findLine(tx, id);
    const matches = (await this.repo.linesReconciledWith(tx, [id])).map((r) => ({
      journalLineId: r.id,
      entryId: r.entryId,
      number: r.entry.number,
      narration: r.entry.narration,
    }));
    return this.view(line as BankStatementLine, [], matches);
  }
}
