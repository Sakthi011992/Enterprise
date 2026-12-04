import { Injectable } from '@nestjs/common';
import { Prisma, Shift } from '@prisma/client';
import { toDateOnly } from '../../../common/pricing/business-date';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for shifts and the roster reads. Dates cross this boundary as "YYYY-MM-DD" strings. */
@Injectable()
export class RosterRepository {
  constructor(private prisma: PrismaService) {}

  findShift(id: string, outletId: string, db: Db = this.prisma) {
    return db.shift.findFirst({ where: { id, outletId } });
  }

  shiftsByIds(ids: string[], db: Db = this.prisma) {
    return ids.length ? db.shift.findMany({ where: { id: { in: ids } } }) : Promise.resolve([] as Shift[]);
  }

  /**
   * H-C export: non-cancelled shifts of the outlet whose `date` is in [fromDate, toDate] (inclusive,
   * "YYYY-MM-DD"), ordered by start.
   */
  shiftsBetween(outletId: string, fromDate: string, toDate: string, db: Db = this.prisma) {
    return db.shift.findMany({
      where: { outletId, status: { not: 'CANCELLED' }, date: { gte: toDateOnly(fromDate), lte: toDateOnly(toDate) } },
      orderBy: [{ startAt: 'asc' }, { id: 'asc' }],
    });
  }

  /** One person's non-cancelled shifts with a date in [from, to]. */
  staffShiftsBetween(staffId: string, from: string, to: string, db: Db = this.prisma) {
    return db.shift.findMany({
      where: { staffId, status: { not: 'CANCELLED' }, date: { gte: toDateOnly(from), lte: toDateOnly(to) } },
      orderBy: [{ startAt: 'asc' }, { id: 'asc' }],
    });
  }

  /** The staff member's non-cancelled shifts that overlap [startAt, endAt) (half open). */
  overlapping(staffId: string, startAt: Date, endAt: Date, excludeId?: string, db: Db = this.prisma) {
    return db.shift.findFirst({
      where: {
        staffId,
        status: { not: 'CANCELLED' },
        startAt: { lt: endAt },
        endAt: { gt: startAt },
        ...(excludeId ? { id: { not: excludeId } } : {}),
      },
    });
  }

  /** Non-cancelled DRAFT shifts of the outlet in the date range. */
  draftsBetween(outletId: string, from: string, to: string, db: Db = this.prisma) {
    return db.shift.findMany({
      where: { outletId, status: 'DRAFT', date: { gte: toDateOnly(from), lte: toDateOnly(to) } },
      orderBy: [{ startAt: 'asc' }],
    });
  }

  createShift(tx: Db, data: Prisma.ShiftUncheckedCreateInput) {
    return tx.shift.create({ data });
  }

  async createShifts(tx: Db, data: Prisma.ShiftUncheckedCreateInput[]): Promise<number> {
    if (!data.length) return 0;
    return (await tx.shift.createMany({ data })).count;
  }

  updateShift(tx: Db, id: string, data: Prisma.ShiftUncheckedUpdateInput) {
    return tx.shift.update({ where: { id }, data });
  }

  cancelShifts(tx: Db, ids: string[]) {
    return ids.length ? tx.shift.updateMany({ where: { id: { in: ids } }, data: { status: 'CANCELLED' } }) : Promise.resolve({ count: 0 });
  }

  publishShifts(tx: Db, ids: string[], at: Date) {
    return ids.length
      ? tx.shift.updateMany({ where: { id: { in: ids } }, data: { status: 'PUBLISHED', publishedAt: at } })
      : Promise.resolve({ count: 0 });
  }

  /** PAID orders paid in [from, to): enough to bucket net sales (subtotal - discounts) by business date. */
  paidOrdersBetween(outletId: string, from: Date, to: Date) {
    return this.prisma.order.findMany({
      where: { outletId, status: 'PAID', paidAt: { gte: from, lt: to } },
      select: { paidAt: true, subtotal: true, discountTotal: true },
    });
  }
}
