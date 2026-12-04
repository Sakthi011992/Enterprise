import { Injectable } from '@nestjs/common';
import { LeaveBalance, LeaveRequest, LeaveStatus, Prisma } from '@prisma/client';
import { toDateOnly } from '../../../common/pricing/business-date';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for leave requests and balances. Dates cross this boundary as "YYYY-MM-DD" strings. */
@Injectable()
export class LeaveRepository {
  constructor(private prisma: PrismaService) {}

  find(id: string, outletId: string, db: Db = this.prisma) {
    return db.leaveRequest.findFirst({ where: { id, outletId } });
  }

  /** Requests of the outlet, newest first. `from`/`to` keep requests that overlap that range. */
  list(outletId: string, q: { statuses?: LeaveStatus[]; from?: string; to?: string; staffId?: string }) {
    return this.prisma.leaveRequest.findMany({
      where: {
        outletId,
        ...(q.statuses?.length ? { status: { in: q.statuses } } : {}),
        ...(q.staffId ? { staffId: q.staffId } : {}),
        ...(q.from ? { toDate: { gte: toDateOnly(q.from) } } : {}),
        ...(q.to ? { fromDate: { lte: toDateOnly(q.to) } } : {}),
      },
      orderBy: [{ fromDate: 'asc' }, { createdAt: 'asc' }],
    });
  }

  /**
   * H-C export: APPROVED requests of the outlet that overlap [fromDate, toDate] (inclusive, "YYYY-MM-DD"),
   * ordered by start date.
   */
  approvedBetween(outletId: string, fromDate: string, toDate: string, db: Db = this.prisma) {
    return db.leaveRequest.findMany({
      where: { outletId, status: 'APPROVED', fromDate: { lte: toDateOnly(toDate) }, toDate: { gte: toDateOnly(fromDate) } },
      orderBy: [{ fromDate: 'asc' }, { createdAt: 'asc' }],
    });
  }

  /** One person's PENDING and APPROVED requests that overlap [from, to] (for the overlap check). */
  activeForStaff(staffId: string, from: string, to: string, db: Db = this.prisma) {
    return db.leaveRequest.findMany({
      where: { staffId, status: { in: ['PENDING', 'APPROVED'] }, fromDate: { lte: toDateOnly(to) }, toDate: { gte: toDateOnly(from) } },
    });
  }

  /** Requests of these staff with a start date in [from, to], any of `statuses` (balances). */
  forStaffStartingBetween(staffIds: string[], statuses: LeaveStatus[], from: string, to: string, db: Db = this.prisma) {
    return staffIds.length
      ? db.leaveRequest.findMany({
          where: { staffId: { in: staffIds }, status: { in: statuses }, fromDate: { gte: toDateOnly(from), lte: toDateOnly(to) } },
        })
      : Promise.resolve([] as LeaveRequest[]);
  }

  create(tx: Db, data: Prisma.LeaveRequestUncheckedCreateInput) {
    return tx.leaveRequest.create({ data });
  }

  update(tx: Db, id: string, data: Prisma.LeaveRequestUncheckedUpdateInput) {
    return tx.leaveRequest.update({ where: { id }, data });
  }

  balances(staffIds: string[], year: number, db: Db = this.prisma) {
    return staffIds.length ? db.leaveBalance.findMany({ where: { staffId: { in: staffIds }, year } }) : Promise.resolve([] as LeaveBalance[]);
  }

  findBalance(staffId: string, typeKey: string, year: number, db: Db = this.prisma) {
    return db.leaveBalance.findFirst({ where: { staffId, typeKey, year } });
  }

  upsertBalance(tx: Db, data: { tenantId: string; staffId: string; typeKey: string; year: number; entitled: Prisma.Decimal; adjusted: Prisma.Decimal }) {
    return tx.leaveBalance.upsert({
      where: { staffId_typeKey_year: { staffId: data.staffId, typeKey: data.typeKey, year: data.year } },
      create: data,
      update: { adjusted: data.adjusted },
    });
  }
}
