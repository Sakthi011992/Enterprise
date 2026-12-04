import { Injectable } from '@nestjs/common';
import { Prisma, SwapStatus } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

export const OPEN_SWAP_STATUSES: SwapStatus[] = ['OFFERED', 'ACCEPTED'];

/** Data access for shift swaps. */
@Injectable()
export class SwapsRepository {
  constructor(private prisma: PrismaService) {}

  find(id: string, outletId: string, db: Db = this.prisma) {
    return db.shiftSwap.findFirst({ where: { id, outletId } });
  }

  list(outletId: string, statuses: SwapStatus[]) {
    return this.prisma.shiftSwap.findMany({
      where: { outletId, status: { in: statuses } },
      orderBy: [{ createdAt: 'desc' }],
      take: 200,
    });
  }

  /** Swaps a staff member is part of (as offerer or colleague), newest first. */
  forStaff(staffId: string, statuses: SwapStatus[], db: Db = this.prisma) {
    return db.shiftSwap.findMany({
      where: { status: { in: statuses }, OR: [{ fromStaffId: staffId }, { toStaffId: staffId }] },
      orderBy: [{ createdAt: 'desc' }],
      take: 50,
    });
  }

  openForShift(shiftId: string, db: Db = this.prisma) {
    return db.shiftSwap.findFirst({ where: { shiftId, status: { in: OPEN_SWAP_STATUSES } } });
  }

  create(tx: Db, data: Prisma.ShiftSwapUncheckedCreateInput) {
    return tx.shiftSwap.create({ data });
  }

  update(tx: Db, id: string, data: Prisma.ShiftSwapUncheckedUpdateInput) {
    return tx.shiftSwap.update({ where: { id }, data });
  }

  /** Cancels the open swaps of these shifts (a shift was cancelled, moved or swapped). */
  cancelOpenForShifts(tx: Db, shiftIds: string[], exceptId?: string) {
    return shiftIds.length
      ? tx.shiftSwap.updateMany({
          where: { shiftId: { in: shiftIds }, status: { in: OPEN_SWAP_STATUSES }, ...(exceptId ? { id: { not: exceptId } } : {}) },
          data: { status: 'CANCELLED' },
        })
      : Promise.resolve({ count: 0 });
  }
}
