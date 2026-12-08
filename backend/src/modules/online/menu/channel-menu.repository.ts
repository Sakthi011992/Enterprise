import { Injectable } from '@nestjs/common';
import { OnlineChannel, Prisma } from '@prisma/client';

import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

const PRODUCT_SELECT = {
  id: true,
  name: true,
  description: true,
  price: true,
  imageUrl: true,
  categoryId: true,
  foodType: true,
  sortOrder: true,
  channels: true,
  taxClass: { select: { isLiquor: true } },
  category: { select: { id: true, name: true, sortOrder: true, taxClass: { select: { isLiquor: true } } } },
  variants: { where: { isActive: true }, orderBy: [{ sortOrder: 'asc' as const }, { name: 'asc' as const }], select: { id: true, name: true, price: true } },
  images: { select: { id: true }, take: 1 },
  modifierGroups: { select: { groupId: true } },
} satisfies Prisma.ProductSelect;

export type MenuProductRow = Prisma.ProductGetPayload<{ select: typeof PRODUCT_SELECT }>;

/** Data access for the channel menu and the 86 toggles. Only this class touches Prisma for them. */
@Injectable()
export class ChannelMenuRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  findChannel(id: string, outletId: string): Promise<OnlineChannel | null> {
    return this.prisma.onlineChannel.findFirst({ where: { id, outletId } });
  }

  outletCode(outletId: string) {
    return this.prisma.outlet.findFirst({ where: { id: outletId }, select: { code: true } });
  }

  /** Active products that carry the DELIVERY flag: the channel menu's universe. */
  deliveryProducts(): Promise<MenuProductRow[]> {
    return this.prisma.product.findMany({
      where: { deletedAt: null, isActive: true, channels: { has: 'DELIVERY' } },
      select: PRODUCT_SELECT,
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
    });
  }

  productsByIds(ids: string[]): Promise<MenuProductRow[]> {
    return this.prisma.product.findMany({ where: { id: { in: ids }, deletedAt: null, isActive: true }, select: PRODUCT_SELECT });
  }

  /** For validating menu changes: any non-deleted product, with its active variants. */
  productsForChanges(ids: string[]) {
    return this.prisma.product.findMany({
      where: { id: { in: ids }, deletedAt: null },
      select: { id: true, variants: { where: { isActive: true }, select: { id: true } } },
    });
  }

  outletRows(outletId: string, productIds: string[]) {
    return this.prisma.productOutlet.findMany({
      where: { outletId, productId: { in: productIds } },
      select: { productId: true, price: true, listed: true, is86: true },
    });
  }

  variantOutletPrices(outletId: string, variantIds: string[]) {
    return this.prisma.variantOutletPrice.findMany({ where: { outletId, variantId: { in: variantIds } }, select: { variantId: true, price: true } });
  }

  channelItems(channelId: string) {
    return this.prisma.onlineChannelItem.findMany({ where: { channelId }, select: { productId: true, variantId: true, price: true, listed: true } });
  }

  /** Modifier groups shown on delivery channels, with their active options. */
  groups(groupIds: string[]) {
    return this.prisma.modifierGroup.findMany({
      where: { id: { in: groupIds }, isActive: true, showOn: { has: 'DELIVERY' } },
      select: {
        id: true,
        name: true,
        minSelect: true,
        maxSelect: true,
        options: { where: { isActive: true }, orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }], select: { id: true, name: true, priceDelta: true } },
      },
    });
  }

  // ---- writes -------------------------------------------------------------------------------------------------

  findChannelItem(tx: Db, channelId: string, productId: string, variantId: string) {
    return tx.onlineChannelItem.findFirst({ where: { channelId, productId, variantId } });
  }

  upsertChannelItem(tx: Db, row: { tenantId: string; channelId: string; productId: string; variantId: string; price: Prisma.Decimal | null; listed: boolean }) {
    return tx.onlineChannelItem.upsert({
      where: { channelId_productId_variantId: { channelId: row.channelId, productId: row.productId, variantId: row.variantId } },
      create: { tenantId: row.tenantId, channelId: row.channelId, productId: row.productId, variantId: row.variantId, price: row.price, listed: row.listed },
      update: { price: row.price, listed: row.listed },
    });
  }

  deleteChannelItem(tx: Db, channelId: string, productId: string, variantId: string) {
    return tx.onlineChannelItem.deleteMany({ where: { channelId, productId, variantId } });
  }

  markPublished(tx: Db, channelId: string, at: Date) {
    return tx.onlineChannel.update({ where: { id: channelId }, data: { lastMenuPublishAt: at } });
  }

  // ---- 86 -----------------------------------------------------------------------------------------------------

  /** Enabled Swiggy / Zomato channels of the outlet that have a driver. */
  aggregatorChannels(outletId: string): Promise<OnlineChannel[]> {
    return this.prisma.onlineChannel.findMany({
      where: { outletId, enabled: true, kind: { not: 'OWN' }, provider: { in: ['URBANPIPER', 'MOCK'] } },
    });
  }

  unlistedItems(channelIds: string[], productIds: string[]) {
    return this.prisma.onlineChannelItem.findMany({
      where: { channelId: { in: channelIds }, productId: { in: productIds }, listed: false },
      select: { channelId: true, productId: true, variantId: true },
    });
  }
}
