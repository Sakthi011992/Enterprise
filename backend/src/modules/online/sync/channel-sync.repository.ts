import { Injectable } from '@nestjs/common';
import { ChannelProvider, ChannelSyncJob, OnlineChannel, Prisma, SyncJobStatus } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for the sync outbox. Only this class touches Prisma for `channel_sync_jobs`. */
@Injectable()
export class ChannelSyncRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  // ---- enqueue ------------------------------------------------------------------------------------------------

  findChannel(id: string, db: Db = this.prisma): Promise<OnlineChannel | null> {
    return db.onlineChannel.findFirst({ where: { id } });
  }

  /** The store id we use at the provider: the channel's own, else the outlet code. */
  async storeRefFor(channel: { storeRefId: string | null; outletId: string }, db: Db = this.prisma): Promise<string> {
    if (channel.storeRefId) return channel.storeRefId;
    const outlet = await db.outlet.findFirst({ where: { id: channel.outletId }, select: { code: true } });
    return outlet?.code ?? '';
  }

  createJob(tx: Db, data: Prisma.ChannelSyncJobUncheckedCreateInput): Promise<ChannelSyncJob> {
    return tx.channelSyncJob.create({ data });
  }

  // ---- worker -------------------------------------------------------------------------------------------------

  /**
   * Claims due PENDING jobs: `FOR UPDATE SKIP LOCKED` picks them, then each gets `attempts + 1` and a lease on
   * `nextAttemptAt`, so a second worker (or the next tick) skips them while the external call runs outside any
   * transaction.
   */
  claimDue(now: Date, limit: number, leaseMs: number): Promise<ChannelSyncJob[]> {
    return this.prisma.$transaction(async (tx) => {
      const rows = await tx.$queryRaw<{ id: string }[]>(Prisma.sql`
        SELECT "id" FROM "channel_sync_jobs"
        WHERE "status" = 'PENDING' AND "nextAttemptAt" <= ${now}
        ORDER BY "nextAttemptAt" ASC
        LIMIT ${limit}
        FOR UPDATE SKIP LOCKED`);
      if (rows.length === 0) return [];
      const ids = rows.map((r) => r.id);
      await tx.channelSyncJob.updateMany({
        where: { id: { in: ids } },
        data: { attempts: { increment: 1 }, nextAttemptAt: new Date(now.getTime() + leaseMs) },
      });
      return tx.channelSyncJob.findMany({ where: { id: { in: ids } }, orderBy: { createdAt: 'asc' } });
    });
  }

  updateJob(id: string, data: Prisma.ChannelSyncJobUncheckedUpdateInput): Promise<ChannelSyncJob> {
    return this.prisma.channelSyncJob.update({ where: { id }, data });
  }

  findCredential(tenantId: string, provider: ChannelProvider) {
    return this.prisma.channelCredential.findFirst({ where: { tenantId, provider } });
  }

  findOrder(id: string) {
    return this.prisma.onlineOrder.findFirst({ where: { id }, select: { id: true, externalId: true, displayNumber: true } });
  }

  addOrderEvent(onlineOrderId: string, kind: string, message: string) {
    return this.prisma.onlineOrderEvent.create({ data: { onlineOrderId, kind, message } });
  }

  createNotification(data: { tenantId: string; outletId: string; title: string; body: string; data: Prisma.InputJsonValue }) {
    return this.prisma.notification.create({
      data: { tenantId: data.tenantId, outletId: data.outletId, userId: null, permissionKey: 'online.manage', type: 'alert', title: data.title, body: data.body, data: data.data },
    });
  }

  // ---- pause expiry -------------------------------------------------------------------------------------------

  expiredPauses(now: Date): Promise<OnlineChannel[]> {
    return this.prisma.onlineChannel.findMany({ where: { pausedUntil: { not: null, lte: now } }, take: 50 });
  }

  /** Clears the pause only if it still holds the value we read (a newer pause must survive). */
  async clearPause(tx: Db, id: string, pausedUntil: Date): Promise<boolean> {
    const res = await tx.onlineChannel.updateMany({ where: { id, pausedUntil }, data: { pausedUntil: null } });
    return res.count === 1;
  }

  // ---- sync log -----------------------------------------------------------------------------------------------

  list(where: Prisma.ChannelSyncJobWhereInput, take: number): Promise<ChannelSyncJob[]> {
    return this.prisma.channelSyncJob.findMany({ where, orderBy: { createdAt: 'desc' }, take });
  }

  ordersByIds(ids: string[]) {
    return ids.length
      ? this.prisma.onlineOrder.findMany({ where: { id: { in: ids } }, select: { id: true, displayNumber: true } })
      : Promise.resolve([] as { id: string; displayNumber: string }[]);
  }

  findJobInOutlet(id: string, outletId: string): Promise<ChannelSyncJob | null> {
    return this.prisma.channelSyncJob.findFirst({ where: { id, outletId } });
  }

  resetJob(tx: Db, id: string, now: Date) {
    return tx.channelSyncJob.update({ where: { id }, data: { status: 'PENDING', attempts: 0, nextAttemptAt: now, lastError: null } });
  }

  // ---- callbacks ----------------------------------------------------------------------------------------------

  jobsByReference(tenantId: string, referenceId: string): Promise<ChannelSyncJob[]> {
    return this.prisma.channelSyncJob.findMany({ where: { tenantId, referenceId } });
  }

  setJobOutcome(id: string, status: SyncJobStatus, lastError: string | null, response: Prisma.InputJsonValue | undefined) {
    return this.prisma.channelSyncJob.update({ where: { id }, data: { status, lastError, ...(response !== undefined ? { response } : {}) } });
  }
}
