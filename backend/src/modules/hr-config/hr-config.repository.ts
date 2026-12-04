import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

@Injectable()
export class HrConfigRepository {
  constructor(private prisma: PrismaService) {}

  find(outletId: string) {
    return this.prisma.hrConfig.findUnique({ where: { outletId } });
  }

  upsert(tenantId: string, outletId: string, config: Prisma.InputJsonValue, updatedById: string | null) {
    return this.prisma.hrConfig.upsert({
      where: { outletId },
      create: { outletId, tenantId, config, updatedById },
      update: { config, updatedById },
    });
  }
}
