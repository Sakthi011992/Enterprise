import { Injectable } from '@nestjs/common';
import { OnlineChannel, OnlineOrder, OnlineOrderEvent, OnlineOrderStatus, Prisma } from '@prisma/client';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

export type ListFilter = {
  outletId: string;
  statuses?: OnlineOrderStatus[];
  kind?: OnlineOrder['kind'];
  from?: Date;
  to?: Date;
  /** No status filter and no `from`: live orders plus anything created since this instant. */
  liveOrSince?: Date;
  take: number;
};

/** Data access for the online order lifecycle (PLAN 2.5). Only this file touches Prisma. */
@Injectable()
export class OnlineOrdersRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  // ------------------------------------------------------------------ reads

  list(f: ListFilter): Promise<OnlineOrder[]> {
    const and: Prisma.OnlineOrderWhereInput[] = [];
    if (f.statuses?.length) and.push({ status: { in: f.statuses } });
    if (f.kind) and.push({ kind: f.kind });
    if (f.from || f.to) and.push({ createdAt: { ...(f.from ? { gte: f.from } : {}), ...(f.to ? { lt: f.to } : {}) } });
    if (f.liveOrSince) {
      and.push({ OR: [{ status: { in: ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'] } }, { createdAt: { gte: f.liveOrSince } }] });
    }
    return this.prisma.onlineOrder.findMany({
      where: { outletId: f.outletId, AND: and },
      orderBy: { createdAt: 'desc' },
      take: f.take,
    });
  }

  findInOutlet(id: string, outletId: string): Promise<OnlineOrder | null> {
    return this.prisma.onlineOrder.findFirst({ where: { id, outletId } });
  }

  /** Inside a transaction: re-read the row so decisions use committed state. */
  findInTx(tx: Db, id: string): Promise<OnlineOrder | null> {
    return tx.onlineOrder.findUnique({ where: { id } });
  }

  /** Cross-tenant lookups for webhook- and hook-driven transitions (no request context). */
  findSystem(id: string): Promise<OnlineOrder | null> {
    return TenantContext.runAsSystem(() => this.prisma.onlineOrder.findUnique({ where: { id } }));
  }

  findByPosOrderSystem(orderId: string): Promise<OnlineOrder | null> {
    return TenantContext.runAsSystem(() => this.prisma.onlineOrder.findUnique({ where: { orderId } }));
  }

  events(onlineOrderId: string): Promise<OnlineOrderEvent[]> {
    return this.prisma.onlineOrderEvent.findMany({ where: { onlineOrderId }, orderBy: { createdAt: 'asc' } });
  }

  channelsByIds(ids: string[]): Promise<OnlineChannel[]> {
    if (ids.length === 0) return Promise.resolve([]);
    return TenantContext.runAsSystem(() => this.prisma.onlineChannel.findMany({ where: { id: { in: ids } } }));
  }

  channel(id: string): Promise<OnlineChannel | null> {
    return TenantContext.runAsSystem(() => this.prisma.onlineChannel.findUnique({ where: { id } }));
  }

  /** PLACED orders of the outlet, oldest first, with what is needed for the alert counters. */
  placedForAlerts(outletId: string): Promise<Pick<OnlineOrder, 'id' | 'channelId' | 'createdAt' | 'needsAttention'>[]> {
    return this.prisma.onlineOrder.findMany({
      where: { outletId, status: 'PLACED' },
      select: { id: true, channelId: true, createdAt: true, needsAttention: true },
      orderBy: { createdAt: 'asc' },
    });
  }

  /** Kitchen state of every real (non-cancellation) ticket of a POS order. */
  async ticketStatuses(orderId: string): Promise<string[]> {
    const rows = await TenantContext.runAsSystem(() =>
      this.prisma.ticket.findMany({ where: { orderId, isCancellation: false }, select: { kdsStatus: true } }),
    );
    return rows.map((r) => r.kdsStatus);
  }

  /** The user as an acting cashier at an outlet: ids and persona, or null if the user has no access any more. */
  async actorFor(userId: string, outletId: string) {
    return TenantContext.runAsSystem(async () => {
      const row = await this.prisma.userOutlet.findUnique({
        where: { userId_outletId: { userId, outletId } },
        include: { user: true, persona: true, outlet: true },
      });
      if (!row || !row.user.isActive || row.user.deletedAt || !row.outlet.isActive) return null;
      return {
        userId: row.user.id,
        username: row.user.username,
        tenantId: row.user.tenantId,
        outletId: row.outletId,
        personaId: row.persona.id,
        personaKey: row.persona.key,
      };
    });
  }

  /** For map-line: the product with what is needed to refuse liquor and to name the line. */
  async productForMapping(id: string, tenantId: string) {
    const p = await this.prisma.product.findFirst({
      where: { id, tenantId, deletedAt: null },
      select: {
        id: true,
        name: true,
        isActive: true,
        taxClass: { select: { isLiquor: true } },
        category: { select: { taxClass: { select: { isLiquor: true } } } },
        variants: { select: { id: true, name: true } },
      },
    });
    if (!p) return null;
    const liquor = p.taxClass ? p.taxClass.isLiquor : (p.category?.taxClass?.isLiquor ?? false);
    return { id: p.id, name: p.name, isActive: p.isActive, liquor, variants: p.variants };
  }

  async optionNames(ids: string[]): Promise<Map<string, string>> {
    if (ids.length === 0) return new Map();
    const rows = await this.prisma.modifierOption.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
    return new Map(rows.map((r) => [r.id, r.name]));
  }

  // ------------------------------------------------------------------ writes (inside a transaction)

  /** Compare-and-set on status. Returns false when another request already moved the order. */
  async claim(tx: Db, id: string, from: OnlineOrderStatus[], data: Prisma.OnlineOrderUncheckedUpdateManyInput): Promise<boolean> {
    const r = await tx.onlineOrder.updateMany({ where: { id, status: { in: from } }, data });
    return r.count === 1;
  }

  update(tx: Db, id: string, data: Prisma.OnlineOrderUncheckedUpdateInput) {
    return tx.onlineOrder.update({ where: { id }, data });
  }

  /** Plain update outside a transaction (map-line). Guarded on status so a concurrent accept wins. */
  async updateIfStatus(id: string, status: OnlineOrderStatus, data: Prisma.OnlineOrderUncheckedUpdateManyInput): Promise<boolean> {
    const r = await this.prisma.onlineOrder.updateMany({ where: { id, status }, data });
    return r.count === 1;
  }

  addEvent(tx: Db, e: { onlineOrderId: string; kind: string; fromStatus?: string | null; toStatus?: string | null; actorId?: string | null; message?: string | null }) {
    const data: Prisma.OnlineOrderEventUncheckedCreateInput = {
      onlineOrderId: e.onlineOrderId,
      kind: e.kind,
      fromStatus: e.fromStatus ?? null,
      toStatus: e.toStatus ?? null,
      actorId: e.actorId ?? null,
      message: e.message ?? null,
    };
    return tx.onlineOrderEvent.create({ data });
  }

  /** Outside a transaction (map-line, notes after commit). */
  addEventNow(e: { onlineOrderId: string; kind: string; actorId?: string | null; message?: string | null }) {
    return this.prisma.onlineOrderEvent.create({
      data: { onlineOrderId: e.onlineOrderId, kind: e.kind, actorId: e.actorId ?? null, message: e.message ?? null },
    });
  }

  /** The outbox row the sync worker (N-B) sends. Payload shape: PLAN 2.3 `pushOrderStatus`. */
  enqueueStatusJob(tx: Db, o: Pick<OnlineOrder, 'id' | 'tenantId' | 'outletId' | 'channelId'>, payload: StatusJobPayload) {
    const data: Prisma.ChannelSyncJobUncheckedCreateInput = {
      tenantId: o.tenantId,
      outletId: o.outletId,
      channelId: o.channelId,
      kind: 'ORDER_STATUS',
      onlineOrderId: o.id,
      payload: payload as unknown as Prisma.InputJsonValue,
    };
    return tx.channelSyncJob.create({ data });
  }
}

export type StatusJobPayload = {
  externalId: string;
  status: 'Acknowledged' | 'Food Ready' | 'Dispatched' | 'Completed' | 'Cancelled';
  reasonCode?: string;
  prepMinutes?: number;
  riderName?: string;
  riderPhone?: string;
  message?: string;
};
