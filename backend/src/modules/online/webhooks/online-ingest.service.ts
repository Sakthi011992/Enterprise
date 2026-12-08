import { Injectable, Logger } from '@nestjs/common';
import { ChannelKind, ChannelProvider, OnlineChannel, OnlineOrder, Prisma } from '@prisma/client';
import { RealtimeService } from '../../realtime/realtime.service';
import { outletEvent } from '../../realtime/realtime.types';
import { isLiquorProduct } from '../menu/menu-rules';
import { OnlineHooks } from '../online-hooks';
import { aggregatorTotals } from '../online-math';
import { Catalog, catalogKeys, mapLines, unlistedKey } from './ingest-mapping';
import { parseOrderRelay } from './urbanpiper-payload';
import { WebhooksRepository } from './webhooks.repository';

export type IngestResult =
  | { status: 'CREATED' | 'DUPLICATE'; onlineOrderId: string; displayNumber: string; needsAttention: boolean }
  | { status: 'IGNORED'; reason: 'INVALID_PAYLOAD' | 'UNKNOWN_PLATFORM' | 'CHANNEL_NOT_FOUND' | 'CHANNEL_MISMATCH' };

export interface IngestInput {
  tenantId: string;
  body: unknown;
  /** Providers whose channels may receive the order (the webhook allows URBANPIPER, the simulator MOCK). */
  providers: ChannelProvider[];
  /** The simulator names its channel; the webhook finds it by store id. */
  channel?: OnlineChannel;
}

const LABEL: Record<ChannelKind, string> = { SWIGGY: 'Swiggy', ZOMATO: 'Zomato', OWN: 'Online' };
const PREFIX: Record<ChannelKind, string> = { SWIGGY: 'SWG', ZOMATO: 'ZOM', OWN: 'W' };

export function kindOfPlatform(name: string | null): ChannelKind | null {
  if (!name) return null;
  if (name.includes('swiggy')) return 'SWIGGY';
  if (name.includes('zomato')) return 'ZOMATO';
  return null;
}

/**
 * Order ingestion (PLAN 2.4). Idempotent on (channelId, externalId): a platform retry returns the same order. Stores
 * first (the raw payload is kept), then announces: realtime, notification, and auto-accept through the hook. No
 * external call and no wait on the lifecycle: the webhook answers as soon as the row is saved.
 */
@Injectable()
export class OnlineIngestService {
  private readonly logger = new Logger(OnlineIngestService.name);

  constructor(
    private repo: WebhooksRepository,
    private realtime: RealtimeService,
    private hooks: OnlineHooks,
  ) {}

  async ingest(input: IngestInput): Promise<IngestResult> {
    const parsed = parseOrderRelay(input.body);
    if (!parsed) return { status: 'IGNORED', reason: 'INVALID_PAYLOAD' };
    const kind = kindOfPlatform(parsed.platformName);
    if (!kind) {
      this.logger.warn(`Ignoring order ${parsed.externalId}: unknown platform "${parsed.platformName ?? ''}"`);
      return { status: 'IGNORED', reason: 'UNKNOWN_PLATFORM' };
    }
    const channel = input.channel ?? (parsed.storeRef ? await this.repo.findChannelByStore(input.tenantId, parsed.storeRef, kind, input.providers) : null);
    if (!channel) {
      this.logger.warn(`Ignoring ${kind} order ${parsed.externalId}: no channel for store "${parsed.storeRef ?? ''}"`);
      return { status: 'IGNORED', reason: 'CHANNEL_NOT_FOUND' };
    }
    if (channel.kind !== kind) return { status: 'IGNORED', reason: 'CHANNEL_MISMATCH' };

    const existing = await this.repo.findOrderByExternal(channel.id, parsed.externalId);
    if (existing) return this.duplicate(existing);

    const catalog = await this.catalogFor(channel, parsed.items);
    const lines = mapLines(parsed.items, catalog);
    const totals = aggregatorTotals(lines, parsed.packaging, parsed.merchantDiscount);
    const needsAttention = lines.some((l) => l.unmatchedReason !== null);
    const displayNumber = `${PREFIX[kind]}-${(parsed.platformOrderId ?? parsed.externalId).slice(-4).toUpperCase()}`;

    const data: Prisma.OnlineOrderUncheckedCreateInput = {
      tenantId: channel.tenantId,
      outletId: channel.outletId,
      channelId: channel.id,
      kind: channel.kind,
      externalId: parsed.externalId,
      platformOrderId: parsed.platformOrderId,
      displayNumber,
      status: 'PLACED',
      fulfilment: parsed.fulfilment,
      deliveredBy: parsed.deliveryType === 'partner' ? 'PARTNER' : 'SELF',
      paymentMode: 'PREPAID_PLATFORM',
      ecoTax: true, // the platform pays the 5 % GST (CGST Act 9(5)) and invoices the customer: no tax on our side
      customerName: parsed.customerName,
      customerPhone: parsed.customerPhone,
      instructions: parsed.instructions,
      scheduledFor: parsed.scheduledFor,
      lines: lines as unknown as Prisma.InputJsonValue,
      needsAttention,
      subtotal: totals.subtotal,
      packaging: parsed.packaging,
      discount: parsed.merchantDiscount,
      platformDiscount: parsed.platformDiscount,
      tax: new Prisma.Decimal(0),
      total: totals.total,
      otp: parsed.otp,
      rawPayload: input.body as Prisma.InputJsonValue,
      events: { create: [{ kind: 'PLACED', toStatus: 'PLACED', message: `Received from ${LABEL[kind]}` }] },
    };
    if (parsed.address) data.address = parsed.address as unknown as Prisma.InputJsonValue;

    let order: OnlineOrder;
    try {
      order = await this.repo.createOrder(data);
    } catch (err) {
      if ((err as { code?: string }).code === 'P2002') {
        // A retry raced us: the other request stored it.
        const raced = await this.repo.findOrderByExternal(channel.id, parsed.externalId);
        if (raced) return this.duplicate(raced);
      }
      throw err;
    }

    this.realtime.publish([outletEvent(order.outletId, 'online.order', { id: order.id, status: order.status, displayNumber, kind: order.kind })]);
    try {
      await this.repo.createNotification({
        tenantId: order.tenantId,
        outletId: order.outletId,
        title: `New ${LABEL[kind]} order ${displayNumber}`,
        body: `${lines.length} item${lines.length === 1 ? '' : 's'} · ₹${totals.total.toFixed(2)}${needsAttention ? ' · needs attention' : ''}`,
        data: { onlineOrderId: order.id, kind },
      });
    } catch (err) {
      this.logger.warn(`Notification for ${displayNumber} failed: ${(err as Error).message}`);
    }
    // Auto-accept runs after the response; the hook never throws.
    if (channel.autoAccept && !needsAttention) void this.hooks.onPlaced(order.id);

    return { status: 'CREATED', onlineOrderId: order.id, displayNumber, needsAttention };
  }

  private duplicate(order: { id: string; displayNumber: string; needsAttention: boolean }): IngestResult {
    return { status: 'DUPLICATE', onlineOrderId: order.id, displayNumber: order.displayNumber, needsAttention: order.needsAttention };
  }

  private async catalogFor(channel: OnlineChannel, items: Parameters<typeof catalogKeys>[0]): Promise<Catalog> {
    const { productIds, optionIds } = catalogKeys(items);
    const [products, outletRows, unlisted, options] = await Promise.all([
      this.repo.products(productIds),
      this.repo.outletRows(channel.outletId, productIds),
      this.repo.unlistedChannelItems(channel.id, productIds),
      this.repo.options(optionIds),
    ]);
    const outletListed = new Map(outletRows.map((r) => [r.productId, r.listed]));
    return {
      products: new Map(
        products.map((p) => [
          p.id,
          {
            id: p.id,
            isActive: p.isActive,
            deleted: p.deletedAt !== null,
            onDelivery: p.channels.includes('DELIVERY'),
            liquor: isLiquorProduct(p),
            outletListed: outletListed.get(p.id) ?? true,
            variantIds: p.variants.map((v) => v.id),
            groupIds: p.modifierGroups.map((g) => g.groupId),
          },
        ]),
      ),
      options: new Map(options.map((o) => [o.id, o])),
      unlisted: new Set(unlisted.map((u) => unlistedKey(u.productId, u.variantId === '' ? null : u.variantId))),
    };
  }
}
