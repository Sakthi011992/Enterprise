import { Injectable } from '@nestjs/common';
import { ChannelKind, ChannelProvider, Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for channels and credentials. Only this class touches Prisma for them. */
@Injectable()
export class ChannelsRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  // ---- channels -----------------------------------------------------------------------------------------------

  list(outletId: string) {
    return this.prisma.onlineChannel.findMany({ where: { outletId }, orderBy: { kind: 'asc' } });
  }

  findInOutlet(id: string, outletId: string, db: Db = this.prisma) {
    return db.onlineChannel.findFirst({ where: { id, outletId } });
  }

  findByKind(outletId: string, kind: ChannelKind) {
    return this.prisma.onlineChannel.findFirst({ where: { outletId, kind } });
  }

  outletCode(outletId: string) {
    return this.prisma.outlet.findFirst({ where: { id: outletId }, select: { code: true } });
  }

  /** The user must be active and assigned to the outlet (they are recorded on auto-accepted orders). */
  userInOutlet(tenantId: string, userId: string, outletId: string) {
    return this.prisma.userOutlet.findFirst({ where: { userId, outletId, user: { tenantId, isActive: true } }, select: { userId: true } });
  }

  create(tx: Db, data: Prisma.OnlineChannelUncheckedCreateInput) {
    return tx.onlineChannel.create({ data });
  }

  update(tx: Db, id: string, data: Prisma.OnlineChannelUncheckedUpdateInput) {
    return tx.onlineChannel.update({ where: { id }, data });
  }

  // ---- credentials --------------------------------------------------------------------------------------------

  /** Finds or creates the tenant's credential row (the webhook token exists from the first look). */
  getOrCreateCredential(tenantId: string, provider: ChannelProvider, webhookToken: string) {
    return this.prisma.channelCredential.upsert({
      where: { tenantId_provider: { tenantId, provider } },
      create: { tenantId, provider, webhookToken },
      update: {},
    });
  }

  updateCredential(id: string, data: Prisma.ChannelCredentialUncheckedUpdateInput) {
    return this.prisma.channelCredential.update({ where: { id }, data });
  }
}
