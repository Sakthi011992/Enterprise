import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { buildMeta } from '../../common/dto/pagination.dto';
import { AccountingSetupService } from '../accounting-config/accounting-setup.service';
import { AccountBalance, AccountRef, isoDate, money, plFrom, ProfitAndLoss, trialBalance } from './accounting-math';
import { AccountingRepository, AccountRow } from './accounting.repository';
import { BookScope } from './book';
import { isDebitNormal } from './chart.service';
import { toLedgerDate } from './ledger.service';
import { LedgerQueryDto, PlQueryDto, TrialBalanceQueryDto } from './dto/ledger.dto';

const ZERO = new Prisma.Decimal(0);
const DAY_MS = 86_400_000;

/** "company" | "outlet:<id>" as the client sent it; null when no book was applied (internal callers). */
export function bookLabel(book?: BookScope): string | null {
  return book ? (book.kind === 'company' ? 'company' : `outlet:${book.outletId}`) : null;
}

const ref = (a: AccountRow): AccountRef => ({ id: a.id, code: a.code, name: a.name, systemKey: a.systemKey });

function shiftDays(iso: string, days: number): string {
  return new Date(toLedgerDate(iso).getTime() + days * DAY_MS).toISOString().slice(0, 10);
}

/** Whole days from `from` to `to`, both included. */
function spanDays(from: string, to: string): number {
  return Math.round((toLedgerDate(to).getTime() - toLedgerDate(from).getTime()) / DAY_MS) + 1;
}

const changePct = (cur: Prisma.Decimal, prev: Prisma.Decimal): number | null =>
  prev.isZero() ? null : cur.minus(prev).div(prev.abs()).times(100).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP).toNumber();

export interface PlLineView {
  accountId: string | null;
  code: string;
  name: string;
  systemKey: string | null;
  amount: string;
}

export interface PlView {
  income: PlLineView[];
  cogs: PlLineView[];
  grossProfit: string;
  expenses: PlLineView[];
  netProfit: string;
  totalIncome: string;
  totalCogs: string;
  totalExpenses: string;
  grossMarginPct: number | null;
}

function plView(pl: ProfitAndLoss): PlView {
  const line = (l: { account: AccountRef; amount: Prisma.Decimal }): PlLineView => ({
    accountId: l.account.id ?? null,
    code: l.account.code,
    name: l.account.name,
    systemKey: l.account.systemKey ?? null,
    amount: l.amount.toFixed(2),
  });
  return {
    income: pl.income.map(line),
    cogs: pl.cogs.map(line),
    grossProfit: pl.grossProfit.toFixed(2),
    expenses: pl.expenses.map(line),
    netProfit: pl.netProfit.toFixed(2),
    totalIncome: pl.totalIncome.toFixed(2),
    totalCogs: pl.totalCogs.toFixed(2),
    totalExpenses: pl.totalExpenses.toFixed(2),
    grossMarginPct: pl.grossMarginPct,
  };
}

/** The ledger by account, the P&L and the trial balance, all read from posted journals. */
@Injectable()
export class AccountingReportsService {
  constructor(
    private repo: AccountingRepository,
    private setup: AccountingSetupService,
  ) {}

  /**
   * GET /accounting/ledger: the lines of one account (a group account includes its sub-accounts) with a running
   * balance on the account's natural side. `from` opens at the balance carried in; `partyId` narrows to one
   * vendor / customer (the opening balance follows it). Paged; the running balance is continuous across pages.
   */
  async ledger(q: LedgerQueryDto, auth: Pick<AuthUser, 'tenantId'>, book?: BookScope) {
    const accounts = await this.repo.listAccounts(auth.tenantId);
    const byId = new Map(accounts.map((a) => [a.id, a]));
    const account = byId.get(q.accountId);
    if (!account) throw apiError(404, 'ACCOUNT_NOT_FOUND', 'Account not found');
    if (q.from && q.to && q.from > q.to) throw apiError(400, 'VALIDATION_FAILED', 'from is after to', { field: 'from' });

    const ids = [account.id];
    for (let i = 0; i < ids.length; i++) for (const a of accounts) if (a.parentId === ids[i] && !ids.includes(a.id)) ids.push(a.id);

    const sign = (d: Prisma.Decimal, c: Prisma.Decimal) => (isDebitNormal(account.type) ? d.minus(c) : c.minus(d));
    const opening = q.from
      ? await this.repo.sumBefore(auth.tenantId, ids, toLedgerDate(q.from), { partyId: q.partyId, outletId: q.outletId, book })
      : { debit: ZERO, credit: ZERO };
    const rows = await this.repo.ledgerLines(auth.tenantId, ids, {
      ...(q.from ? { from: toLedgerDate(q.from) } : {}),
      ...(q.to ? { to: toLedgerDate(q.to) } : {}),
      partyId: q.partyId,
      outletId: q.outletId,
      book,
    });

    let running = sign(money(opening.debit), money(opening.credit));
    const openingBalance = running;
    let totalDebit = ZERO;
    let totalCredit = ZERO;
    const all = rows.map((r) => {
      const d = money(r.debit);
      const c = money(r.credit);
      totalDebit = totalDebit.plus(d);
      totalCredit = totalCredit.plus(c);
      running = running.plus(sign(d, c));
      return {
        lineId: r.id,
        entryId: r.entry.id,
        number: r.entry.number,
        date: isoDate(r.entry.date),
        source: r.entry.source,
        narration: r.entry.narration,
        accountId: r.accountId,
        accountCode: byId.get(r.accountId)?.code ?? null,
        debit: d.toFixed(2),
        credit: c.toFixed(2),
        balance: running.toFixed(2),
        partyType: r.partyType,
        partyId: r.partyId,
        memo: r.memo,
      };
    });

    const page = q.page ?? 1;
    const limit = q.limit ?? 100;
    return {
      account: { id: account.id, code: account.code, name: account.name, type: account.type, isGroup: account.isGroup },
      from: q.from ?? null,
      to: q.to ?? null,
      openingBalance: openingBalance.toFixed(2),
      totalDebit: totalDebit.toFixed(2),
      totalCredit: totalCredit.toFixed(2),
      closingBalance: running.toFixed(2),
      data: all.slice((page - 1) * limit, page * limit),
      meta: buildMeta(all.length, page, limit),
    };
  }

  private async balances(tenantId: string, accounts: AccountRow[], f: { from?: Date; to?: Date; outletId?: string; book?: BookScope }): Promise<AccountBalance[]> {
    const byId = new Map(accounts.map((a) => [a.id, a]));
    const rows = await this.repo.balancesByAccount(tenantId, f);
    const out: AccountBalance[] = [];
    for (const r of rows) {
      const a = byId.get(r.accountId);
      if (a) out.push({ account: ref(a), type: a.type, debit: r.debit, credit: r.credit });
    }
    return out;
  }

  /**
   * GET /accounting/reports/pl: `plFrom` for [from, to] (optionally one outlet), as strings, plus the same figures for
   * the previous period of equal length (`previous`) and the change in `comparison` (percent, null when the previous
   * figure is zero). The fields of the P&L itself are at the top level.
   */
  async pl(q: PlQueryDto, auth: Pick<AuthUser, 'tenantId'>, book?: BookScope) {
    if (q.from > q.to) throw apiError(400, 'VALIDATION_FAILED', 'from is after to', { field: 'from' });
    await this.setup.ensureChart(auth.tenantId);
    const accounts = await this.repo.listAccounts(auth.tenantId);
    const outlet = { ...(q.outletId ? { outletId: q.outletId } : {}), ...(book ? { book } : {}) };
    const days = spanDays(q.from, q.to);
    const prevTo = shiftDays(q.from, -1);
    const prevFrom = shiftDays(prevTo, -(days - 1));

    const cur = plFrom(await this.balances(auth.tenantId, accounts, { from: toLedgerDate(q.from), to: toLedgerDate(q.to), ...outlet }));
    const prev = plFrom(await this.balances(auth.tenantId, accounts, { from: toLedgerDate(prevFrom), to: toLedgerDate(prevTo), ...outlet }));
    return {
      from: q.from,
      to: q.to,
      outletId: q.outletId ?? null,
      book: bookLabel(book),
      ...plView(cur),
      previous: { from: prevFrom, to: prevTo, ...plView(prev) },
      comparison: {
        totalIncomePct: changePct(cur.totalIncome, prev.totalIncome),
        grossProfitPct: changePct(cur.grossProfit, prev.grossProfit),
        totalExpensesPct: changePct(cur.totalExpenses, prev.totalExpenses),
        netProfitPct: changePct(cur.netProfit, prev.netProfit),
      },
    };
  }

  /** GET /accounting/reports/trial-balance: every account's net balance as of `asOf` (default today), debits against credits. */
  async trialBalance(q: TrialBalanceQueryDto, auth: Pick<AuthUser, 'tenantId'>, book?: BookScope) {
    await this.setup.ensureChart(auth.tenantId);
    const asOf = q.asOf ?? new Date().toISOString().slice(0, 10);
    const accounts = await this.repo.listAccounts(auth.tenantId);
    const tb = trialBalance(await this.balances(auth.tenantId, accounts, { to: toLedgerDate(asOf), ...(q.outletId ? { outletId: q.outletId } : {}), ...(book ? { book } : {}) }));
    return {
      asOf,
      outletId: q.outletId ?? null,
      book: bookLabel(book),
      rows: tb.rows.map((r) => ({
        accountId: r.account.id ?? null,
        code: r.account.code,
        name: r.account.name,
        type: r.type,
        debit: r.debit.toFixed(2),
        credit: r.credit.toFixed(2),
      })),
      totalDebit: tb.totalDebit.toFixed(2),
      totalCredit: tb.totalCredit.toFixed(2),
      balanced: tb.balanced,
    };
  }
}
