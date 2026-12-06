import { Injectable } from '@nestjs/common';
import { FranchiseReceipt, FranchiseStatement, FranchiseStatementStatus, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { OutletScopeService } from '../../common/tenancy/outlet-scope';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { LedgerService } from '../accounting/ledger.service';
import { MultiOutletConfigService } from '../multi-outlet/multi-outlet-config.service';
import { monthRange } from '../multi-outlet/multi-outlet-math';
import { DocumentNumberRepository } from '../stock-core/document-number.repository';
import {
  AccountSource,
  accountRows,
  closedSales,
  openItems,
  periodFor,
  receiptLines,
  receiptMirrorLines,
  royaltyLines,
  royaltyMirrorLines,
  statementFigures,
} from './franchise-math';
import { FranchisePdfService } from './franchise-pdf.service';
import { FranchiseRepository, Tx } from './franchise.repository';
import { CreateReceiptDto } from './dto/franchise.dto';

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);
const ZERO = D(0);
const day = (d: Date) => d.toISOString().slice(0, 10);
const money = (v: Prisma.Decimal) => v.toFixed(2);
const pct = (v: Prisma.Decimal) => v.toFixed(2);
const MAX_DATE_SHIFT = 62;

type OutletRow = NonNullable<Awaited<ReturnType<FranchiseRepository['outlet']>>>;
type Agreement = NonNullable<OutletRow['franchise']>;

export interface StatementFigures {
  netSales: string;
  royaltyPercent: string;
  royaltyAmount: string;
  marketingPercent: string;
  marketingAmount: string;
  gstPercent: string;
  cgst: string;
  sgst: string;
  igst: string;
  total: string;
}

export interface SupplyInvoiceLine {
  indentId: string;
  number: string;
  date: string;
  total: string;
  paid: string;
}

export interface StatementPreview extends StatementFigures {
  outletId: string;
  outletName: string;
  month: string;
  periodStart: string;
  periodEnd: string;
  unlockedDays: string[];
  supplyInvoices: SupplyInvoiceLine[];
}

export interface ReceiptView {
  id: string;
  outletId: string;
  statementId: string | null;
  indentId: string | null;
  date: string;
  amount: string;
  method: string;
  reference: string | null;
  createdAt: string;
}

export interface StatementView extends StatementFigures {
  id: string;
  number: string;
  outletId: string;
  outletName: string;
  franchiseeName: string;
  month: string;
  periodStart: string;
  periodEnd: string;
  amountPaid: string;
  due: string;
  status: FranchiseStatementStatus;
  issuedAt: string | null;
  createdAt: string;
}

export interface StatementDetail extends StatementView {
  legalName: string | null;
  gstin: string | null;
  receipts: ReceiptView[];
}

interface Computed extends StatementFigures {
  outlet: OutletRow;
  agreement: Agreement;
  month: string;
  periodStart: string;
  periodEnd: string;
  unlockedDays: string[];
  raw: {
    netSales: Prisma.Decimal;
    royaltyPercent: Prisma.Decimal;
    marketingPercent: Prisma.Decimal;
    gstPercent: Prisma.Decimal;
    royalty: Prisma.Decimal;
    marketing: Prisma.Decimal;
    cgst: Prisma.Decimal;
    sgst: Prisma.Decimal;
    igst: Prisma.Decimal;
    total: Prisma.Decimal;
  };
}

const receiptView = (r: FranchiseReceipt): ReceiptView => ({
  id: r.id,
  outletId: r.outletId,
  statementId: r.statementId,
  indentId: r.indentId,
  date: day(r.date),
  amount: money(r.amount),
  method: r.method,
  reference: r.reference,
  createdAt: r.createdAt.toISOString(),
});

function isDayLocked(e: unknown): boolean {
  return (e as { getResponse?: () => { code?: string } })?.getResponse?.()?.code === 'DAY_LOCKED';
}

function isUniqueViolation(e: unknown): boolean {
  return (e as { code?: string })?.code === 'P2002';
}

/** Franchise royalty statements, receipts and the statement of account (PLAN 2.6, D-8). */
@Injectable()
export class FranchiseService {
  constructor(
    private repo: FranchiseRepository,
    private ledger: LedgerService,
    private config: MultiOutletConfigService,
    private docs: DocumentNumberRepository,
    private audit: AuditTrailService,
    private scope: OutletScopeService,
    private pdf: FranchisePdfService,
  ) {}

  // ---------------------------------------------------------------------------
  // Scope
  // ---------------------------------------------------------------------------

  /**
   * The franchise outlets the caller may work on. A franchise session sees only its own outlet; a company session
   * sees the franchise outlets among its `hoScope`. An explicit `requested` outlet outside that set is 403 OUTLET_SCOPE.
   */
  private async visibleOutlets(auth: AuthUser, requested?: string): Promise<OutletRow[]> {
    const own = await this.repo.outlet(auth.outletId);
    let rows: OutletRow[];
    if (own?.ownership === 'FRANCHISE') {
      rows = [own];
    } else {
      rows = await this.repo.franchiseOutlets(await this.scope.hoScope(auth));
    }
    if (requested) {
      const hit = rows.find((r) => r.id === requested);
      if (!hit) throw apiError(403, 'OUTLET_SCOPE', 'You do not have access to that outlet.');
      return [hit];
    }
    return rows;
  }

  /** GET /franchise/outlets: the franchise outlets the caller may work on (its own one in a franchise session). */
  async outlets(auth: AuthUser) {
    const rows = await this.visibleOutlets(auth);
    return {
      data: rows.map((o) => ({ id: o.id, name: o.name, code: o.code, kind: 'OUTLET', ownership: o.ownership, isActive: true })),
    };
  }

  private async visibleOutlet(auth: AuthUser, outletId: string): Promise<OutletRow> {
    return (await this.visibleOutlets(auth, outletId))[0];
  }

  // ---------------------------------------------------------------------------
  // Maths
  // ---------------------------------------------------------------------------

  private async compute(tenantId: string, outlet: OutletRow, month: string): Promise<Computed> {
    const agreement = outlet.franchise;
    if (outlet.ownership !== 'FRANCHISE' || !agreement) {
      throw apiError(400, 'NOT_FRANCHISE', 'This outlet is not a franchise with an agreement');
    }
    const m = monthRange(month);
    const period = periodFor(m, day(agreement.startDate));
    if (!period) throw apiError(400, 'MONTH_BEFORE_AGREEMENT', 'The agreement starts after this month', { start: day(agreement.startDate) });

    const closes = await this.repo.lockedCloses(outlet.id, toDateOnly(period.from), toDateOnly(period.to));
    const { netSales, unlockedDays } = closedSales(closes, period.from, period.to);
    const cfg = await this.config.get(tenantId);
    const state = outlet.stateCode ?? (outlet.gstin ? outlet.gstin.slice(0, 2) : null);
    const gstPercent = D(cfg.royaltyGstPercent);
    const r = statementFigures(netSales, { royaltyPercent: agreement.royaltyPercent, marketingFeePercent: agreement.marketingFeePercent }, gstPercent, cfg.franchisorStateCode, state);
    return {
      outlet,
      agreement,
      month,
      periodStart: period.from,
      periodEnd: period.to,
      unlockedDays,
      netSales: money(netSales),
      royaltyPercent: pct(agreement.royaltyPercent),
      royaltyAmount: money(r.royalty),
      marketingPercent: pct(agreement.marketingFeePercent),
      marketingAmount: money(r.marketing),
      gstPercent: pct(gstPercent),
      cgst: money(r.cgst),
      sgst: money(r.sgst),
      igst: money(r.igst),
      total: money(r.total),
      raw: {
        netSales,
        royaltyPercent: agreement.royaltyPercent,
        marketingPercent: agreement.marketingFeePercent,
        gstPercent,
        royalty: r.royalty,
        marketing: r.marketing,
        cgst: r.cgst,
        sgst: r.sgst,
        igst: r.igst,
        total: r.total,
      },
    };
  }

  private async supplyInvoices(outlet: OutletRow, from?: string, to?: string): Promise<SupplyInvoiceLine[]> {
    const [indents, paid] = await Promise.all([this.repo.supplyIndents(outlet.id), this.repo.paidByIndent(outlet.id)]);
    const lines: SupplyInvoiceLine[] = [];
    for (const i of indents) {
      if (!i.receivedAt || !i.supplyInvoiceNo) continue;
      const total = i.total ?? ZERO;
      const p = paid.get(i.id) ?? ZERO;
      const date = businessDateFor(i.receivedAt, outlet.timezone, '05:00');
      const inPeriod = from !== undefined && to !== undefined && date >= from && date <= to;
      if (inPeriod || total.sub(p).gt(0)) lines.push({ indentId: i.id, number: i.supplyInvoiceNo, date, total: money(total), paid: money(p) });
    }
    return lines;
  }

  // ---------------------------------------------------------------------------
  // Statements
  // ---------------------------------------------------------------------------

  async preview(auth: AuthUser, dto: { outletId: string; month: string }): Promise<StatementPreview> {
    const outlet = await this.visibleOutlet(auth, dto.outletId);
    const c = await this.compute(auth.tenantId, outlet, dto.month);
    return {
      outletId: outlet.id,
      outletName: outlet.name,
      month: dto.month,
      periodStart: c.periodStart,
      periodEnd: c.periodEnd,
      netSales: c.netSales,
      royaltyPercent: c.royaltyPercent,
      royaltyAmount: c.royaltyAmount,
      marketingPercent: c.marketingPercent,
      marketingAmount: c.marketingAmount,
      gstPercent: c.gstPercent,
      cgst: c.cgst,
      sgst: c.sgst,
      igst: c.igst,
      total: c.total,
      unlockedDays: c.unlockedDays,
      supplyInvoices: await this.supplyInvoices(outlet, c.periodStart, c.periodEnd),
    };
  }

  /** Creates a DRAFT with freshly computed figures. 409 STATEMENT_EXISTS when the month already has a live one. */
  async create(auth: AuthUser, dto: { outletId: string; month: string }): Promise<StatementView> {
    const outlet = await this.visibleOutlet(auth, dto.outletId);
    const c = await this.compute(auth.tenantId, outlet, dto.month);
    try {
      const row = await this.repo.transaction(async (tx) => {
        if (await this.repo.findLiveStatement(outlet.id, dto.month, tx)) {
          throw apiError(409, 'STATEMENT_EXISTS', `A statement for ${dto.month} already exists`, { month: dto.month });
        }
        const number = `FRS-${String(await this.docs.next(tx, auth.tenantId, 'FRS')).padStart(4, '0')}`;
        const created = await this.repo.createStatement(tx, {
          tenantId: auth.tenantId,
          outletId: outlet.id,
          number,
          month: dto.month,
          periodStart: toDateOnly(c.periodStart),
          periodEnd: toDateOnly(c.periodEnd),
          ...this.figureColumns(c),
          status: 'DRAFT',
        });
        await this.audit.record(tx, {
          tenantId: auth.tenantId,
          actorId: auth.userId,
          action: 'franchise.statement.create',
          entity: 'FranchiseStatement',
          entityId: created.id,
          metadata: { outletId: outlet.id, month: dto.month, total: c.total, currentOutletId: auth.outletId },
        });
        return created;
      });
      return this.statementView(row, outlet);
    } catch (e) {
      if (isUniqueViolation(e)) throw apiError(409, 'STATEMENT_EXISTS', `A statement for ${dto.month} already exists`, { month: dto.month });
      throw e;
    }
  }

  async list(auth: AuthUser, q: { outletId?: string; status?: FranchiseStatementStatus }): Promise<{ data: StatementView[] }> {
    const outlets = await this.visibleOutlets(auth, q.outletId);
    const rows = await this.repo.listStatements(outlets.map((o) => o.id), q.status);
    const byId = new Map(outlets.map((o) => [o.id, o]));
    return { data: rows.map((r) => this.statementView(r, byId.get(r.outletId) as OutletRow)) };
  }

  async get(auth: AuthUser, id: string): Promise<StatementDetail> {
    const row = await this.repo.findStatement(id);
    if (!row) throw apiError(404, 'STATEMENT_NOT_FOUND', 'Statement not found');
    const outlet = await this.visibleOutlet(auth, row.outletId);
    return { ...this.statementView(row, outlet), legalName: outlet.legalName, gstin: outlet.gstin, receipts: row.receipts.map(receiptView) };
  }

  /**
   * DRAFT -> ISSUED. Every date of the month (from the agreement start) must have a locked day close, else
   * 409 DAYS_NOT_CLOSED with `details.dates`. Recomputes from the closes, then posts the franchisor's entry (ROYALTY
   * `<id>`, no outlet) and the franchisee's mirror (`<id>:mirror`, outlet = the franchise) in one transaction.
   */
  async issue(auth: AuthUser, id: string): Promise<StatementView> {
    const st = await this.repo.findStatement(id);
    if (!st) throw apiError(404, 'STATEMENT_NOT_FOUND', 'Statement not found');
    const outlet = await this.visibleOutlet(auth, st.outletId);
    if (st.status !== 'DRAFT') throw apiError(409, 'STATEMENT_NOT_DRAFT', 'Only a draft statement can be issued', { status: st.status });

    const c = await this.compute(auth.tenantId, outlet, st.month);
    if (c.unlockedDays.length > 0) {
      throw apiError(409, 'DAYS_NOT_CLOSED', `${c.unlockedDays.length} day(s) of ${st.month} are not locked yet`, { dates: c.unlockedDays });
    }
    if (c.raw.total.lte(0)) throw apiError(409, 'NOTHING_TO_BILL', 'There are no net sales to bill for this month');

    const today = businessDateFor(new Date(), await this.repo.outletTimezone(auth.outletId), '05:00');
    const updated = await this.repo.transaction(async (tx) => {
      const date = await this.firstOpenDate(tx, auth.tenantId, [null, outlet.id], today);
      const lines = { royalty: c.raw.royalty, marketing: c.raw.marketing, cgst: c.raw.cgst, sgst: c.raw.sgst, igst: c.raw.igst, total: c.raw.total };
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: null,
        date,
        source: 'ROYALTY',
        sourceId: st.id,
        narration: `Royalty ${st.month} · ${outlet.name} · ${st.number}`,
        lines: royaltyLines(lines),
        createdById: auth.userId,
      });
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: outlet.id,
        date,
        source: 'ROYALTY',
        sourceId: `${st.id}:mirror`,
        narration: `Royalty & fees ${st.month} · ${st.number}`,
        lines: royaltyMirrorLines(lines),
        createdById: auth.userId,
      });
      const row = await this.repo.updateStatement(tx, st.id, {
        periodStart: toDateOnly(c.periodStart),
        periodEnd: toDateOnly(c.periodEnd),
        ...this.figureColumns(c),
        status: 'ISSUED',
        issuedAt: new Date(),
        issuedById: auth.userId,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'franchise.statement.issue',
        entity: 'FranchiseStatement',
        entityId: st.id,
        metadata: { outletId: outlet.id, month: st.month, total: c.total, currentOutletId: auth.outletId },
      });
      return row;
    });
    return this.statementView(updated, outlet);
  }

  /** ISSUED with no receipts -> VOID: both journals are reversed and the month is freed for a new statement. */
  async voidStatement(auth: AuthUser, id: string, reason?: string): Promise<StatementView> {
    const st = await this.repo.findStatement(id);
    if (!st) throw apiError(404, 'STATEMENT_NOT_FOUND', 'Statement not found');
    const outlet = await this.visibleOutlet(auth, st.outletId);
    if (st.status === 'VOID') throw apiError(409, 'STATEMENT_VOID', 'This statement is already void');
    if (st.status === 'DRAFT') throw apiError(409, 'STATEMENT_NOT_ISSUED', 'Only an issued statement can be voided', { status: st.status });
    if (st.receipts.length > 0 || st.status === 'PAID') {
      throw apiError(409, 'STATEMENT_HAS_RECEIPTS', 'Receipts were recorded against this statement', { receipts: st.receipts.length });
    }
    const why = reason?.trim() || 'Statement voided';
    const today = businessDateFor(new Date(), await this.repo.outletTimezone(auth.outletId), '05:00');
    const updated = await this.repo.transaction(async (tx) => {
      const date = await this.firstOpenDate(tx, auth.tenantId, [null, outlet.id], today);
      await this.ledger.reverseBySource(tx, auth.tenantId, 'ROYALTY', st.id, why, { date, createdById: auth.userId });
      await this.ledger.reverseBySource(tx, auth.tenantId, 'ROYALTY', `${st.id}:mirror`, why, { date, createdById: auth.userId });
      const n = (await this.repo.countVoided(st.outletId, st.month, tx)) + 1;
      const row = await this.repo.updateStatement(tx, st.id, { status: 'VOID', month: `${st.month}#void-${n}` });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'franchise.statement.void',
        entity: 'FranchiseStatement',
        entityId: st.id,
        metadata: { outletId: st.outletId, month: st.month, reason: why, currentOutletId: auth.outletId },
      });
      return row;
    });
    return this.statementView(updated, outlet);
  }

  // ---------------------------------------------------------------------------
  // Receipts
  // ---------------------------------------------------------------------------

  /**
   * Records money received from a franchisee: Dr Bank / Cash (UPI -> Bank), Cr Franchise receivable, and the
   * franchisee's mirror Dr Franchisor payable / Cr Bank / Cash. Against a statement (or a supply invoice) it may not
   * exceed what is still due (409 AMOUNT_OVER_DUE); the statement turns PAID when fully received.
   */
  async createReceipt(auth: AuthUser, dto: CreateReceiptDto): Promise<ReceiptView & { statementStatus: FranchiseStatementStatus | null }> {
    const outlet = await this.visibleOutlet(auth, dto.outletId);
    if (dto.statementId && dto.indentId) throw apiError(400, 'RECEIPT_TARGET_AMBIGUOUS', 'Pay either a statement or a supply invoice, not both');
    const amount = D(dto.amount);
    if (amount.lte(0)) throw apiError(400, 'VALIDATION_FAILED', 'The amount must be more than zero', { field: 'amount' });

    return this.repo.transaction(async (tx) => {
      let statementStatus: FranchiseStatementStatus | null = null;

      if (dto.statementId) {
        const st = await this.repo.findStatement(dto.statementId, tx);
        if (!st || st.outletId !== outlet.id) throw apiError(404, 'STATEMENT_NOT_FOUND', 'Statement not found');
        if (st.status === 'DRAFT' || st.status === 'VOID') {
          throw apiError(409, 'STATEMENT_NOT_ISSUED', 'Receipts can only be recorded against an issued statement', { status: st.status });
        }
        const due = st.total.sub(st.amountPaid);
        if (amount.gt(due)) throw apiError(409, 'AMOUNT_OVER_DUE', `The statement has only ${money(due)} due`, { due: money(due) });
      } else if (dto.indentId) {
        const indent = await this.repo.findIndent(dto.indentId);
        if (!indent || indent.toOutletId !== outlet.id || !indent.supplyInvoiceNo) throw apiError(404, 'SUPPLY_INVOICE_NOT_FOUND', 'Supply invoice not found');
        const due = (indent.total ?? ZERO).sub(await this.repo.paidForIndent(indent.id, tx));
        if (amount.gt(due)) throw apiError(409, 'AMOUNT_OVER_DUE', `The supply invoice has only ${money(due.isNegative() ? ZERO : due)} due`, { due: money(due.isNegative() ? ZERO : due) });
      }

      const receipt = await this.repo.createReceipt(tx, {
        tenantId: auth.tenantId,
        outletId: outlet.id,
        statementId: dto.statementId ?? null,
        indentId: dto.indentId ?? null,
        date: toDateOnly(dto.date),
        amount,
        method: dto.method,
        reference: dto.reference?.trim() || null,
        createdById: auth.userId,
      });

      const date = await this.firstOpenDate(tx, auth.tenantId, [null, outlet.id], dto.date);
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: null,
        date,
        source: 'FRANCHISE_RECEIPT',
        sourceId: receipt.id,
        narration: `Receipt from ${outlet.name} (${dto.method})`,
        lines: receiptLines(dto.method, amount),
        createdById: auth.userId,
      });
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: outlet.id,
        date,
        source: 'FRANCHISE_RECEIPT',
        sourceId: `${receipt.id}:mirror`,
        narration: `Payment to franchisor (${dto.method})`,
        lines: receiptMirrorLines(dto.method, amount),
        createdById: auth.userId,
      });

      if (dto.statementId) {
        // Increment first, then check inside the transaction: two receipts racing cannot both fit.
        const after = await this.repo.addPaid(tx, dto.statementId, amount);
        if (after.amountPaid.gt(after.total)) {
          throw apiError(409, 'AMOUNT_OVER_DUE', `The statement has only ${money(after.total.sub(after.amountPaid.sub(amount)))} due`, {
            due: money(after.total.sub(after.amountPaid.sub(amount))),
          });
        }
        statementStatus = after.status;
        if (after.amountPaid.gte(after.total) && after.status !== 'PAID') {
          await this.repo.updateStatement(tx, after.id, { status: 'PAID' });
          statementStatus = 'PAID';
        }
      }

      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'franchise.receipt',
        entity: 'FranchiseReceipt',
        entityId: receipt.id,
        metadata: { outletId: outlet.id, amount: money(amount), method: dto.method, statementId: dto.statementId ?? null, indentId: dto.indentId ?? null, currentOutletId: auth.outletId },
      });
      return { ...receiptView(receipt), statementStatus };
    });
  }

  async listReceipts(auth: AuthUser, q: { outletId?: string; statementId?: string }): Promise<{ data: ReceiptView[] }> {
    const outlets = await this.visibleOutlets(auth, q.outletId);
    const rows = (await Promise.all(outlets.map((o) => this.repo.receiptsOf(o.id, q.statementId)))).flat();
    return { data: rows.map(receiptView) };
  }

  // ---------------------------------------------------------------------------
  // Statement of account
  // ---------------------------------------------------------------------------

  /**
   * Supply invoices and issued statements (debits) and receipts (credits) of one franchise outlet with a running
   * balance, plus the items still open. A franchise session always gets its own outlet.
   */
  async account(auth: AuthUser, outletId?: string) {
    const visible = await this.visibleOutlets(auth, outletId);
    if (visible.length !== 1) throw apiError(400, 'OUTLET_REQUIRED', 'Say which franchise outlet (outletId)');
    const outlet = visible[0];
    const [indents, statements, receipts, paidByIndent] = await Promise.all([
      this.repo.supplyIndents(outlet.id),
      this.repo.billedStatements(outlet.id),
      this.repo.receiptsOf(outlet.id),
      this.repo.paidByIndent(outlet.id),
    ]);

    const sources: AccountSource[] = [];
    const invoices: Array<Parameters<typeof openItems>[0][number]> = [];
    for (const i of indents) {
      if (!i.receivedAt || !i.supplyInvoiceNo) continue;
      const total = i.total ?? ZERO;
      const date = businessDateFor(i.receivedAt, outlet.timezone, '05:00');
      sources.push({ id: i.id, date, kind: 'SUPPLY', number: i.supplyInvoiceNo, amount: total });
      invoices.push({ id: i.id, kind: 'SUPPLY', number: i.supplyInvoiceNo, date, total, paid: paidByIndent.get(i.id) ?? ZERO });
    }
    for (const s of statements) {
      const date = day(s.issuedAt ?? s.createdAt);
      sources.push({ id: s.id, date, kind: 'STATEMENT', number: s.number, amount: s.total });
      invoices.push({ id: s.id, kind: 'STATEMENT', number: s.number, date, total: s.total, paid: s.amountPaid });
    }
    for (const r of receipts) {
      sources.push({
        id: r.id,
        date: day(r.date),
        kind: 'RECEIPT',
        number: r.reference || `RCPT-${r.id.slice(0, 8).toUpperCase()}`,
        amount: r.amount,
        against: { statementId: r.statementId, indentId: r.indentId },
      });
    }
    const { rows, balance } = accountRows(sources);
    return {
      outletId: outlet.id,
      outletName: outlet.name,
      franchiseeName: outlet.franchise?.franchiseeName ?? outlet.legalName ?? outlet.name,
      rows,
      balance,
      openItems: openItems(invoices),
    };
  }

  // ---------------------------------------------------------------------------
  // PDF
  // ---------------------------------------------------------------------------

  async statementPdf(auth: AuthUser, id: string) {
    const detail = await this.get(auth, id);
    const franchisor = await this.repo.tenantName(auth.tenantId);
    const intra = D(detail.igst).isZero();
    const { buffer, contentType } = await this.pdf.render({
      number: detail.number,
      month: detail.month,
      status: detail.status,
      periodStart: detail.periodStart,
      periodEnd: detail.periodEnd,
      franchisor,
      franchisee: detail.legalName || detail.franchiseeName,
      gstin: detail.gstin,
      outletName: detail.outletName,
      netSales: detail.netSales,
      royaltyPercent: detail.royaltyPercent,
      royaltyAmount: detail.royaltyAmount,
      marketingPercent: detail.marketingPercent,
      marketingAmount: detail.marketingAmount,
      taxable: money(D(detail.royaltyAmount).add(detail.marketingAmount)),
      showCgst: intra,
      showIgst: !intra,
      cgst: detail.cgst,
      sgst: detail.sgst,
      igst: detail.igst,
      total: detail.total,
      amountPaid: detail.amountPaid,
      due: detail.due,
      receipts: detail.receipts.map((r) => ({ date: r.date, method: r.method, reference: r.reference ?? '', amount: r.amount })),
    });
    const ext = contentType === 'application/pdf' ? 'pdf' : 'html';
    return { filename: `${detail.number}.${ext}`, contentType, body: buffer };
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /** The columns of a statement row that come from the computed figures. */
  private figureColumns(c: Computed) {
    return {
      netSales: c.raw.netSales,
      royaltyPercent: c.raw.royaltyPercent,
      royaltyAmount: c.raw.royalty,
      marketingPercent: c.raw.marketingPercent,
      marketingAmount: c.raw.marketing,
      gstPercent: c.raw.gstPercent,
      cgst: c.raw.cgst,
      sgst: c.raw.sgst,
      igst: c.raw.igst,
      total: c.raw.total,
    };
  }

  private statementView(r: FranchiseStatement, outlet: OutletRow): StatementView {
    return {
      id: r.id,
      number: r.number,
      outletId: r.outletId,
      outletName: outlet.name,
      franchiseeName: outlet.franchise?.franchiseeName ?? outlet.legalName ?? outlet.name,
      month: r.month,
      periodStart: day(r.periodStart),
      periodEnd: day(r.periodEnd),
      netSales: money(r.netSales),
      royaltyPercent: pct(r.royaltyPercent),
      royaltyAmount: money(r.royaltyAmount),
      marketingPercent: pct(r.marketingPercent),
      marketingAmount: money(r.marketingAmount),
      gstPercent: pct(r.gstPercent),
      cgst: money(r.cgst),
      sgst: money(r.sgst),
      igst: money(r.igst),
      total: money(r.total),
      amountPaid: money(r.amountPaid),
      due: money(r.total.sub(r.amountPaid)),
      status: r.status,
      issuedAt: r.issuedAt ? r.issuedAt.toISOString() : null,
      createdAt: r.createdAt.toISOString(),
    };
  }

  /**
   * The first date from `from` that is open for every outlet in `outletIds` (null = a journal without an outlet,
   * which any locked outlet blocks). A locked day moves the posting to the next open date, as GRN postings do.
   */
  private async firstOpenDate(tx: Tx, tenantId: string, outletIds: (string | null)[], from: string): Promise<string> {
    let date = from;
    for (let i = 0; i <= MAX_DATE_SHIFT; i++) {
      try {
        for (const o of outletIds) await this.ledger.assertDateOpen(tenantId, o, date, tx);
        return date;
      } catch (e) {
        if (!isDayLocked(e)) throw e;
        date = new Date(Date.parse(`${date}T00:00:00Z`) + 86_400_000).toISOString().slice(0, 10);
      }
    }
    return date;
  }
}
