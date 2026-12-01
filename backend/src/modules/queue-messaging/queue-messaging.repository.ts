import { Injectable } from '@nestjs/common';
import { Prisma, QueueMessageChannel, QueueMessageKind, QueueMessageStatus } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { TenantContext } from '../../common/tenancy/tenant-context';

export const ACTIVE_STATUSES = ['WAITING', 'ON_HOLD', 'CALLED'] as const;

/** Which current statuses a provider receipt may move a message on from (receipts can arrive out of order). */
const RECEIPT_FROM: Record<'DELIVERED' | 'READ' | 'FAILED', QueueMessageStatus[]> = {
  DELIVERED: ['SENT'],
  READ: ['SENT', 'DELIVERED'],
  FAILED: ['SENT'],
};

/** All Prisma access for the queue messaging outbox, the webhook and inbound replies. */
@Injectable()
export class QueueMessagingRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  // ------------------------------------------------------------------ outbox

  createMessage(
    tx: Prisma.TransactionClient | undefined,
    data: {
      tenantId: string;
      entryId: string | null;
      /** Phase 6: set on booking messages (entryId is then null). */
      reservationId?: string | null;
      channel: QueueMessageChannel;
      kind: QueueMessageKind;
      toE164: string | null;
      body: string;
      locale: string;
    },
  ) {
    return (tx ?? this.prisma).queueMessage.create({ data: { ...data, direction: 'OUT', status: 'QUEUED' } });
  }

  async outletName(tx: Prisma.TransactionClient | undefined, outletId: string): Promise<string> {
    const o = await (tx ?? this.prisma).outlet.findUnique({ where: { id: outletId }, select: { name: true } });
    return o?.name ?? '';
  }

  createInbound(data: { tenantId: string; entryId: string | null; reservationId?: string | null; body: string; locale: string }) {
    return this.prisma.queueMessage.create({
      data: { ...data, direction: 'IN', channel: 'WHATSAPP', status: 'DELIVERED' },
    });
  }

  dueQueued(now: Date, limit: number) {
    return this.prisma.queueMessage.findMany({
      where: { direction: 'OUT', status: 'QUEUED', nextAttemptAt: { lte: now } },
      orderBy: { nextAttemptAt: 'asc' },
      take: limit,
    });
  }

  /**
   * Rows claimed (status SENT) but never confirmed with a providerId, e.g. the process stopped between claim
   * and send. They go back to QUEUED so the next pass retries them (at-least-once delivery).
   */
  async releaseStuck(claimedBefore: Date): Promise<number> {
    const r = await this.prisma.queueMessage.updateMany({
      where: { direction: 'OUT', status: 'SENT', providerId: null, updatedAt: { lt: claimedBefore } },
      data: { status: 'QUEUED' },
    });
    return r.count;
  }

  /** Only one caller wins: the row must still be QUEUED. */
  async claim(id: string): Promise<boolean> {
    const r = await this.prisma.queueMessage.updateMany({
      where: { id, status: 'QUEUED' },
      data: { status: 'SENT', attempts: { increment: 1 } },
    });
    return r.count === 1;
  }

  markSent(id: string, providerId: string) {
    return this.prisma.queueMessage.update({ where: { id }, data: { providerId, error: null } });
  }

  markRetry(id: string, nextAttemptAt: Date, error: string) {
    return this.prisma.queueMessage.update({ where: { id }, data: { status: 'QUEUED', nextAttemptAt, error } });
  }

  markFailed(id: string, error: string) {
    return this.prisma.queueMessage.update({ where: { id }, data: { status: 'FAILED', error } });
  }

  /** Delivery receipt (provider webhook or the log driver). Runs across tenants; never moves a message backwards. */
  advanceStatus(providerId: string, status: 'DELIVERED' | 'READ' | 'FAILED', error?: string): Promise<void> {
    return TenantContext.runAsSystem(async () => {
      await this.prisma.queueMessage.updateMany({
        where: { providerId, status: { in: RECEIPT_FROM[status] } },
        data: { status, ...(error ? { error: error.slice(0, 300) } : {}) },
      });
    });
  }

  // ------------------------------------------------------------------ entries

  findEntry(id: string) {
    return this.prisma.queueEntry.findUnique({ where: { id } });
  }

  /** Newest first. Callers pick the one whose business date is today in the outlet's timezone. */
  findActiveByPhoneHash(phoneHash: string) {
    return this.prisma.queueEntry.findMany({
      where: { phoneHash, status: { in: [...ACTIVE_STATUSES] } },
      orderBy: { createdAt: 'desc' },
      take: 5,
    });
  }

  findLatestByPhoneHash(phoneHash: string) {
    return this.prisma.queueEntry.findFirst({ where: { phoneHash }, orderBy: { createdAt: 'desc' } });
  }

  // ------------------------------------------------------------------ reservations (Phase 6)

  findReservation(id: string) {
    return this.prisma.reservation.findUnique({ where: { id } });
  }

  /** Open bookings of a phone starting in [from, to], earliest first. Runs across tenants (system context). */
  findUpcomingReservationsByPhoneHash(phoneHash: string, from: Date, to: Date) {
    return this.prisma.reservation.findMany({
      where: { phoneHash, status: { in: ['UNCONFIRMED', 'CONFIRMED'] }, startAt: { gte: from, lte: to } },
      orderBy: { startAt: 'asc' },
      take: 5,
    });
  }

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findUnique({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  /** The tenant, when the deployment has exactly one (pilot). Lets an unknown number still get the help text. */
  async soleTenantId(): Promise<string | null> {
    const t = await this.prisma.tenant.findMany({ select: { id: true }, take: 2 });
    return t.length === 1 ? t[0].id : null;
  }

  async setLastReply(entryId: string, lastReply: string): Promise<void> {
    await this.prisma.queueEntry.update({ where: { id: entryId }, data: { lastReply } });
  }

  async hasOutMessageSince(entryId: string, kind: QueueMessageKind, since: Date): Promise<boolean> {
    const n = await this.prisma.queueMessage.count({
      where: { entryId, direction: 'OUT', kind, createdAt: { gte: since } },
    });
    return n > 0;
  }
}
