import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

export interface PlatformAuditEntry {
  platformUserId?: string | null;
  tenantId?: string | null;
  action: string;
  entity?: string | null;
  entityId?: string | null;
  reason?: string | null;
  metadata?: Record<string, unknown> | null;
  ip?: string | null;
}

@Injectable()
export class PlatformAuditRepository {
  constructor(private prisma: PrismaService) {}

  create(e: PlatformAuditEntry) {
    return this.prisma.platformAuditLog.create({
      data: {
        platformUserId: e.platformUserId ?? null,
        tenantId: e.tenantId ?? null,
        action: e.action,
        entity: e.entity ?? null,
        entityId: e.entityId ?? null,
        reason: e.reason ?? null,
        metadata: e.metadata ? (e.metadata as Prisma.InputJsonValue) : undefined,
        ip: e.ip ?? null,
      },
    });
  }

  countByAction(action: string) {
    return this.prisma.platformAuditLog.count({ where: { action } });
  }

  listForTenant(tenantId: string, take: number) {
    return this.prisma.platformAuditLog.findMany({ where: { tenantId }, orderBy: { createdAt: 'desc' }, take });
  }
}
