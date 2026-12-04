import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for house accounts: the customer's guarded balance and the AR sub-ledger rows. */
@Injectable()
export class ReceivablesRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  async outletTimezone(outletId: string, db: Db = this.prisma): Promise<string> {
    const o = await db.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  findCustomer(id: string, db: Db = this.prisma) {
    return db.customer.findFirst({ where: { id } });
  }

  /** Customers with a house account, or without one but still owing. */
  houseCustomers() {
    return this.prisma.customer.findMany({
      where: { erasedAt: null, OR: [{ houseAccountEnabled: true }, { houseBalance: { not: 0 } }] },
      orderBy: { name: 'asc' },
    });
  }

  updateCustomer(tx: Db, id: string, data: Prisma.CustomerUncheckedUpdateInput) {
    return tx.customer.update({ where: { id }, data });
  }

  /**
   * Compare-and-set charge: applies only while the account is enabled, the limit is the one that was read, and
   * `balance + amount <= limit` (expressed as `balance <= limit - amount`). One statement, so two concurrent charges
   * can never both pass the limit. Returns the rows changed (1 or 0).
   */
  async chargeGuarded(db: Db, id: string, limit: Prisma.Decimal, amount: Prisma.Decimal): Promise<number> {
    const r = await db.customer.updateMany({
      where: { id, houseAccountEnabled: true, creditLimit: limit, houseBalance: { lte: limit.minus(amount) } },
      data: { houseBalance: { increment: amount } },
    });
    return r.count;
  }

  /** A settlement only applies while the balance covers it (no advances). Returns the rows changed (1 or 0). */
  async settleGuarded(db: Db, id: string, amount: Prisma.Decimal): Promise<number> {
    const r = await db.customer.updateMany({
      where: { id, houseBalance: { gte: amount } },
      data: { houseBalance: { decrement: amount } },
    });
    return r.count;
  }

  createEntry(db: Db, data: Prisma.HouseAccountEntryUncheckedCreateInput) {
    return db.houseAccountEntry.create({ data });
  }

  entriesForCustomers(customerIds: string[]) {
    if (!customerIds.length) return Promise.resolve([]);
    return this.prisma.houseAccountEntry.findMany({
      where: { customerId: { in: customerIds } },
      orderBy: [{ date: 'asc' }, { createdAt: 'asc' }],
    });
  }

  entriesBetween(customerId: string, from?: Date, to?: Date) {
    const date = from || to ? { ...(from ? { gte: from } : {}), ...(to ? { lte: to } : {}) } : undefined;
    return this.prisma.houseAccountEntry.findMany({
      where: { customerId, ...(date ? { date } : {}) },
      orderBy: [{ date: 'asc' }, { createdAt: 'asc' }],
    });
  }

  async balanceBefore(customerId: string, before: Date): Promise<Prisma.Decimal> {
    const r = await this.prisma.houseAccountEntry.aggregate({ where: { customerId, date: { lt: before } }, _sum: { amount: true } });
    return r._sum.amount ?? new Prisma.Decimal(0);
  }

  findOrder(id: string, db: Db = this.prisma) {
    return db.order.findFirst({ where: { id }, select: { id: true, outletId: true, orderNumber: true } });
  }

  async orderNumbers(ids: string[]): Promise<Map<string, string | null>> {
    if (!ids.length) return new Map();
    const rows = await this.prisma.order.findMany({ where: { id: { in: ids } }, select: { id: true, orderNumber: true } });
    return new Map(rows.map((o) => [o.id, o.orderNumber]));
  }

  /** Cash that entered the drawer without its own journal (the settlement journal already debits CASH). */
  createDrawerMovement(db: Db, data: Prisma.CashMovementUncheckedCreateInput) {
    return db.cashMovement.create({ data });
  }
}
