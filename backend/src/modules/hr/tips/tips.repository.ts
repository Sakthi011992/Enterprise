import { Injectable } from '@nestjs/common';
import { Prisma, TipPoolStatus, TipSplitMethod } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient | PrismaService;

export interface PoolLineData {
  staffId: string;
  points: Prisma.Decimal;
  hours: Prisma.Decimal;
  share: Prisma.Decimal;
  amount: Prisma.Decimal;
  adjustment: Prisma.Decimal;
  adjustNote: string | null;
}

export interface PoolData {
  tenantId: string;
  outletId: string;
  weekStart: string;
  tips: Prisma.Decimal;
  serviceCharge: Prisma.Decimal;
  houseShare: Prisma.Decimal;
  pool: Prisma.Decimal;
  method: TipSplitMethod;
  lines: PoolLineData[];
}

const day = (iso: string) => new Date(`${iso}T00:00:00.000Z`);

/** Data access for the weekly tips pool (Phase 8 H-C). Lines are only ever written through their pool. */
@Injectable()
export class TipsRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 30_000 });
  }

  /** Serialises saves and locks of one outlet-week for the rest of the transaction. */
  async lockWeek(tx: Prisma.TransactionClient, outletId: string, weekStart: string): Promise<void> {
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${`hr-tips:${outletId}:${weekStart}`}))`;
  }

  findPool(outletId: string, weekStart: string, db: Db = this.prisma) {
    return db.tipPool.findUnique({ where: { outletId_weekStart: { outletId, weekStart: day(weekStart) } }, include: { lines: true } });
  }

  /** Tips on PAID payments created in [from, to), optionally without cash. */
  async tipsSum(outletId: string, from: Date, to: Date, includeCash: boolean, db: Db = this.prisma): Promise<Prisma.Decimal> {
    const agg = await db.payment.aggregate({
      where: {
        status: 'PAID',
        createdAt: { gte: from, lt: to },
        order: { outletId },
        ...(includeCash ? {} : { paymentMethod: { not: 'CASH' } }),
      },
      _sum: { tipAmount: true },
    });
    return agg._sum.tipAmount ?? new Prisma.Decimal(0);
  }

  /** Service charge of PAID (or CLOSED) orders paid in [from, to) (created in it when there is no paidAt). */
  async serviceChargeSum(outletId: string, from: Date, to: Date, db: Db = this.prisma): Promise<Prisma.Decimal> {
    const agg = await db.order.aggregate({
      where: {
        outletId,
        status: { in: ['PAID', 'CLOSED'] },
        OR: [{ paidAt: { gte: from, lt: to } }, { paidAt: null, createdAt: { gte: from, lt: to } }],
      },
      _sum: { serviceCharge: true },
    });
    return agg._sum.serviceCharge ?? new Prisma.Decimal(0);
  }

  /** Creates or replaces the DRAFT pool of the week with its lines. Returns the pool id. */
  async saveDraft(tx: Prisma.TransactionClient, p: PoolData): Promise<string> {
    const figures = { tips: p.tips, serviceCharge: p.serviceCharge, houseShare: p.houseShare, pool: p.pool, method: p.method };
    const row = await tx.tipPool.upsert({
      where: { outletId_weekStart: { outletId: p.outletId, weekStart: day(p.weekStart) } },
      create: { tenantId: p.tenantId, outletId: p.outletId, weekStart: day(p.weekStart), status: 'DRAFT', ...figures },
      update: figures,
    });
    await tx.tipPoolLine.deleteMany({ where: { poolId: row.id } });
    if (p.lines.length) {
      await tx.tipPoolLine.createMany({ data: p.lines.map((l) => ({ poolId: row.id, ...l })) });
    }
    return row.id;
  }

  finalise(tx: Prisma.TransactionClient, poolId: string, data: { journalId: string; lockedById: string; lockedAt: Date }) {
    return tx.tipPool.update({ where: { id: poolId }, data: { status: 'LOCKED' as TipPoolStatus, ...data }, include: { lines: true } });
  }

  /** LOCKED pools of the outlets whose week ends (Sunday) in [fromDate, toDate]. */
  lockedPoolsEndingBetween(outletIds: string[], fromDate: string, toDate: string, db: Db = this.prisma) {
    // weekStart + 6 days in [from, to]  <=>  weekStart in [from - 6, to - 6]
    const shift = (iso: string, n: number) => new Date(day(iso).getTime() + n * 86_400_000);
    return db.tipPool.findMany({
      where: { outletId: { in: outletIds }, status: 'LOCKED', weekStart: { gte: shift(fromDate, -6), lte: shift(toDate, -6) } },
      include: { lines: true },
    });
  }
}
