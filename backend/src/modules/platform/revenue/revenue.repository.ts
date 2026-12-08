import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

const SUB_FULL = { plan: { include: { features: true } }, addons: { include: { addon: true } } } satisfies Prisma.SubscriptionInclude;
export type RevenueSub = Prisma.SubscriptionGetPayload<{ include: typeof SUB_FULL }>;

@Injectable()
export class RevenueRepository {
  constructor(private prisma: PrismaService) {}

  subscriptions(): Promise<RevenueSub[]> {
    return this.prisma.subscription.findMany({ include: SUB_FULL });
  }

  features() {
    return this.prisma.feature.findMany({ orderBy: { sortOrder: 'asc' } });
  }

  featureOverrides() {
    return this.prisma.tenantFeatureOverride.findMany();
  }

  async usageTotals(period: string): Promise<Map<string, number>> {
    const rows = await this.prisma.usageMeter.groupBy({ by: ['key'], where: { period }, _sum: { used: true } });
    return new Map(rows.map((r) => [r.key, r._sum.used ?? 0]));
  }

  cancelledSince(since: Date) {
    return this.prisma.subscription.count({ where: { cancelledAt: { gte: since } } });
  }
}
