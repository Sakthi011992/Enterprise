import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for drawer paid-in / paid-out movements. */
@Injectable()
export class CashRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  async outletTimezone(outletId: string, db: Db = this.prisma): Promise<string> {
    const o = await db.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  /** An active, postable account by its stable key (the other side of a movement). */
  findAccountByKey(systemKey: string, db: Db = this.prisma) {
    return db.ledgerAccount.findFirst({ where: { systemKey }, select: { id: true, systemKey: true, isGroup: true, active: true } });
  }

  createMovement(tx: Db, data: Prisma.CashMovementUncheckedCreateInput) {
    return tx.cashMovement.create({ data });
  }

  listForDate(outletId: string, businessDate: Date) {
    return this.prisma.cashMovement.findMany({ where: { outletId, businessDate }, orderBy: { createdAt: 'asc' } });
  }
}
