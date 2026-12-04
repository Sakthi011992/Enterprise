import { Injectable } from '@nestjs/common';
import { toDateOnly } from '../../../common/pricing/business-date';
import { PrismaService } from '../../../prisma/prisma.service';

/** Reads the self-service endpoints need from tables other workstreams own (attendance, tip pools). */
@Injectable()
export class MeRepository {
  constructor(private prisma: PrismaService) {}

  /** The staff member's attendance events in [from, to], oldest first (voided ones included; hr-math ignores them). */
  attendanceEvents(staffId: string, from: Date, to: Date) {
    return this.prisma.attendanceEvent.findMany({
      where: { staffId, at: { gte: from, lte: to } },
      orderBy: [{ at: 'asc' }, { createdAt: 'asc' }],
    });
  }

  /**
   * The staff member's line of the week's tip pool (DRAFT or LOCKED), or null. H-C owns pool computation; this
   * only reads `tip_pools` and `tip_pool_lines` (no tenantId on lines, reached through the pool).
   */
  tipLine(outletId: string, weekStart: string, staffId: string) {
    return this.prisma.tipPool
      .findFirst({
        where: { outletId, weekStart: toDateOnly(weekStart), status: { in: ['DRAFT', 'LOCKED'] } },
        include: { lines: { where: { staffId } } },
      })
      .then((pool) => pool?.lines[0] ?? null);
  }
}
