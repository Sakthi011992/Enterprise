import { Injectable } from '@nestjs/common';
import { Prisma, ReservationStatus, TableStatus } from '@prisma/client';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { PrismaService } from '../../prisma/prisma.service';
import { ACTIVE_STATUSES, OPEN_STATUSES, ReservationRow } from './reservations.types';

type Db = Prisma.TransactionClient;

const WITH_RELS = {
  tables: { select: { tableId: true } },
  customer: { select: { id: true, name: true, tierKey: true } },
} as const;

/**
 * Data access for reservations. Only this class touches Prisma for reservations.
 * `ReservationTable` has no tenantId and is not tenant-scoped: it is only reached through `Reservation`
 * (nested writes and `tables` includes), and never gets a tenantId in a `where`.
 */
@Injectable()
export class ReservationsRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  // ---- outlet, areas, tables, orders ---------------------------------------------------------

  findOutlet(outletId: string) {
    return this.prisma.outlet.findFirst({
      where: { id: outletId },
      select: { id: true, tenantId: true, name: true, code: true, timezone: true, isActive: true },
    });
  }

  /** Public routes have no tenant yet, so the lookup runs as system. */
  findOutletByCode(code: string) {
    return TenantContext.runAsSystem(() =>
      this.prisma.outlet.findFirst({
        where: { code, isActive: true },
        select: { id: true, tenantId: true, name: true, code: true, timezone: true, isActive: true },
      }),
    );
  }

  listAreas(outletId: string) {
    return this.prisma.area.findMany({
      where: { outletId, isActive: true },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      select: { id: true, name: true },
    });
  }

  findArea(id: string, outletId: string) {
    return this.prisma.area.findFirst({ where: { id, outletId, isActive: true }, select: { id: true, name: true } });
  }

  areasByIds(ids: string[]) {
    return ids.length
      ? this.prisma.area.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } })
      : Promise.resolve([] as { id: string; name: string }[]);
  }

  /** Bookable tables: active and not merged into another. */
  bookableTables(outletId: string, db: Db = this.prisma) {
    return db.diningTable.findMany({
      where: { outletId, isActive: true, mergedIntoId: null },
      orderBy: { name: 'asc' },
      select: { id: true, name: true, seats: true, areaId: true, status: true, isActive: true },
    });
  }

  tablesByIds(ids: string[], db: Db = this.prisma) {
    return ids.length
      ? db.diningTable.findMany({
          where: { id: { in: ids } },
          select: { id: true, name: true, seats: true, areaId: true, status: true, outletId: true, isActive: true, mergedIntoId: true },
        })
      : Promise.resolve([] as { id: string; name: string; seats: number; areaId: string; status: TableStatus; outletId: string; isActive: boolean; mergedIntoId: string | null }[]);
  }

  /**
   * Locks the given tables for the rest of the transaction. Concurrent bookings that involve any of the same
   * tables wait here, so the overlap check that follows sees every committed booking (no double booking).
   * Ids are sorted so two transactions never lock in opposite orders.
   */
  async lockTables(tx: Db, tableIds: string[]): Promise<void> {
    if (!tableIds.length) return;
    const ids = [...new Set(tableIds)].sort();
    await tx.$queryRaw`SELECT "id" FROM "dining_tables" WHERE "id" = ANY(${ids}::text[]) ORDER BY "id" FOR UPDATE`;
  }

  findOrder(orderId: string) {
    return this.prisma.order.findFirst({ where: { id: orderId }, select: { id: true, outletId: true, tableId: true, status: true } });
  }

  findOrderTx(tx: Db, orderId: string) {
    return tx.order.findFirst({ where: { id: orderId }, select: { id: true, outletId: true, tableId: true, status: true } });
  }

  /** Orders on these tables since `since` that are not settled yet. */
  countUnsettledOrders(tx: Db, tableIds: string[], since: Date): Promise<number> {
    return tx.order.count({
      where: { tableId: { in: tableIds }, createdAt: { gte: since }, status: { notIn: ['PAID', 'CLOSED', 'VOID', 'REFUNDED'] } },
    });
  }

  // ---- reservations --------------------------------------------------------------------------

  findById(id: string, outletId?: string, db: Db = this.prisma): Promise<ReservationRow | null> {
    return db.reservation.findFirst({ where: { id, ...(outletId ? { outletId } : {}) }, include: WITH_RELS });
  }

  /** Public status page: the token is the only key, so the lookup runs as system. */
  findByPublicToken(publicToken: string): Promise<ReservationRow | null> {
    return TenantContext.runAsSystem(() => this.prisma.reservation.findFirst({ where: { publicToken }, include: WITH_RELS }));
  }

  /** Bookings whose start is in [from, to), by startAt. */
  between(outletId: string, from: Date, to: Date, statuses?: ReservationStatus[]): Promise<ReservationRow[]> {
    return this.prisma.reservation.findMany({
      where: { outletId, startAt: { gte: from, lt: to }, ...(statuses?.length ? { status: { in: statuses } } : {}) },
      orderBy: [{ startAt: 'asc' }, { createdAt: 'asc' }],
      include: WITH_RELS,
    });
  }

  /** Active bookings that overlap [start, end), with their tables. Used by availability. */
  activeOverlapping(outletId: string, start: Date, end: Date, db: Db = this.prisma, excludeId?: string): Promise<ReservationRow[]> {
    return db.reservation.findMany({
      where: {
        outletId,
        status: { in: [...ACTIVE_STATUSES] },
        startAt: { lt: end },
        endAt: { gt: start },
        ...(excludeId ? { id: { not: excludeId } } : {}),
      },
      include: WITH_RELS,
    });
  }

  create(tx: Db, data: Prisma.ReservationUncheckedCreateInput, tableIds: string[]): Promise<ReservationRow> {
    return tx.reservation.create({
      data: { ...data, tables: tableIds.length ? { create: tableIds.map((tableId) => ({ tableId })) } : undefined },
      include: WITH_RELS,
    });
  }

  async update(tx: Db, id: string, data: Prisma.ReservationUncheckedUpdateInput): Promise<ReservationRow> {
    return tx.reservation.update({ where: { id }, data, include: WITH_RELS });
  }

  /** Replaces the assigned tables. */
  async replaceTables(tx: Db, reservationId: string, tableIds: string[]): Promise<void> {
    await tx.reservationTable.deleteMany({ where: { reservationId } });
    if (tableIds.length) await tx.reservationTable.createMany({ data: tableIds.map((tableId) => ({ reservationId, tableId })) });
  }

  /** Compare-and-set on the status: returns 1 when this caller made the change. */
  async transition(tx: Db, id: string, from: ReservationStatus[], data: Prisma.ReservationUncheckedUpdateInput): Promise<number> {
    const res = await tx.reservation.updateMany({ where: { id, status: { in: from } }, data });
    return res.count;
  }

  /** Records a deposit once: only when it is not paid yet. Returns 1 when this caller won. */
  async markDepositPaid(tx: Db, id: string, data: { amount: Prisma.Decimal | number; method: 'CASH' | 'UPI' | 'CARD'; reference: string | null }): Promise<number> {
    const res = await tx.reservation.updateMany({
      where: { id, depositStatus: { in: ['NONE', 'REQUIRED'] }, status: { in: [...ACTIVE_STATUSES] } },
      data: { depositStatus: 'PAID', depositAmount: data.amount, depositMethod: data.method, depositReference: data.reference },
    });
    return res.count;
  }

  /** PAID to APPLIED, once. Returns 1 when this caller won. */
  async markDepositApplied(tx: Db, id: string, orderId: string): Promise<number> {
    const res = await tx.reservation.updateMany({
      where: { id, depositStatus: 'PAID' },
      data: { depositStatus: 'APPLIED', depositOrderId: orderId },
    });
    return res.count;
  }

  /** A SEATED booking with a PAID deposit on one of these tables, seated within the last 24 h. */
  findSeatedWithDeposit(outletId: string, tableId: string, since: Date, db: Db = this.prisma): Promise<ReservationRow | null> {
    return db.reservation.findFirst({
      where: { outletId, status: 'SEATED', depositStatus: 'PAID', seatedAt: { gte: since }, tables: { some: { tableId } } },
      orderBy: { seatedAt: 'desc' },
      include: WITH_RELS,
    });
  }

  /** SEATED bookings that include this table (to auto-complete when its orders are paid). */
  seatedOnTable(tx: Db, outletId: string, tableId: string, since: Date): Promise<ReservationRow[]> {
    return tx.reservation.findMany({
      where: { outletId, status: 'SEATED', seatedAt: { gte: since }, tables: { some: { tableId } } },
      include: WITH_RELS,
    });
  }

  /** Other open bookings that need any of these tables from `until` on (their reserve window has begun). */
  openNeedingTables(tx: Db, tableIds: string[], excludeId: string, now: Date, until: Date): Promise<ReservationRow[]> {
    return tx.reservation.findMany({
      where: {
        id: { not: excludeId },
        status: { in: [...OPEN_STATUSES] },
        startAt: { lte: until },
        endAt: { gt: now },
        tables: { some: { tableId: { in: tableIds } } },
      },
      include: WITH_RELS,
    });
  }

  /** Open bookings starting up to `until` and not over yet (walk-in protection). */
  openStartingBefore(outletId: string, until: Date, now: Date): Promise<ReservationRow[]> {
    return this.prisma.reservation.findMany({
      where: { outletId, status: { in: [...OPEN_STATUSES] }, startAt: { lte: until }, endAt: { gt: now } },
      include: WITH_RELS,
    });
  }

  /** Active online bookings of a phone that have not started yet (limit of 2). */
  countActiveOnlineByPhone(outletId: string, phoneHash: string, now: Date): Promise<number> {
    return this.prisma.reservation.count({
      where: { outletId, phoneHash, source: 'ONLINE', status: { in: [...OPEN_STATUSES] }, endAt: { gt: now } },
    });
  }

  // ---- messages ------------------------------------------------------------------------------

  /** Latest OUT message of each reservation. */
  async lastMessages(reservationIds: string[]) {
    const out = new Map<string, { kind: string | null; status: string }>();
    if (!reservationIds.length) return out;
    const rows = await this.prisma.queueMessage.findMany({
      where: { reservationId: { in: reservationIds }, direction: 'OUT' },
      orderBy: { createdAt: 'desc' },
      select: { reservationId: true, kind: true, status: true },
    });
    for (const r of rows) {
      if (r.reservationId && !out.has(r.reservationId)) out.set(r.reservationId, { kind: r.kind, status: r.status });
    }
    return out;
  }

  async hasOutMessage(reservationId: string, kinds: ('RES_CONFIRMED' | 'RES_CONFIRM_ACK')[]): Promise<boolean> {
    const n = await this.prisma.queueMessage.count({ where: { reservationId, direction: 'OUT', kind: { in: kinds } } });
    return n > 0;
  }

  // ---- jobs (run as system, across tenants) --------------------------------------------------

  async setLastReply(id: string, lastReply: string): Promise<void> {
    await this.prisma.reservation.update({ where: { id }, data: { lastReply } });
  }

  /** Open bookings starting between `from` and `to`. */
  jobCandidates(from: Date, to: Date): Promise<ReservationRow[]> {
    return this.prisma.reservation.findMany({
      where: { status: { in: [...OPEN_STATUSES] }, startAt: { gte: from, lte: to } },
      orderBy: { startAt: 'asc' },
      include: WITH_RELS,
    });
  }

  /** Sets reminderSentAt once. Returns 1 when this caller won. */
  async markReminderSent(tx: Db, id: string, at: Date): Promise<number> {
    const res = await tx.reservation.updateMany({
      where: { id, reminderSentAt: null, status: { in: [...OPEN_STATUSES] } },
      data: { reminderSentAt: at },
    });
    return res.count;
  }

  /** Sets holdAlertedAt once. Returns 1 when this caller won. */
  async markHoldAlerted(id: string, at: Date): Promise<number> {
    const res = await this.prisma.reservation.updateMany({
      where: { id, holdAlertedAt: null, status: { in: [...OPEN_STATUSES] } },
      data: { holdAlertedAt: at },
    });
    return res.count;
  }
}
