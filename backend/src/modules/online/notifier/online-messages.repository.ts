import { Injectable } from '@nestjs/common';
import { QueueMessageKind } from '@prisma/client';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { PrismaService } from '../../../prisma/prisma.service';

/** Outbox writes and the outlet lookup for own-ordering WhatsApp messages. Only this class touches Prisma here. */
@Injectable()
export class OnlineMessagesRepository {
  constructor(private prisma: PrismaService) {}

  /** A QUEUED outbox row; the Phase 5 sender rebuilds the template from `vars` (neither entry nor booking). */
  createMessage(data: { tenantId: string; kind: QueueMessageKind; toE164: string; body: string; locale: string; vars: Record<string, string> }) {
    return this.prisma.queueMessage.create({
      data: { ...data, entryId: null, reservationId: null, channel: 'WHATSAPP', direction: 'OUT', status: 'QUEUED' },
    });
  }

  outlet(outletId: string): Promise<{ name: string; timezone: string } | null> {
    return TenantContext.runAsSystem(() => this.prisma.outlet.findFirst({ where: { id: outletId }, select: { name: true, timezone: true } }));
  }
}
