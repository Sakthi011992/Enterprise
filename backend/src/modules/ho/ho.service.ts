import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { OutletScopeService } from '../../common/tenancy/outlet-scope';
import { addDays, dayWindow } from '../orders/business-day-window';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { approvalView, ApprovalsService } from '../approvals/approvals.service';
import { DecideApprovalDto } from '../approvals/dto/approval.dto';
import { PermissionsService } from '../personas/permissions.service';
import { previousPeriod } from '../multi-outlet/multi-outlet-math';
import {
  buildMetrics,
  dayStatusOf,
  DEVICE_OFFLINE_MS,
  hourSeries,
  ItemKind,
  labourCostFrom,
  mergeTopProducts,
  metricsView,
  MetricsView,
  OutletMetrics,
  parseIdList,
  splitItems,
  sumMetrics,
  trimQty,
} from './ho-math';
import { buildHoWorkbook } from './ho-export';
import { HoRepository, OutletRow } from './ho.repository';

const MAX_RANGE_DAYS = 366;
const DAY_MS = 86_400_000;

export interface HoOutletLine {
  id: string;
  name: string;
  code: string;
  kind: OutletRow['kind'];
  ownership: OutletRow['ownership'];
  timezone: string;
  businessDate: string;
  dayStatus: 'NOT_STARTED' | 'OPEN' | 'LOCKED';
  openOrders: number;
  occupiedTables: number;
  netSalesToday: string;
}

export interface HoSummary {
  from: string;
  to: string;
  compareFrom: string;
  compareTo: string;
  totals: MetricsView;
  outlets: ({ outletId: string; name: string; code: string; kind: OutletRow['kind']; ownership: OutletRow['ownership'] } & MetricsView)[];
}

export interface HoTopProduct {
  productId: string;
  name: string;
  categoryName: string | null;
  qty: number;
  revenue: string;
  byOutlet: { outletId: string; qty: number; revenue: string }[];
}

export interface HoDayCloseLine {
  outletId: string;
  name: string;
  status: 'NOT_STARTED' | 'OPEN' | 'LOCKED';
  cashVariance: string | null;
  lockedAt: string | null;
  lockedBy: string | null;
}

export type HoAlertKind = 'STOCK' | 'DEVICE' | 'APPROVAL' | 'INDENT' | 'DAY';

export interface HoAlert {
  outletId: string;
  outletName: string;
  kind: HoAlertKind;
  text: string;
  ref: string | null;
}

const ALERT_RANK: Record<HoAlertKind, number> = { APPROVAL: 0, INDENT: 1, DAY: 2, STOCK: 3, DEVICE: 4 };
const APPROVAL_LABEL: Record<string, string> = {
  DISCOUNT: 'Discount',
  VOID: 'Void',
  REFUND: 'Refund',
  NO_SALE: 'Cash drawer open',
  TAB_NO_SECURITY: 'Bar tab without security',
};

function assertDate(value: string, field: string): void {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value) || Number.isNaN(Date.parse(`${value}T00:00:00Z`))) {
    throw apiError(400, 'DATE_INVALID', `${field} must be a date (YYYY-MM-DD)`, { field });
  }
}

/** Consolidated head-office views over the outlets the caller can see (PLAN 2.6). */
@Injectable()
export class HoService {
  constructor(
    private repo: HoRepository,
    private scope: OutletScopeService,
    private approvals: ApprovalsService,
    private permissions: PermissionsService,
  ) {}

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /** The outlets asked for, intersected with the caller's scope (403 OUTLET_SCOPE when none is left). */
  private async scoped(auth: AuthUser, raw?: string): Promise<OutletRow[]> {
    const ids = await this.scope.resolveOutletIds(auth, parseIdList(raw));
    const rows = await this.repo.outlets(ids);
    if (rows.length === 0) throw apiError(403, 'OUTLET_SCOPE', 'You do not have access to those outlets.');
    return rows;
  }

  /** `from`/`to` defaults to the business date today at the caller's outlet; validated and bounded. */
  private period(auth: AuthUser, rows: OutletRow[], from?: string, to?: string, now = new Date()) {
    const own = rows.find((r) => r.id === auth.outletId) ?? rows[0];
    const today = businessDateFor(now, own.timezone, '05:00');
    const f = from ?? to ?? today;
    const t = to ?? f;
    assertDate(f, 'from');
    assertDate(t, 'to');
    if (f > t) throw apiError(400, 'DATE_RANGE_INVALID', 'from is after to');
    if ((Date.parse(`${t}T00:00:00Z`) - Date.parse(`${f}T00:00:00Z`)) / DAY_MS >= MAX_RANGE_DAYS) {
      throw apiError(400, 'RANGE_TOO_LONG', `Ask for at most ${MAX_RANGE_DAYS} days at a time`);
    }
    return { from: f, to: t };
  }

  private window(tz: string, from: string, to: string) {
    return { start: dayWindow(from, tz).start, end: dayWindow(to, tz).end };
  }

  // ---------------------------------------------------------------------------
  // GET /ho/outlets
  // ---------------------------------------------------------------------------

  async outlets(auth: AuthUser, outletIds?: string): Promise<{ data: HoOutletLine[] }> {
    const rows = await this.scoped(auth, outletIds);
    const ids = rows.map((r) => r.id);
    const now = new Date();
    const dates = new Map(rows.map((r) => [r.id, businessDateFor(now, r.timezone, '05:00')]));
    const [open, tables, closes] = await Promise.all([
      this.repo.openOrderCounts(ids),
      this.repo.occupiedTableCounts(ids),
      this.repo.zCloses(ids, [...new Set(dates.values())].map(toDateOnly)),
    ]);
    const data = await Promise.all(
      rows.map(async (r): Promise<HoOutletLine> => {
        const businessDate = dates.get(r.id) as string;
        const w = this.window(r.timezone, businessDate, businessDate);
        const [agg, orderCount] = await Promise.all([this.repo.orderAggregate(r.id, w.start, w.end), this.repo.orderCount(r.id, w.start, w.end)]);
        const close = closes.find((c) => c.outletId === r.id && c.businessDate.toISOString().slice(0, 10) === businessDate);
        return {
          id: r.id,
          name: r.name,
          code: r.code,
          kind: r.kind,
          ownership: r.ownership,
          timezone: r.timezone,
          businessDate,
          dayStatus: dayStatusOf({ locked: !!close?.lockedAt, hasClose: !!close, orderCount }),
          openOrders: open.get(r.id) ?? 0,
          occupiedTables: tables.get(r.id) ?? 0,
          netSalesToday: agg.gross.sub(agg.discounts).toFixed(2),
        };
      }),
    );
    return { data };
  }

  // ---------------------------------------------------------------------------
  // GET /ho/summary
  // ---------------------------------------------------------------------------

  async summary(auth: AuthUser, q: { from?: string; to?: string; outletIds?: string }): Promise<HoSummary> {
    const rows = await this.scoped(auth, q.outletIds);
    const { from, to } = this.period(auth, rows, q.from, q.to);
    const prev = previousPeriod(from, to);
    const now = new Date();
    const liquor = await this.repo.liquorTaxClassIds();
    const metrics = await Promise.all(rows.map((r) => this.outletMetrics(r, from, to, prev, liquor, now)));
    return {
      from,
      to,
      compareFrom: prev.from,
      compareTo: prev.to,
      totals: metricsView(sumMetrics(metrics)),
      outlets: rows.map((r, i) => ({
        outletId: r.id,
        name: r.name,
        code: r.code,
        kind: r.kind,
        ownership: r.ownership,
        ...metricsView(metrics[i]),
      })),
    };
  }

  private async outletMetrics(
    r: OutletRow,
    from: string,
    to: string,
    prev: { from: string; to: string },
    liquor: ReadonlySet<string>,
    now: Date,
  ): Promise<OutletMetrics> {
    const cur = this.window(r.timezone, from, to);
    const before = this.window(r.timezone, prev.from, prev.to);
    const [orders, voids, groups, prevAgg, costs] = await Promise.all([
      this.repo.orderAggregate(r.id, cur.start, cur.end),
      this.repo.voidAggregate(r.id, cur.start, cur.end),
      this.repo.itemGroups(r.id, cur.start, cur.end),
      this.repo.orderAggregate(r.id, before.start, before.end),
      this.repo.hourlyCosts(r.id),
    ]);
    const productIds = [...new Set(groups.map((g) => g.productId).filter((x): x is string => !!x))];
    const [cats, attendance] = await Promise.all([
      this.repo.productCategories(productIds),
      costs.size > 0 ? this.repo.attendance(r.id, cur.start, cur.end) : Promise.resolve([] as Awaited<ReturnType<HoRepository['attendance']>>),
    ]);
    const kinds = new Map<string, ItemKind | null>(cats.map((c) => [c.productId, c.ticketKind]));
    return buildMetrics({
      orders,
      voids,
      split: splitItems(groups, liquor, kinds),
      labourCost: labourCostFrom(attendance, costs, now),
      prevNetSales: prevAgg.gross.sub(prevAgg.discounts),
    });
  }

  // ---------------------------------------------------------------------------
  // GET /ho/sales-by-hour
  // ---------------------------------------------------------------------------

  async salesByHour(auth: AuthUser, q: { date?: string; outletIds?: string }) {
    const rows = await this.scoped(auth, q.outletIds);
    const { from: date } = this.period(auth, rows, q.date, q.date);
    const series = await Promise.all(
      rows.map(async (r) => {
        const w = this.window(r.timezone, date, date);
        const hours = await this.repo.salesByHour(auth.tenantId, r.id, r.timezone, w.start, w.end);
        return { outletId: r.id, name: r.name, values: hourSeries(hours) };
      }),
    );
    return { hours: Array.from({ length: 24 }, (_, h) => h), series };
  }

  // ---------------------------------------------------------------------------
  // GET /ho/top-products
  // ---------------------------------------------------------------------------

  async topProducts(auth: AuthUser, q: { from?: string; to?: string; outletIds?: string; limit?: number }): Promise<{ data: HoTopProduct[] }> {
    const rows = await this.scoped(auth, q.outletIds);
    const { from, to } = this.period(auth, rows, q.from, q.to);
    const limit = Math.min(Math.max(q.limit ?? 10, 1), 50);
    const perOutlet = await Promise.all(
      rows.map(async (r) => {
        const w = this.window(r.timezone, from, to);
        return { outletId: r.id, rows: await this.repo.productSales(r.id, w.start, w.end) };
      }),
    );
    const top = mergeTopProducts(perOutlet, limit);
    const cats = await this.repo.productCategories(top.map((t) => t.productId));
    const categoryName = new Map(cats.map((c) => [c.productId, c.categoryName]));
    return {
      data: top.map((t) => ({
        productId: t.productId,
        name: t.name,
        categoryName: categoryName.get(t.productId) ?? null,
        qty: t.qty,
        revenue: t.revenue.toFixed(2),
        byOutlet: t.byOutlet,
      })),
    };
  }

  // ---------------------------------------------------------------------------
  // GET /ho/day-close
  // ---------------------------------------------------------------------------

  async dayClose(auth: AuthUser, q: { date?: string; outletIds?: string }): Promise<{ data: HoDayCloseLine[] }> {
    const rows = await this.scoped(auth, q.outletIds);
    if (q.date) assertDate(q.date, 'date');
    const now = new Date();
    const dateOf = (r: OutletRow) => q.date ?? businessDateFor(now, r.timezone, '05:00');
    const closes = await this.repo.zCloses(rows.map((r) => r.id), [...new Set(rows.map(dateOf))].map(toDateOnly));
    const names = await this.repo.userNames([...new Set(closes.map((c) => c.lockedById).filter((x): x is string => !!x))]);
    const data = await Promise.all(
      rows.map(async (r): Promise<HoDayCloseLine> => {
        const date = dateOf(r);
        const close = closes.find((c) => c.outletId === r.id && c.businessDate.toISOString().slice(0, 10) === date);
        let orderCount = 0;
        if (!close) {
          const w = this.window(r.timezone, date, date);
          orderCount = await this.repo.orderCount(r.id, w.start, w.end);
        }
        const variance = close && close.cashCounted !== null && close.cashExpected !== null ? close.cashCounted.sub(close.cashExpected) : null;
        return {
          outletId: r.id,
          name: r.name,
          status: dayStatusOf({ locked: !!close?.lockedAt, hasClose: !!close, orderCount }),
          cashVariance: variance === null ? null : variance.toFixed(2),
          lockedAt: close?.lockedAt ? close.lockedAt.toISOString() : null,
          lockedBy: close?.lockedById ? names.get(close.lockedById) ?? null : null,
        };
      }),
    );
    return { data };
  }

  // ---------------------------------------------------------------------------
  // GET /ho/alerts
  // ---------------------------------------------------------------------------

  async alerts(auth: AuthUser, outletIds?: string): Promise<{ data: HoAlert[] }> {
    const rows = await this.scoped(auth, outletIds);
    const ids = rows.map((r) => r.id);
    const nameOf = new Map(rows.map((r) => [r.id, r.name]));
    const now = new Date();
    await this.repo.expireStale(ids, now);
    const [stock, devices, pending, indents] = await Promise.all([
      this.repo.stockBelowPar(auth.tenantId, ids),
      this.repo.staleDevices(ids, new Date(now.getTime() - DEVICE_OFFLINE_MS)),
      this.repo.pendingApprovals(ids, 50),
      this.repo.waitingIndents(ids),
    ]);
    const out: HoAlert[] = [];

    for (const s of stock) {
      out.push({
        outletId: s.outletId,
        outletName: nameOf.get(s.outletId) ?? '',
        kind: 'STOCK',
        text: `${s.name} is below par: ${trimQty(s.onHand)} of ${trimQty(s.parLevel)} ${s.baseUnit.toLowerCase()}`,
        ref: s.stockItemId,
      });
    }
    for (const d of devices) {
      const minutes = Math.round((now.getTime() - (d.lastSeenAt as Date).getTime()) / 60_000);
      out.push({ outletId: d.outletId, outletName: nameOf.get(d.outletId) ?? '', kind: 'DEVICE', text: `${d.name} has been offline for ${minutes} min`, ref: d.id });
    }
    for (const a of pending) {
      out.push({
        outletId: a.outletId,
        outletName: a.outlet.name,
        kind: 'APPROVAL',
        text: `${APPROVAL_LABEL[a.type] ?? a.type} approval waiting: ${a.reason}`,
        ref: a.id,
      });
    }
    for (const i of indents) {
      const supplierIn = ids.includes(i.fromOutletId);
      out.push({
        outletId: supplierIn ? i.fromOutletId : i.toOutletId,
        outletName: supplierIn ? i.fromOutlet.name : i.toOutlet.name,
        kind: 'INDENT',
        text: supplierIn ? `Indent ${i.number} from ${i.toOutlet.name} is waiting to be accepted` : `Indent ${i.number} is waiting for ${i.fromOutlet.name}`,
        ref: i.id,
      });
    }

    // Yesterday's day not locked (only where the outlet traded or started the close).
    const yesterday = new Map(rows.map((r) => [r.id, addDays(businessDateFor(now, r.timezone, '05:00'), -1)]));
    const closes = await this.repo.zCloses(ids, [...new Set(yesterday.values())].map(toDateOnly));
    await Promise.all(
      rows.map(async (r) => {
        const date = yesterday.get(r.id) as string;
        const close = closes.find((c) => c.outletId === r.id && c.businessDate.toISOString().slice(0, 10) === date);
        if (close?.lockedAt) return;
        const w = this.window(r.timezone, date, date);
        if (!close && (await this.repo.orderCount(r.id, w.start, w.end)) === 0) return;
        out.push({ outletId: r.id, outletName: r.name, kind: 'DAY', text: `Yesterday (${date}) is not locked`, ref: date });
      }),
    );

    out.sort((a, b) => ALERT_RANK[a.kind] - ALERT_RANK[b.kind] || a.outletName.localeCompare(b.outletName));
    return { data: out };
  }

  // ---------------------------------------------------------------------------
  // Approvals across outlets
  // ---------------------------------------------------------------------------

  /** Pending approvals of every outlet in scope, newest first, with the outlet's name. */
  async approvalsInbox(auth: AuthUser, outletIds?: string) {
    const ids = await this.scope.resolveOutletIds(auth, parseIdList(outletIds));
    await this.repo.expireStale(ids, new Date());
    const rows = await this.repo.pendingApprovals(ids, 100);
    return {
      data: rows.map((a) => ({
        ...approvalView(a),
        outletId: a.outletId,
        outletName: a.outlet.name,
        requestedByName: a.requestedBy.displayName ?? a.requestedBy.username,
        orderNumber: a.order?.orderNumber ?? null,
      })),
    };
  }

  /**
   * Decides an approval of any outlet in scope without switching outlet. The decider's persona AT THE APPROVAL'S
   * OUTLET must grant APPROVE on the key the approval needs; otherwise 403 APPROVAL_FORBIDDEN. The decision itself
   * is `ApprovalsService.decideAt` (the same code as POST /approvals/:id/decide).
   */
  async decide(auth: AuthUser, id: string, dto: DecideApprovalDto) {
    const approval = await this.repo.findApproval(id);
    if (!approval) throw apiError(404, 'APPROVAL_NOT_FOUND', 'Approval not found');
    await this.scope.resolveOutletIds(auth, [approval.outletId]);
    const personaId = await this.repo.personaAt(auth.userId, approval.outletId);
    if (!personaId) throw apiError(403, 'APPROVAL_FORBIDDEN', 'You cannot approve this request');
    const permissions = await this.permissions.forPersona(personaId);
    return this.approvals.decideAt({ tenantId: auth.tenantId, userId: auth.userId }, approval.outletId, { permissions }, id, dto, {
      forbiddenCode: 'APPROVAL_FORBIDDEN',
      audit: { outletId: approval.outletId, viaHeadOffice: true },
    });
  }

  // ---------------------------------------------------------------------------
  // GET /ho/export
  // ---------------------------------------------------------------------------

  async export(auth: AuthUser, q: { from?: string; to?: string; outletIds?: string }) {
    const rows = await this.scoped(auth, q.outletIds);
    const { from, to } = this.period(auth, rows, q.from, q.to);
    const ids = rows.map((r) => r.id).join(',');
    const [summary, top, close] = await Promise.all([
      this.summary(auth, { from, to, outletIds: ids }),
      this.topProducts(auth, { from, to, outletIds: ids, limit: 50 }),
      this.dayClose(auth, { date: to, outletIds: ids }),
    ]);
    const body = await buildHoWorkbook({ summary, topProducts: top.data, dayClose: close.data, outlets: rows });
    return {
      filename: `head-office-${from}-to-${to}.xlsx`,
      contentType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      body,
    };
  }
}

