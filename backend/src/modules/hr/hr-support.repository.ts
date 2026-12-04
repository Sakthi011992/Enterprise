import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

type Tx = Prisma.TransactionClient;

/**
 * Small lookups and writes the H-B services share: outlet, users, notifications and the audit trail.
 * Only repositories touch Prisma.
 */
@Injectable()
export class HrSupportRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  findOutlet(outletId: string) {
    return this.prisma.outlet.findFirst({ where: { id: outletId }, select: { id: true, tenantId: true, name: true, timezone: true } });
  }

  users(ids: string[]) {
    return ids.length
      ? this.prisma.user.findMany({
          where: { id: { in: ids } },
          select: { id: true, username: true, displayName: true, phone: true, isActive: true, deletedAt: true },
        })
      : Promise.resolve([] as { id: string; username: string; displayName: string | null; phone: string | null; isActive: boolean; deletedAt: Date | null }[]);
  }

  userInOutlet(userId: string, outletId: string) {
    return this.prisma.userOutlet.findFirst({ where: { userId, outletId }, select: { userId: true } });
  }

  createNotification(tx: Tx, data: Prisma.NotificationUncheckedCreateInput) {
    return tx.notification.create({ data });
  }

  createAudit(tx: Tx, data: { tenantId: string; actorId: string | null; action: string; entity: string; entityId: string | null; metadata: Prisma.InputJsonValue }) {
    return tx.auditLog.create({ data });
  }
}
