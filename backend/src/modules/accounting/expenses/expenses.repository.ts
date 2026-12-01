import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for expenses. */
@Injectable()
export class ExpensesRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  list(where: { outletId: string; from?: Date; to?: Date; category?: string; createdById?: string }) {
    const w: Prisma.ExpenseWhereInput = { outletId: where.outletId, deletedAt: null };
    if (where.from || where.to) w.date = { ...(where.from ? { gte: where.from } : {}), ...(where.to ? { lte: where.to } : {}) };
    if (where.category) w.category = where.category;
    if (where.createdById) w.createdById = where.createdById;
    return this.prisma.expense.findMany({ where: w, orderBy: [{ date: 'desc' }, { createdAt: 'desc' }], take: 1000 });
  }

  /** Row lock so two edits of one expense cannot both reverse and re-post. */
  async lock(tx: Db, id: string): Promise<void> {
    await tx.$queryRaw`SELECT "id" FROM "expenses" WHERE "id" = ${id} FOR UPDATE`;
  }

  findById(id: string, db: Db = this.prisma) {
    return db.expense.findFirst({ where: { id, deletedAt: null } });
  }

  create(tx: Db, data: Prisma.ExpenseUncheckedCreateInput) {
    return tx.expense.create({ data });
  }

  update(tx: Db, id: string, data: Prisma.ExpenseUncheckedUpdateInput) {
    return tx.expense.update({ where: { id }, data });
  }
}
