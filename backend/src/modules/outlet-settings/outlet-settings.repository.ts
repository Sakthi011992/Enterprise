import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

@Injectable()
export class OutletSettingsRepository {
  constructor(private prisma: PrismaService) {}

  find(outletId: string) {
    return this.prisma.outletSettings.findUnique({ where: { outletId } });
  }

  /**
   * True when another outlet of the tenant uses `prefix`. An outlet with no settings row bills with the default
   * prefix INV, so it counts as using it.
   */
  async prefixTaken(tenantId: string, prefix: string, exceptOutletId: string): Promise<boolean> {
    const row = await this.prisma.outletSettings.findFirst({
      where: { invoicePrefix: prefix, outletId: { not: exceptOutletId }, outlet: { tenantId } },
      select: { outletId: true },
    });
    if (row) return true;
    if (prefix !== 'INV') return false;
    const bare = await this.prisma.outlet.findFirst({
      where: { tenantId, id: { not: exceptOutletId }, outletSettings: { is: null } },
      select: { id: true },
    });
    return bare !== null;
  }

  upsert(outletId: string, data: Omit<Prisma.OutletSettingsUncheckedCreateInput, 'outletId'>) {
    return this.prisma.outletSettings.upsert({
      where: { outletId },
      create: { outletId, ...data },
      update: data,
    });
  }
}
