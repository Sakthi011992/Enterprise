import { Injectable } from '@nestjs/common';
import { ApprovalStatus, OrderStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { OPEN_STATUSES, PAID_STATUSES } from './ho-math';

const PAID = PAID_STATUSES as unknown as OrderStatus[];
const OPEN = OPEN_STATUSES as unknown as OrderStatus[];
const ZERO = new Prisma.Decimal(0);

export interface OutletRow {
  id: string;
  name: string;
  code: string;
  kind: 'OUTLET' | 'CENTRAL_KITCHEN';
  ownership: 'COMPANY_OWNED' | 'FRANCHISE';
  timezone: string;
}

export interface StockAlertRow {
  outletId: string;
  stockItemId: string;
  name: string;
  baseUnit: string;
  onHand: Prisma.Decimal;
  parLevel: Prisma.Decimal;
}

/**
 * Data access for head office. Only this class touches Prisma. Every outlet list passed in has already been
 * intersected with the caller's `hoScope`; the tenant extension adds `tenantId` to the models it knows, and the raw
 * queries carry it explicitly. Aggregation is done per outlet in the database (no per-order loops).
 */
@Injectable()
export class HoRepository {
  constructor(private prisma: PrismaService) {}

  outlets(ids: string[]): Promise<OutletRow[]> {
    return this.prisma.outlet.findMany({
      where: { id: { in: ids }, isActive: true },
      select: { id: true, name: true, code: true, kind: true, ownership: true, timezone: true },
      orderBy: { name: 'asc' },
    }) as Promise<OutletRow[]>;
  }

  /** Paid orders of the window: money totals and counts, summed by the database. */
  async orderAggregate(outletId: string, start: Date, end: Date) {
    const r = await this.prisma.order.aggregate({
      where: { outletId, status: { in: PAID }, createdAt: { gte: start, lt: end } },
      _sum: { subtotal: true, discountTotal: true, serviceCharge: true, taxAmount: true, covers: true },
      _count: { _all: true },
    });
    return {
      gross: r._sum.subtotal ?? ZERO,
      discounts: r._sum.discountTotal ?? ZERO,
      serviceCharge: r._sum.serviceCharge ?? ZERO,
      tax: r._sum.taxAmount ?? ZERO,
      orders: r._count._all,
      covers: r._sum.covers ?? 0,
    };
  }

  /** VOID orders of the window (the Z report's `voids`). */
  async voidAggregate(outletId: string, start: Date, end: Date) {
    const r = await this.prisma.order.aggregate({
      where: { outletId, status: OrderStatus.VOID, createdAt: { gte: start, lt: end } },
      _sum: { grandTotal: true },
      _count: { _all: true },
    });
    return { count: r._count._all, amount: r._sum.grandTotal ?? ZERO };
  }

  /** Net-of-discount item sales of paid orders grouped by product and tax class (bounded by the catalogue size). */
  async itemGroups(outletId: string, start: Date, end: Date) {
    const rows = await this.prisma.orderItem.groupBy({
      by: ['productId', 'taxClassId'],
      where: {
        status: { not: 'VOIDED' },
        order: { outletId, status: { in: PAID }, createdAt: { gte: start, lt: end } },
      },
      _sum: { grossAmount: true, discountAmount: true },
    });
    return rows.map((r) => ({
      productId: r.productId,
      taxClassId: r.taxClassId,
      gross: r._sum.grossAmount ?? ZERO,
      discount: r._sum.discountAmount ?? ZERO,
    }));
  }

  /** Quantity and net revenue per product at one outlet. */
  async productSales(outletId: string, start: Date, end: Date) {
    const rows = await this.prisma.orderItem.groupBy({
      by: ['productId', 'productName'],
      where: {
        status: { not: 'VOIDED' },
        productId: { not: null },
        order: { outletId, status: { in: PAID }, createdAt: { gte: start, lt: end } },
      },
      _sum: { quantity: true, grossAmount: true, discountAmount: true },
    });
    return rows.map((r) => ({
      productId: r.productId as string,
      name: r.productName,
      qty: r._sum.quantity ?? 0,
      revenue: (r._sum.grossAmount ?? ZERO).sub(r._sum.discountAmount ?? ZERO),
    }));
  }

  async liquorTaxClassIds(): Promise<Set<string>> {
    const rows = await this.prisma.taxClass.findMany({ where: { isLiquor: true }, select: { id: true } });
    return new Set(rows.map((r) => r.id));
  }

  /** Ticket kind (KOT food / BOT drinks) of each product's category, and the category name. */
  async productCategories(productIds: string[]) {
    if (productIds.length === 0) return [];
    const rows = await this.prisma.product.findMany({
      where: { id: { in: productIds } },
      select: { id: true, category: { select: { name: true, ticketKind: true } } },
    });
    return rows.map((r) => ({ productId: r.id, categoryName: r.category?.name ?? null, ticketKind: (r.category?.ticketKind ?? null) as 'KOT' | 'BOT' | null }));
  }

  /** Sales per outlet-local hour of the window, summed by the database. */
  async salesByHour(tenantId: string, outletId: string, timezone: string, start: Date, end: Date) {
    const rows = await this.prisma.$queryRaw<{ hour: number; net: Prisma.Decimal | null }[]>(Prisma.sql`
      SELECT EXTRACT(HOUR FROM ("createdAt" AT TIME ZONE 'UTC') AT TIME ZONE ${timezone})::int AS hour,
             COALESCE(SUM("subtotal" - "discountTotal"), 0) AS net
      FROM "orders"
      WHERE "tenantId" = ${tenantId} AND "outletId" = ${outletId}
        AND "createdAt" >= ${start} AND "createdAt" < ${end}
        AND "status"::text IN (${Prisma.join(PAID_STATUSES as unknown as string[])})
      GROUP BY 1`);
    return rows.map((r) => ({ hour: Number(r.hour), net: new Prisma.Decimal(r.net ?? 0) }));
  }

  async orderCount(outletId: string, start: Date, end: Date): Promise<number> {
    return this.prisma.order.count({ where: { outletId, createdAt: { gte: start, lt: end } } });
  }

  /** Costed staff of an outlet: staff id -> hourly cost. */
  async hourlyCosts(outletId: string) {
    const rows = await this.prisma.staffProfile.findMany({
      where: { outletId, active: true, hourlyCost: { not: null } },
      select: { id: true, hourlyCost: true },
    });
    return new Map(rows.map((r) => [r.id, r.hourlyCost as Prisma.Decimal]));
  }

  attendance(outletId: string, start: Date, end: Date) {
    return this.prisma.attendanceEvent.findMany({
      where: { outletId, at: { gte: start, lt: end }, voidedAt: null },
      select: { staffId: true, type: true, at: true, voidedAt: true },
      orderBy: { at: 'asc' },
    });
  }

  // ---------------------------------------------------------------------------
  // Live status
  // ---------------------------------------------------------------------------

  async openOrderCounts(outletIds: string[]): Promise<Map<string, number>> {
    const rows = await this.prisma.order.groupBy({
      by: ['outletId'],
      where: { outletId: { in: outletIds }, status: { in: OPEN } },
      _count: { _all: true },
    });
    return new Map(rows.map((r) => [r.outletId as string, r._count._all]));
  }

  async occupiedTableCounts(outletIds: string[]): Promise<Map<string, number>> {
    const rows = await this.prisma.diningTable.groupBy({
      by: ['outletId'],
      where: { outletId: { in: outletIds }, isActive: true, status: { in: ['OCCUPIED', 'BILL_PRINTED'] } },
      _count: { _all: true },
    });
    return new Map(rows.map((r) => [r.outletId, r._count._all]));
  }

  /** Z day closes of the given business dates (date-only), with who locked them. */
  zCloses(outletIds: string[], dates: Date[]) {
    return this.prisma.dayClose.findMany({
      where: { outletId: { in: outletIds }, kind: 'Z', businessDate: { in: dates } },
      select: { outletId: true, businessDate: true, lockedAt: true, lockedById: true, cashCounted: true, cashExpected: true },
    });
  }

  async userNames(ids: string[]): Promise<Map<string, string>> {
    if (ids.length === 0) return new Map();
    const rows = await this.prisma.user.findMany({ where: { id: { in: ids } }, select: { id: true, displayName: true, username: true } });
    return new Map(rows.map((r) => [r.id, r.displayName ?? r.username]));
  }

  // ---------------------------------------------------------------------------
  // Alerts
  // ---------------------------------------------------------------------------

  /** Top 5 stock lines below par per outlet (par > 0), worst shortfall first. */
  async stockBelowPar(tenantId: string, outletIds: string[]): Promise<StockAlertRow[]> {
    if (outletIds.length === 0) return [];
    const rows = await this.prisma.$queryRaw<
      { outletId: string; stockItemId: string; name: string; baseUnit: string; onHand: Prisma.Decimal; parLevel: Prisma.Decimal }[]
    >(Prisma.sql`
      SELECT t."outletId", t."stockItemId", t."name", t."baseUnit"::text AS "baseUnit", t."onHand", t."parLevel"
      FROM (
        SELECT l."outletId", sl."stockItemId", i."name", i."baseUnit", sl."onHand", sl."parLevel",
               ROW_NUMBER() OVER (PARTITION BY l."outletId" ORDER BY (sl."parLevel" - sl."onHand") / sl."parLevel" DESC, i."name") AS rn
        FROM "stock_levels" sl
        JOIN "stock_locations" l ON l."id" = sl."locationId"
        JOIN "stock_items" i ON i."id" = sl."stockItemId"
        WHERE l."tenantId" = ${tenantId} AND l."outletId" IN (${Prisma.join(outletIds)})
          AND l."isActive" = true AND i."isActive" = true
          AND sl."parLevel" > 0 AND sl."onHand" < sl."parLevel"
      ) t
      WHERE t.rn <= 5
      ORDER BY t."outletId", t.rn`);
    return rows.map((r) => ({ ...r, onHand: new Prisma.Decimal(r.onHand), parLevel: new Prisma.Decimal(r.parLevel) }));
  }

  /** Active devices not seen since `before`. */
  staleDevices(outletIds: string[], before: Date) {
    return this.prisma.device.findMany({
      where: { outletId: { in: outletIds }, isActive: true, lastSeenAt: { not: null, lt: before } },
      select: { id: true, outletId: true, name: true, lastSeenAt: true },
      orderBy: { lastSeenAt: 'asc' },
      take: 50,
    });
  }

  /** Submitted indents waiting for a supplier, where either side is in scope. */
  waitingIndents(outletIds: string[]) {
    return this.prisma.indent.findMany({
      where: { status: 'SUBMITTED', OR: [{ fromOutletId: { in: outletIds } }, { toOutletId: { in: outletIds } }] },
      select: {
        id: true,
        number: true,
        fromOutletId: true,
        toOutletId: true,
        fromOutlet: { select: { name: true } },
        toOutlet: { select: { name: true } },
      },
      orderBy: { submittedAt: 'asc' },
      take: 50,
    });
  }

  // ---------------------------------------------------------------------------
  // Approvals
  // ---------------------------------------------------------------------------

  expireStale(outletIds: string[], now: Date) {
    return this.prisma.approval.updateMany({
      where: { outletId: { in: outletIds }, status: ApprovalStatus.PENDING, expiresAt: { lt: now } },
      data: { status: ApprovalStatus.EXPIRED },
    });
  }

  pendingApprovals(outletIds: string[], take: number) {
    return this.prisma.approval.findMany({
      where: { outletId: { in: outletIds }, status: ApprovalStatus.PENDING },
      include: {
        outlet: { select: { name: true } },
        requestedBy: { select: { displayName: true, username: true } },
        order: { select: { orderNumber: true } },
      },
      orderBy: { createdAt: 'desc' },
      take,
    });
  }

  findApproval(id: string) {
    return this.prisma.approval.findFirst({ where: { id }, select: { id: true, outletId: true } });
  }

  /** The persona the user holds at an outlet, or null when they have no access there. */
  async personaAt(userId: string, outletId: string): Promise<string | null> {
    const row = await this.prisma.userOutlet.findUnique({ where: { userId_outletId: { userId, outletId } }, select: { personaId: true } });
    return row?.personaId ?? null;
  }
}
