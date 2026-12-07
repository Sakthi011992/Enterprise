import { Injectable } from '@nestjs/common';
import { AggregatorSettlement, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { LedgerService } from '../../accounting/ledger.service';
import { dayWindow } from '../../orders/business-day-window';
import { DocumentNumberRepository } from '../../stock-core/document-number.repository';
import { isAggregatorKind } from '../online-math';
import { CreateSettlementDto, ListSettlementsQuery, SettlementPeriodDto, UpdateSettlementDto } from './dto/settlement.dto';
import { computeSettlement, settlementLines, SettlementFigures } from './settlements-math';
import { SettlementsRepository, Tx } from './settlements.repository';

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal) => v.toFixed(2);
const day = (d: Date) => d.toISOString().slice(0, 10);
const MAX_DATE_SHIFT = 62;

const isDayLocked = (e: unknown): boolean => (e as { getResponse?: () => { code?: string } })?.getResponse?.()?.code === 'DAY_LOCKED';

export interface SettlementPreview {
  ordersCount: number;
  expected: string;
  orders: { onlineOrderId: string; displayNumber: string; completedAt: string | null; total: string }[];
}

export interface SettlementView {
  id: string;
  number: string;
  channelId: string;
  channelKind: string | null;
  outletId: string;
  periodFrom: string;
  periodTo: string;
  payoutDate: string;
  reference: string | null;
  ordersCount: number;
  expected: string;
  commission: string;
  commissionGst: string;
  tds: string;
  otherDeductions: string;
  otherNote: string | null;
  adjustments: string;
  payout: string;
  difference: string;
  status: 'DRAFT' | 'POSTED' | 'VOID';
  postedAt: string | null;
  createdById: string;
  createdAt: string;
}

export interface SettlementDetail extends SettlementView {
  /** The completed orders of the period as they stand now (a posted settlement keeps its stored figures). */
  orders: SettlementPreview['orders'];
}

/** Aggregator payout statements: what Swiggy / Zomato owe, what they paid, the deductions, and the journal (D-9). */
@Injectable()
export class SettlementsService {
  constructor(
    private repo: SettlementsRepository,
    private ledger: LedgerService,
    private docs: DocumentNumberRepository,
    private audit: AuditTrailService,
  ) {}

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  async list(auth: AuthUser, q: ListSettlementsQuery): Promise<{ data: SettlementView[] }> {
    const rows = await this.repo.list(auth.outletId, q.channelId, q.status);
    const kinds = await this.kinds(rows.map((r) => r.channelId));
    return { data: rows.map((r) => this.view(r, kinds.get(r.channelId) ?? null)) };
  }

  async get(auth: AuthUser, id: string): Promise<SettlementDetail> {
    const row = await this.find(auth, id);
    const channel = await this.repo.channel(row.channelId);
    const orders = await this.ordersOf(row.outletId, row.channelId, day(row.periodFrom), day(row.periodTo));
    return { ...this.view(row, channel?.kind ?? null), orders: this.orderRows(orders) };
  }

  /** POST /online/settlements/preview: the COMPLETED orders of the channel by completion business date. */
  async preview(auth: AuthUser, dto: SettlementPeriodDto): Promise<SettlementPreview> {
    const channel = await this.channelOf(auth, dto.channelId);
    this.assertPeriod(dto.periodFrom, dto.periodTo);
    const orders = await this.ordersOf(channel.outletId, channel.id, dto.periodFrom, dto.periodTo);
    const { expected } = computeSettlement(orders, this.zeroEntered());
    return { ordersCount: orders.length, expected: money(expected), orders: this.orderRows(orders) };
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /** DRAFT with expected, count and difference computed. 409 SETTLEMENT_OVERLAP when the period clashes with a live one. */
  async create(auth: AuthUser, dto: CreateSettlementDto): Promise<SettlementView> {
    const channel = await this.channelOf(auth, dto.channelId);
    this.assertPeriod(dto.periodFrom, dto.periodTo);
    const entered = this.entered(dto);
    const orders = await this.ordersOf(channel.outletId, channel.id, dto.periodFrom, dto.periodTo);
    const c = computeSettlement(orders, entered);

    const row = await this.repo.transaction(async (tx) => {
      await this.assertNoOverlap(channel.id, dto.periodFrom, dto.periodTo, null, tx);
      const number = `AST-${String(await this.docs.next(tx, auth.tenantId, 'AST')).padStart(4, '0')}`;
      const created = await this.repo.create(tx, {
        tenantId: auth.tenantId,
        outletId: channel.outletId,
        channelId: channel.id,
        number,
        periodFrom: toDateOnly(dto.periodFrom),
        periodTo: toDateOnly(dto.periodTo),
        payoutDate: toDateOnly(dto.payoutDate),
        reference: dto.reference?.trim() || null,
        ordersCount: c.ordersCount,
        expected: c.expected,
        commission: entered.commission,
        commissionGst: entered.commissionGst,
        tds: entered.tds,
        otherDeductions: entered.otherDeductions,
        otherNote: dto.otherNote?.trim() || null,
        adjustments: entered.adjustments,
        payout: entered.payout,
        difference: c.difference,
        status: 'DRAFT',
        createdById: auth.userId,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'settlement.create',
        entity: 'AggregatorSettlement',
        entityId: created.id,
        metadata: { number, channelId: channel.id, periodFrom: dto.periodFrom, periodTo: dto.periodTo, difference: money(c.difference) },
      });
      return created;
    });
    return this.view(row, channel.kind);
  }

  /** PATCH: only a DRAFT. The expected amount and the difference are computed again. */
  async update(auth: AuthUser, id: string, dto: UpdateSettlementDto): Promise<SettlementView> {
    const st = await this.find(auth, id);
    if (st.status !== 'DRAFT') throw apiError(409, 'SETTLEMENT_NOT_DRAFT', 'Only a draft settlement can be changed', { status: st.status });
    const channel = await this.repo.channel(st.channelId);

    const periodFrom = dto.periodFrom ?? day(st.periodFrom);
    const periodTo = dto.periodTo ?? day(st.periodTo);
    this.assertPeriod(periodFrom, periodTo);
    const entered: Omit<SettlementFigures, 'expected'> = {
      commission: dto.commission !== undefined ? D(dto.commission) : st.commission,
      commissionGst: dto.commissionGst !== undefined ? D(dto.commissionGst) : st.commissionGst,
      tds: dto.tds !== undefined ? D(dto.tds) : st.tds,
      otherDeductions: dto.otherDeductions !== undefined ? D(dto.otherDeductions) : st.otherDeductions,
      adjustments: dto.adjustments !== undefined ? D(dto.adjustments) : st.adjustments,
      payout: dto.payout !== undefined ? D(dto.payout) : st.payout,
    };
    const orders = await this.ordersOf(st.outletId, st.channelId, periodFrom, periodTo);
    const c = computeSettlement(orders, entered);

    const row = await this.repo.transaction(async (tx) => {
      await this.assertNoOverlap(st.channelId, periodFrom, periodTo, st.id, tx);
      const updated = await this.repo.update(tx, st.id, {
        periodFrom: toDateOnly(periodFrom),
        periodTo: toDateOnly(periodTo),
        payoutDate: dto.payoutDate ? toDateOnly(dto.payoutDate) : undefined,
        reference: dto.reference !== undefined ? dto.reference.trim() || null : undefined,
        otherNote: dto.otherNote !== undefined ? dto.otherNote.trim() || null : undefined,
        ordersCount: c.ordersCount,
        expected: c.expected,
        commission: entered.commission,
        commissionGst: entered.commissionGst,
        tds: entered.tds,
        otherDeductions: entered.otherDeductions,
        adjustments: entered.adjustments,
        payout: entered.payout,
        difference: c.difference,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'settlement.update',
        entity: 'AggregatorSettlement',
        entityId: st.id,
        metadata: { number: st.number, difference: money(c.difference) },
      });
      return updated;
    });
    return this.view(row, channel?.kind ?? null);
  }

  /**
   * DRAFT -> POSTED. The figures are computed once more from the orders as they stand, then the AGGREGATOR_SETTLEMENT
   * journal is posted dated at the payout date (a locked date moves to the next open one). A non-zero difference is
   * posted to Suspense; clear it with a manual journal.
   */
  async post(auth: AuthUser, id: string): Promise<SettlementView> {
    const st = await this.find(auth, id);
    if (st.status !== 'DRAFT') throw apiError(409, 'SETTLEMENT_NOT_DRAFT', 'Only a draft settlement can be posted', { status: st.status });
    const channel = await this.repo.channel(st.channelId);
    const orders = await this.ordersOf(st.outletId, st.channelId, day(st.periodFrom), day(st.periodTo));
    const entered = this.enteredOf(st);
    const c = computeSettlement(orders, entered);

    const row = await this.repo.transaction(async (tx) => {
      const date = await this.firstOpenDate(tx, auth.tenantId, st.outletId, day(st.payoutDate));
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: st.outletId,
        date,
        source: 'AGGREGATOR_SETTLEMENT',
        sourceId: st.id,
        narration: `Aggregator settlement ${st.number} · ${channel?.kind ?? 'channel'}${st.reference ? ` · ${st.reference}` : ''}`,
        lines: settlementLines({ ...entered, expected: c.expected, difference: c.difference }),
        createdById: auth.userId,
      });
      const updated = await this.repo.update(tx, st.id, {
        status: 'POSTED',
        postedAt: new Date(),
        ordersCount: c.ordersCount,
        expected: c.expected,
        difference: c.difference,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'settlement.post',
        entity: 'AggregatorSettlement',
        entityId: st.id,
        metadata: { number: st.number, expected: money(c.expected), payout: money(st.payout), difference: money(c.difference) },
      });
      return updated;
    });
    return this.view(row, channel?.kind ?? null);
  }

  /** DRAFT or POSTED -> VOID. A posted settlement's journal is reversed; the period is free for a new settlement. */
  async voidSettlement(auth: AuthUser, id: string, reason?: string): Promise<SettlementView> {
    const st = await this.find(auth, id);
    if (st.status === 'VOID') throw apiError(409, 'SETTLEMENT_VOID', 'This settlement is already void');
    const channel = await this.repo.channel(st.channelId);
    const why = reason?.trim() || 'Settlement voided';

    const row = await this.repo.transaction(async (tx) => {
      if (st.status === 'POSTED') {
        const today = businessDateFor(new Date(), await this.repo.outletTimezone(st.outletId), '05:00');
        const date = await this.firstOpenDate(tx, auth.tenantId, st.outletId, today);
        await this.ledger.reverseBySource(tx, auth.tenantId, 'AGGREGATOR_SETTLEMENT', st.id, why, { date, createdById: auth.userId });
      }
      const updated = await this.repo.update(tx, st.id, { status: 'VOID' });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'settlement.void',
        entity: 'AggregatorSettlement',
        entityId: st.id,
        metadata: { number: st.number, reason: why, wasPosted: st.status === 'POSTED' },
      });
      return updated;
    });
    return this.view(row, channel?.kind ?? null);
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /** The channel of the caller's outlet; 400 for an own-ordering channel (it has no payout statements). */
  private async channelOf(auth: AuthUser, channelId: string) {
    const channel = await this.repo.channel(channelId);
    if (!channel || channel.outletId !== auth.outletId) throw apiError(404, 'CHANNEL_NOT_FOUND', 'Channel not found');
    if (!isAggregatorKind(channel.kind)) {
      throw apiError(400, 'NOT_AGGREGATOR_CHANNEL', 'Only Swiggy and Zomato have settlements', { kind: channel.kind });
    }
    return channel;
  }

  private async find(auth: AuthUser, id: string): Promise<AggregatorSettlement> {
    const row = await this.repo.find(id);
    if (!row || row.outletId !== auth.outletId) throw apiError(404, 'SETTLEMENT_NOT_FOUND', 'Settlement not found');
    return row;
  }

  private assertPeriod(from: string, to: string): void {
    for (const d of [from, to]) {
      if (Number.isNaN(Date.parse(`${d}T00:00:00Z`))) throw apiError(400, 'PERIOD_INVALID', `${d} is not a date`, { date: d });
    }
    if (from > to) throw apiError(400, 'PERIOD_INVALID', 'The period must end on or after it starts', { periodFrom: from, periodTo: to });
  }

  private async assertNoOverlap(channelId: string, from: string, to: string, excludeId: string | null, tx: Tx): Promise<void> {
    const clash = await this.repo.findOverlap(channelId, toDateOnly(from), toDateOnly(to), excludeId, tx);
    if (clash) {
      throw apiError(409, 'SETTLEMENT_OVERLAP', `${clash.number} already covers part of this period`, { settlementId: clash.id, number: clash.number });
    }
  }

  /** COMPLETED orders by completion business date (05:00 cut-off, outlet timezone), both ends inclusive. */
  private async ordersOf(outletId: string, channelId: string, from: string, to: string, tx?: Tx) {
    const tz = await this.repo.outletTimezone(outletId);
    return this.repo.completedOrders(channelId, dayWindow(from, tz).start, dayWindow(to, tz).end, tx);
  }

  private orderRows(orders: { id: string; displayNumber: string; completedAt: Date | null; total: Prisma.Decimal }[]) {
    return orders.map((o) => ({
      onlineOrderId: o.id,
      displayNumber: o.displayNumber,
      completedAt: o.completedAt ? o.completedAt.toISOString() : null,
      total: money(o.total),
    }));
  }

  private zeroEntered(): Omit<SettlementFigures, 'expected'> {
    const z = D(0);
    return { commission: z, commissionGst: z, tds: z, otherDeductions: z, adjustments: z, payout: z };
  }

  private entered(dto: CreateSettlementDto): Omit<SettlementFigures, 'expected'> {
    return {
      commission: D(dto.commission),
      commissionGst: D(dto.commissionGst ?? 0),
      tds: D(dto.tds ?? 0),
      otherDeductions: D(dto.otherDeductions ?? 0),
      adjustments: D(dto.adjustments ?? 0),
      payout: D(dto.payout),
    };
  }

  private enteredOf(st: AggregatorSettlement): Omit<SettlementFigures, 'expected'> {
    return {
      commission: st.commission,
      commissionGst: st.commissionGst,
      tds: st.tds,
      otherDeductions: st.otherDeductions,
      adjustments: st.adjustments,
      payout: st.payout,
    };
  }

  private async kinds(channelIds: string[]): Promise<Map<string, string>> {
    const ids = [...new Set(channelIds)];
    if (ids.length === 0) return new Map();
    const rows = await this.repo.channelsByIds(ids);
    return new Map(rows.map((c) => [c.id, c.kind as string]));
  }

  private view(r: AggregatorSettlement, channelKind: string | null): SettlementView {
    return {
      id: r.id,
      number: r.number,
      channelId: r.channelId,
      channelKind,
      outletId: r.outletId,
      periodFrom: day(r.periodFrom),
      periodTo: day(r.periodTo),
      payoutDate: day(r.payoutDate),
      reference: r.reference,
      ordersCount: r.ordersCount,
      expected: money(r.expected),
      commission: money(r.commission),
      commissionGst: money(r.commissionGst),
      tds: money(r.tds),
      otherDeductions: money(r.otherDeductions),
      otherNote: r.otherNote,
      adjustments: money(r.adjustments),
      payout: money(r.payout),
      difference: money(r.difference),
      status: r.status,
      postedAt: r.postedAt ? r.postedAt.toISOString() : null,
      createdById: r.createdById,
      createdAt: r.createdAt.toISOString(),
    };
  }

  /** The first date from `from` on that no ledger lock covers (a locked day moves the entry to the next open one). */
  private async firstOpenDate(tx: Tx, tenantId: string, outletId: string, from: string): Promise<string> {
    let date = from;
    for (let i = 0; i <= MAX_DATE_SHIFT; i++) {
      try {
        await this.ledger.assertDateOpen(tenantId, outletId, date, tx);
        return date;
      } catch (e) {
        if (!isDayLocked(e)) throw e;
        date = new Date(Date.parse(`${date}T00:00:00Z`) + 86_400_000).toISOString().slice(0, 10);
      }
    }
    return date;
  }
}
