import { Injectable } from '@nestjs/common';
import { ChannelKind, ChannelProvider, OnlineChannel, OnlineOrder, Prisma } from '@prisma/client';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { PrismaService } from '../../../prisma/prisma.service';

/** What matching needs to know about a product. */
export interface ProductFacts {
  id: string;
  isActive: boolean;
  deletedAt: Date | null;
  channels: string[];
  taxClass: { isLiquor: boolean } | null;
  category: { taxClass: { isLiquor: boolean } | null } | null;
  variants: { id: string }[];
  modifierGroups: { groupId: string }[];
}

/** Data access for webhooks and ingestion. Only this class touches Prisma for them. */
@Injectable()
export class WebhooksRepository {
  constructor(private prisma: PrismaService) {}

  /** Public webhook lookup: no tenant yet, so it runs as system. */
  credentialByToken(provider: ChannelProvider, webhookToken: string) {
    return TenantContext.runAsSystem(() => this.prisma.channelCredential.findFirst({ where: { provider, webhookToken } }));
  }

  /** The channel of `kind` whose store id is `storeRef` (falling back to the outlet code), for the tenant. */
  async findChannelByStore(tenantId: string, storeRef: string, kind: ChannelKind, providers: ChannelProvider[]): Promise<OnlineChannel | null> {
    const direct = await this.prisma.onlineChannel.findFirst({ where: { tenantId, kind, provider: { in: providers }, storeRefId: storeRef } });
    if (direct) return direct;
    const outlet = await this.prisma.outlet.findFirst({ where: { tenantId, code: storeRef }, select: { id: true } });
    if (!outlet) return null;
    return this.prisma.onlineChannel.findFirst({ where: { tenantId, kind, provider: { in: providers }, outletId: outlet.id, storeRefId: null } });
  }

  findOrderByExternal(channelId: string, externalId: string): Promise<OnlineOrder | null> {
    return this.prisma.onlineOrder.findFirst({ where: { channelId, externalId } });
  }

  /** Status and rider webhooks name the order by the provider's order id (or, failing that, the platform's). */
  findOrderForStatus(tenantId: string, ref: string): Promise<OnlineOrder | null> {
    return this.prisma.onlineOrder.findFirst({
      where: { tenantId, kind: { not: 'OWN' }, OR: [{ externalId: ref }, { platformOrderId: ref }] },
      orderBy: { createdAt: 'desc' },
    });
  }

  // ---- catalog facts for matching -----------------------------------------------------------------------------

  async products(productIds: string[]): Promise<ProductFacts[]> {
    if (productIds.length === 0) return [];
    return this.prisma.product.findMany({
      where: { id: { in: productIds } },
      select: {
        id: true,
        isActive: true,
        deletedAt: true,
        channels: true,
        taxClass: { select: { isLiquor: true } },
        category: { select: { taxClass: { select: { isLiquor: true } } } },
        variants: { where: { isActive: true }, select: { id: true } },
        modifierGroups: { select: { groupId: true } },
      },
    });
  }

  async outletRows(outletId: string, productIds: string[]): Promise<{ productId: string; listed: boolean }[]> {
    if (productIds.length === 0) return [];
    return this.prisma.productOutlet.findMany({ where: { outletId, productId: { in: productIds } }, select: { productId: true, listed: true } });
  }

  async unlistedChannelItems(channelId: string, productIds: string[]): Promise<{ productId: string; variantId: string }[]> {
    if (productIds.length === 0) return [];
    return this.prisma.onlineChannelItem.findMany({ where: { channelId, productId: { in: productIds }, listed: false }, select: { productId: true, variantId: true } });
  }

  async options(optionIds: string[]): Promise<{ id: string; groupId: string; isActive: boolean }[]> {
    if (optionIds.length === 0) return [];
    return this.prisma.modifierOption.findMany({ where: { id: { in: optionIds } }, select: { id: true, groupId: true, isActive: true } });
  }

  // ---- writes -------------------------------------------------------------------------------------------------

  /** The order and its PLACED event in one statement (nested create). */
  createOrder(data: Prisma.OnlineOrderUncheckedCreateInput): Promise<OnlineOrder> {
    return this.prisma.onlineOrder.create({ data });
  }

  createNotification(data: { tenantId: string; outletId: string; title: string; body: string; data: Prisma.InputJsonValue }) {
    return this.prisma.notification.create({
      data: { tenantId: data.tenantId, outletId: data.outletId, userId: null, permissionKey: 'online.orders', type: 'alert', title: data.title, body: data.body, data: data.data },
    });
  }

  addEvent(onlineOrderId: string, kind: string, message: string, extra: { fromStatus?: string; toStatus?: string } = {}) {
    return this.prisma.onlineOrderEvent.create({ data: { onlineOrderId, kind, message, ...extra } });
  }

  updateRider(id: string, data: { riderName?: string; riderPhone?: string; riderStatus?: string }) {
    return this.prisma.onlineOrder.update({ where: { id }, data });
  }
}
