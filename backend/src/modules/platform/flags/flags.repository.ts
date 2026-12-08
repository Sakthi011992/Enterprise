import { Injectable } from '@nestjs/common';
import { FlagStage } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

/** Data access for feature flags and the flag-tagged diagnostic events behind the error rate. */
@Injectable()
export class FlagsRepository {
  constructor(private prisma: PrismaService) {}

  list() {
    return this.prisma.featureFlag.findMany({ orderBy: { key: 'asc' } });
  }

  find(key: string) {
    return this.prisma.featureFlag.findUnique({ where: { key } });
  }

  update(key: string, data: { stage?: FlagStage; previousStage?: FlagStage | null; killed?: boolean; killedReason?: string | null }) {
    return this.prisma.featureFlag.update({ where: { key }, data });
  }

  /** Events tagged with the flag since `since`: all of them and the ERROR ones (deduplicated rows count by their `count`). */
  async eventStats(flagKey: string, since: Date): Promise<{ total: number; errors: number }> {
    const where = { flagKeys: { has: flagKey }, lastSeenAt: { gte: since } };
    const [all, err] = await Promise.all([
      this.prisma.diagEvent.aggregate({ where, _sum: { count: true } }),
      this.prisma.diagEvent.aggregate({ where: { ...where, severity: 'ERROR' }, _sum: { count: true } }),
    ]);
    return { total: all._sum.count ?? 0, errors: err._sum.count ?? 0 };
  }
}
