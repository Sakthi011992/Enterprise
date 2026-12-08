import { Injectable } from '@nestjs/common';
import { Prisma, SettlementStatus } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

export type Tx = Prisma.TransactionClient;

/** Data access for aggregator settlements and the online orders they settle. Only this class touches Prisma. */
@Injectable()
export class SettlementsRepository {
  constructor(private prisma: PrismaService) {}

  /** The plain client as a transaction-client-shaped handle (the generated delegates are identical). */
  private db(tx?: Tx): Tx {
    return (tx ?? this.prisma) as unknown as Tx;
  }

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  channel(id: string, tx?: Tx) {
    return this.db(tx).onlineChannel.findFirst({ where: { id } });
  }

  channelsByIds(ids: string[]) {
    return this.prisma.onlineChannel.findMany({ where: { id: { in: ids } }, select: { id: true, kind: true } });
  }

  /** COMPLETED online orders of a channel completed in [start, end), oldest first. */
  completedOrders(channelId: string, start: Date, end: Date, tx?: Tx) {
    return this.db(tx).onlineOrder.findMany({
      where: { channelId, status: 'COMPLETED', completedAt: { gte: start, lt: end } },
      select: { id: true, displayNumber: true, completedAt: true, total: true },
      orderBy: { completedAt: 'asc' },
    });
  }

  /** A live (not void) settlement of the channel whose period overlaps [from, to]. */
  findOverlap(channelId: string, from: Date, to: Date, excludeId: string | null, tx?: Tx) {
    return this.db(tx).aggregatorSettlement.findFirst({
      where: {
        channelId,
        status: { not: 'VOID' },
        periodFrom: { lte: to },
        periodTo: { gte: from },
        ...(excludeId ? { id: { not: excludeId } } : {}),
      },
      select: { id: true, number: true },
    });
  }

  create(tx: Tx, data: Prisma.AggregatorSettlementUncheckedCreateInput) {
    return tx.aggregatorSettlement.create({ data });
  }

  update(tx: Tx, id: string, data: Prisma.AggregatorSettlementUncheckedUpdateInput) {
    return tx.aggregatorSettlement.update({ where: { id }, data });
  }

  find(id: string, tx?: Tx) {
    return this.db(tx).aggregatorSettlement.findFirst({ where: { id } });
  }

  list(outletId: string, channelId?: string, status?: SettlementStatus) {
    return this.prisma.aggregatorSettlement.findMany({
      where: { outletId, ...(channelId ? { channelId } : {}), ...(status ? { status } : {}) },
      orderBy: [{ periodFrom: 'desc' }, { number: 'desc' }],
      take: 200,
    });
  }
}
