import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

export interface MultiOutletConfigRow {
  tenantId: string;
  franchisorStateCode: string;
  royaltyGstPercent: Prisma.Decimal;
  defaultSupplyGstPercent: Prisma.Decimal;
  allowLiquorInterOutlet: boolean;
}

export interface MultiOutletConfigWrite {
  franchisorStateCode: string;
  royaltyGstPercent: string;
  defaultSupplyGstPercent: string;
  allowLiquorInterOutlet: boolean;
}

@Injectable()
export class MultiOutletConfigRepository {
  constructor(private prisma: PrismaService) {}

  find(tenantId: string): Promise<MultiOutletConfigRow | null> {
    return this.prisma.multiOutletConfig.findUnique({ where: { tenantId } });
  }

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  upsert(tx: Prisma.TransactionClient, tenantId: string, data: MultiOutletConfigWrite): Promise<MultiOutletConfigRow> {
    return tx.multiOutletConfig.upsert({
      where: { tenantId },
      create: { tenantId, ...data },
      update: data,
    });
  }
}
