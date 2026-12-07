import { Injectable } from '@nestjs/common';
import { OnlineChannel, OnlineOrder, Prisma } from '@prisma/client';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { PrismaService } from '../../../prisma/prisma.service';
import { DocumentNumberRepository } from '../../stock-core/document-number.repository';
import { CatalogueProductRow } from './online-menu';

type Tx = Prisma.TransactionClient;

export type OnlineOrderWithEvents = Prisma.OnlineOrderGetPayload<{ include: { events: true } }>;

export interface PublicOutlet {
  id: string;
  tenantId: string;
  name: string;
  code: string;
  address: string | null;
  phone: string | null;
  timezone: string;
}

const OUTLET_SELECT = { id: true, tenantId: true, name: true, code: true, address: true, phone: true, timezone: true } as const;

const TAX_CLASS = { select: { rate: true, isLiquor: true } } as const;

/** Data access for the public own-ordering API. Only this class touches Prisma for it. */
@Injectable()
export class OnlinePublicRepository {
  constructor(
    private prisma: PrismaService,
    private numbers: DocumentNumberRepository,
  ) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  /** Public routes have no tenant yet, so the lookup runs as system. */
  findOutletByCode(code: string): Promise<PublicOutlet | null> {
    return TenantContext.runAsSystem(() => this.prisma.outlet.findFirst({ where: { code, isActive: true }, select: OUTLET_SELECT }));
  }

  findOutlet(outletId: string): Promise<PublicOutlet | null> {
    return TenantContext.runAsSystem(() => this.prisma.outlet.findFirst({ where: { id: outletId }, select: OUTLET_SELECT }));
  }

  findOwnChannel(outletId: string): Promise<OnlineChannel | null> {
    return this.prisma.onlineChannel.findFirst({ where: { outletId, kind: 'OWN' } });
  }

  /** The configured global GST percentage, or null when none is set. */
  async globalTaxRate(): Promise<Prisma.Decimal | null> {
    const row = await this.prisma.globalTaxSetting.findFirst({ where: { isActive: true }, orderBy: { createdAt: 'desc' }, select: { percentage: true } });
    return row?.percentage ?? null;
  }

  /** Everything `buildCatalogue` needs, for the whole menu or only for `productIds` (a cart). */
  async catalogueData(outletId: string, channelId: string, productIds?: string[]) {
    const [products, productOutlets, variantPrices, channelItems] = await Promise.all([
      this.products(productIds),
      this.prisma.productOutlet.findMany({ where: { outletId }, select: { productId: true, price: true, listed: true, is86: true } }),
      this.prisma.variantOutletPrice.findMany({ where: { outletId }, select: { variantId: true, price: true } }),
      this.prisma.onlineChannelItem.findMany({ where: { channelId }, select: { productId: true, variantId: true, price: true, listed: true } }),
    ]);
    return { products, productOutlets, variantPrices, channelItems };
  }

  private async products(productIds?: string[]): Promise<CatalogueProductRow[]> {
    const rows = await this.prisma.product.findMany({
      where: {
        isActive: true,
        deletedAt: null,
        channels: { has: 'DELIVERY' },
        category: { isActive: true },
        ...(productIds ? { id: { in: productIds } } : {}),
      },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      select: {
        id: true,
        name: true,
        description: true,
        price: true,
        imageUrl: true,
        foodType: true,
        sortOrder: true,
        taxPercentage: true,
        taxClass: TAX_CLASS,
        category: { select: { id: true, name: true, sortOrder: true, taxClass: TAX_CLASS } },
        images: { where: { isPrimary: true }, take: 1, select: { blobPath: true } },
        variants: {
          where: { isActive: true },
          orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
          select: { id: true, name: true, price: true, isDefault: true },
        },
        modifierGroups: {
          where: { group: { isActive: true } },
          orderBy: { sortOrder: 'asc' },
          select: {
            group: {
              select: {
                id: true,
                name: true,
                minSelect: true,
                maxSelect: true,
                showOn: true,
                options: {
                  where: { isActive: true },
                  orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
                  select: { id: true, name: true, priceDelta: true },
                },
              },
            },
          },
        },
      },
    });
    return rows.map((r) => ({
      id: r.id,
      name: r.name,
      description: r.description,
      price: r.price,
      imageUrl: r.imageUrl,
      primaryImagePath: r.images[0]?.blobPath ?? null,
      foodType: r.foodType,
      sortOrder: r.sortOrder,
      taxPercentage: r.taxPercentage,
      taxClass: r.taxClass,
      category: r.category,
      variants: r.variants,
      modifierGroups: r.modifierGroups.map((m) => m.group),
    }));
  }

  // ---- placing and tracking -------------------------------------------------------------------

  /** Next number of the outlet's own-order sequence (document counter `OW:<outletId>`). */
  nextSequence(tx: Tx, tenantId: string, outletId: string): Promise<number> {
    return this.numbers.next(tx, tenantId, `OW:${outletId}`);
  }

  createOrder(tx: Tx, data: Prisma.OnlineOrderUncheckedCreateInput): Promise<OnlineOrder> {
    return tx.onlineOrder.create({ data });
  }

  addEvent(
    tx: Tx,
    data: { onlineOrderId: string; kind: string; fromStatus?: string | null; toStatus?: string | null; message?: string | null },
  ) {
    return tx.onlineOrderEvent.create({ data });
  }

  /** Sets the customer's WhatsApp marketing consent (only ever turned on here, never off). */
  async grantWhatsappConsent(tx: Tx, customerId: string, at: Date): Promise<void> {
    await tx.customer.update({ where: { id: customerId }, data: { consentWhatsapp: true, consentUpdatedAt: at } });
  }

  /** The tracking link is the only key, so the lookup runs as system. */
  findByPublicToken(publicToken: string): Promise<OnlineOrderWithEvents | null> {
    return TenantContext.runAsSystem(() =>
      this.prisma.onlineOrder.findFirst({
        where: { publicToken, kind: 'OWN' },
        include: { events: { orderBy: { createdAt: 'asc' } } },
      }),
    );
  }

  /** PLACED -> CANCELLED by the customer. Returns how many rows changed (0 = it was no longer PLACED). */
  async cancelByCustomer(tx: Tx, id: string, at: Date): Promise<number> {
    const r = await tx.onlineOrder.updateMany({
      where: { id, status: 'PLACED' },
      data: { status: 'CANCELLED', cancelledAt: at, cancelledBy: 'CUSTOMER' },
    });
    return r.count;
  }

  findOrder(id: string): Promise<OnlineOrder | null> {
    return this.prisma.onlineOrder.findFirst({ where: { id } });
  }
}
