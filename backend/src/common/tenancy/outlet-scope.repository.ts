import { Injectable } from '@nestjs/common';
import { OutletOwnership } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

/** Reads behind the franchise scope guard and the head-office outlet scope. Only this class touches Prisma. */
@Injectable()
export class OutletScopeRepository {
  constructor(private prisma: PrismaService) {}

  /** The outlet's ownership, or null when the outlet does not exist (for the caller's tenant). */
  async ownershipOf(outletId: string): Promise<OutletOwnership | null> {
    const row = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { ownership: true } });
    return row?.ownership ?? null;
  }

  /** Ids of the active outlets of `tenantId` where the user has a UserOutlet row. */
  async accessibleOutletIds(userId: string, tenantId: string): Promise<string[]> {
    const rows = await this.prisma.userOutlet.findMany({
      where: { userId, outlet: { tenantId, isActive: true } },
      select: { outletId: true },
      orderBy: { outletId: 'asc' },
    });
    return rows.map((r) => r.outletId);
  }
}
