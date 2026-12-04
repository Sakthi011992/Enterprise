import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../../prisma/prisma.service';

/** Outlet access for the payroll export (Phase 8 H-C). Everything else is read through the attendance and tips repositories. */
@Injectable()
export class PayrollRepository {
  constructor(private prisma: PrismaService) {}

  /** The requested outlets the user is assigned to (id, name, timezone). */
  async userOutlets(userId: string, outletIds: string[]) {
    const rows = await this.prisma.userOutlet.findMany({
      where: { userId, outletId: { in: outletIds } },
      select: { outlet: { select: { id: true, name: true, timezone: true } } },
    });
    return rows.map((r) => r.outlet);
  }
}
