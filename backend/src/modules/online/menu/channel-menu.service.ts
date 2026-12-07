import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { OnlineChannel, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { adjustPrice, effectivePrice, PriceRounding } from '../../multi-outlet/multi-outlet-math';
import { OnlineHooks } from '../online-hooks';
import { channelPrice, isAggregatorKind, itemRef } from '../online-math';
import { hasDriver } from '../providers/channel-provider';
import { ChannelSyncService } from '../sync/channel-sync.service';
import { MAX_TOGGLE_REFS } from '../sync/sync.types';
import { ChannelMenuRepository } from './channel-menu.repository';
import { PublishMenuDto, PutChannelMenuDto } from './dto/menu.dto';
import { blockingProblems, buildMenuPayload, chunk, FoodType, isLiquorProduct, MenuProblem, menuProblems, PublishGroup, PublishRow } from './menu-rules';

const D = (v: Prisma.Decimal | string | number) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal) => v.toFixed(2);

export interface ChannelMenuItem {
  productId: string;
  variantId: string | null;
  name: string;
  category: string | null;
  outletPrice: string;
  channelPrice: string;
  override: string | null;
  listed: boolean;
  foodType: string | null;
  hasImage: boolean;
  problems: MenuProblem[];
}

export interface ChannelMenu {
  items: ChannelMenuItem[];
  summary: { listed: number; problems: number };
}

export interface PublishResult {
  jobId: string;
  published: number;
  skipped: { productId: string; variantId: string | null; name: string; problems: MenuProblem[] }[];
}

/** Internal row: the API item plus what the publish payload needs. */
interface Row {
  item: ChannelMenuItem;
  publish: Omit<PublishRow, 'foodType' | 'channelPrice'> & { foodType: string | null; channelPrice: Prisma.Decimal };
  liquor: boolean;
}

/**
 * Channel menu (PLAN 2.4): the products listed for a channel at its price, problem checks, publish, and the 86 to
 * item-toggle hook. Prices come from the outlet's effective price (D-7); liquor is never listed (D-4).
 */
@Injectable()
export class ChannelMenuService implements OnModuleInit {
  private readonly logger = new Logger(ChannelMenuService.name);

  constructor(
    private repo: ChannelMenuRepository,
    private sync: ChannelSyncService,
    private audit: AuditTrailService,
    private hooks: OnlineHooks,
  ) {}

  onModuleInit(): void {
    this.hooks.bindOnAvailabilityChanged((outletId, productIds, available) => this.toggleForAvailability(outletId, productIds, available));
  }

  // ---- read ---------------------------------------------------------------------------------------------------

  async getMenu(channelId: string, auth: AuthUser): Promise<ChannelMenu> {
    const channel = await this.loadChannel(channelId, auth);
    const rows = await this.buildRows(channel);
    const items = rows.map((r) => r.item);
    const live = items.filter((i) => i.listed);
    return { items, summary: { listed: live.length, problems: live.filter((i) => blockingProblems(i.problems).length > 0).length } };
  }

  // ---- write --------------------------------------------------------------------------------------------------

  /** PUT /online/channels/:id/menu: per-item channel price override and listed flag (last change per item wins). */
  async putMenu(channelId: string, dto: PutChannelMenuDto, auth: AuthUser): Promise<{ updated: number }> {
    const channel = await this.loadChannel(channelId, auth);
    const merged = new Map<string, { productId: string; variantId: string; price?: string | null; listed?: boolean }>();
    for (const c of dto.changes) {
      const variantId = c.variantId ?? '';
      const key = `${c.productId}|${variantId}`;
      const prev = merged.get(key) ?? { productId: c.productId, variantId };
      merged.set(key, { ...prev, ...(c.price !== undefined ? { price: c.price } : {}), ...(c.listed !== undefined ? { listed: c.listed } : {}) });
    }
    const products = new Map((await this.repo.productsForChanges([...new Set(dto.changes.map((c) => c.productId))])).map((p) => [p.id, p]));
    for (const m of merged.values()) {
      const p = products.get(m.productId);
      if (!p) throw apiError(404, 'PRODUCT_NOT_FOUND', 'A product in the changes does not exist', { productId: m.productId });
      if (m.variantId && !p.variants.some((v) => v.id === m.variantId)) {
        throw apiError(400, 'VARIANT_NOT_FOUND', 'A variant does not belong to its product', { productId: m.productId, variantId: m.variantId });
      }
      if (!m.variantId && p.variants.length > 0) {
        throw apiError(400, 'VARIANT_REQUIRED', 'This product is sold by variant: send the variantId', { productId: m.productId });
      }
    }

    await this.repo.transaction(async (tx) => {
      for (const m of merged.values()) {
        const existing = await this.repo.findChannelItem(tx, channel.id, m.productId, m.variantId);
        const price = m.price !== undefined ? (m.price === null ? null : D(m.price)) : (existing?.price ?? null);
        const listed = m.listed ?? existing?.listed ?? true;
        if (price === null && listed) {
          if (existing) await this.repo.deleteChannelItem(tx, channel.id, m.productId, m.variantId); // back to the default: no row
        } else {
          await this.repo.upsertChannelItem(tx, { tenantId: channel.tenantId, channelId: channel.id, productId: m.productId, variantId: m.variantId, price, listed });
        }
      }
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.channel.menu',
        entity: 'OnlineChannel',
        entityId: channel.id,
        metadata: { kind: channel.kind, changes: merged.size },
      });
    });
    return { updated: merged.size };
  }

  // ---- publish ------------------------------------------------------------------------------------------------

  /** POST /online/channels/:id/publish: builds the menu payload and queues a MENU_PUBLISH job. */
  async publish(channelId: string, dto: PublishMenuDto, auth: AuthUser, now = new Date()): Promise<PublishResult> {
    const channel = await this.loadChannel(channelId, auth);
    if (!isAggregatorKind(channel.kind) || !hasDriver(channel.provider)) {
      throw apiError(400, 'CHANNEL_NOT_PUBLISHABLE', 'Only Swiggy and Zomato channels publish a menu');
    }
    const rows = (await this.buildRows(channel)).filter((r) => r.item.listed);
    const blocked = rows.filter((r) => blockingProblems(r.item.problems).length > 0);
    const brief = (r: Row) => ({ productId: r.item.productId, variantId: r.item.variantId, name: r.item.name, problems: blockingProblems(r.item.problems) });
    if (blocked.length > 0 && !dto.force) {
      throw apiError(409, 'MENU_HAS_PROBLEMS', `${blocked.length} item${blocked.length === 1 ? ' has' : 's have'} problems. Fix them, or publish without them.`, {
        items: blocked.map(brief),
      });
    }
    const sendable = rows.filter((r) => blockingProblems(r.item.problems).length === 0);
    if (sendable.length === 0) throw apiError(400, 'MENU_EMPTY', 'There is nothing to publish');

    const groupIds = [...new Set(sendable.flatMap((r) => r.publish.groupIds))];
    const rawGroups = groupIds.length ? await this.repo.groups(groupIds) : [];
    const rounding = channel.priceRounding as PriceRounding;
    const groups: PublishGroup[] = rawGroups.map((g) => ({
      id: g.id,
      name: g.name,
      minSelect: g.minSelect,
      maxSelect: g.maxSelect,
      options: g.options.map((o) => ({ id: o.id, name: o.name, price: adjustPrice(D(o.priceDelta), D(channel.priceMarkupPercent), rounding) })),
    }));
    const storeRefId = channel.storeRefId ?? (await this.repo.outletCode(channel.outletId))?.code ?? '';
    const payload = buildMenuPayload(
      storeRefId,
      sendable.map((r) => ({ ...r.publish, foodType: r.publish.foodType as FoodType })),
      groups,
      process.env.PUBLIC_BASE_URL,
    );

    const job = await this.repo.transaction(async (tx) => {
      const created = await this.sync.enqueue(tx, { channelId: channel.id, kind: 'MENU_PUBLISH', payload, tenantId: channel.tenantId, outletId: channel.outletId });
      await this.repo.markPublished(tx, channel.id, now);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.channel.publish',
        entity: 'OnlineChannel',
        entityId: channel.id,
        metadata: { kind: channel.kind, items: sendable.length, skipped: blocked.length, forced: !!dto.force },
      });
      return created;
    });
    return { jobId: job.id, published: sendable.length, skipped: blocked.map(brief) };
  }

  // ---- 86 hook ------------------------------------------------------------------------------------------------

  /**
   * An item was 86'd (`available` false) or came back at an outlet: queue an ITEM_TOGGLE for every enabled aggregator
   * channel of the outlet (up to 400 refs per job). Products that are not on a channel's menu are skipped.
   */
  async toggleForAvailability(outletId: string, productIds: string[], available: boolean): Promise<void> {
    const channels = await this.repo.aggregatorChannels(outletId);
    if (channels.length === 0 || productIds.length === 0) return;
    const [products, outletRows, unlisted] = await Promise.all([
      this.repo.productsByIds(productIds),
      this.repo.outletRows(outletId, productIds),
      this.repo.unlistedItems(
        channels.map((c) => c.id),
        productIds,
      ),
    ]);
    const hidden = new Set(outletRows.filter((r) => !r.listed).map((r) => r.productId));
    const off = new Set(unlisted.map((u) => `${u.channelId}|${u.productId}|${u.variantId}`));

    const jobs: { channel: OnlineChannel; refs: string[] }[] = [];
    for (const channel of channels) {
      const refs: string[] = [];
      for (const p of products) {
        if (!p.channels.includes('DELIVERY') || isLiquorProduct(p) || hidden.has(p.id)) continue;
        if (p.variants.length > 0) {
          for (const v of p.variants) if (!off.has(`${channel.id}|${p.id}|${v.id}`)) refs.push(itemRef(p.id, v.id));
        } else if (!off.has(`${channel.id}|${p.id}|`)) {
          refs.push(itemRef(p.id, null));
        }
      }
      if (refs.length > 0) jobs.push({ channel, refs });
    }
    if (jobs.length === 0) return;

    await this.repo.transaction(async (tx) => {
      for (const { channel, refs } of jobs) {
        const storeRefId = channel.storeRefId ?? (await this.repo.outletCode(channel.outletId))?.code ?? '';
        for (const part of chunk(refs, MAX_TOGGLE_REFS)) {
          await this.sync.enqueue(tx, {
            channelId: channel.id,
            kind: 'ITEM_TOGGLE',
            payload: { storeRefId, itemRefs: part, optionRefs: [], enable: available },
            tenantId: channel.tenantId,
            outletId: channel.outletId,
          });
        }
      }
    });
    this.logger.log(`Queued item ${available ? 'enable' : 'disable'} for ${jobs.length} channel(s), ${productIds.length} product(s)`);
  }

  // ---- internals ----------------------------------------------------------------------------------------------

  private async loadChannel(id: string, auth: AuthUser): Promise<OnlineChannel> {
    const channel = await this.repo.findChannel(id, auth.outletId);
    if (!channel) throw apiError(404, 'CHANNEL_NOT_FOUND', 'Online channel not found');
    return channel;
  }

  /** One row per product, or per active variant; outlet prices, channel prices, flags and problems. */
  private async buildRows(channel: OnlineChannel): Promise<Row[]> {
    const products = await this.repo.deliveryProducts();
    if (products.length === 0) return [];
    const ids = products.map((p) => p.id);
    const variantIds = products.flatMap((p) => p.variants.map((v) => v.id));
    const [outletRows, variantPrices, channelItems] = await Promise.all([
      this.repo.outletRows(channel.outletId, ids),
      variantIds.length ? this.repo.variantOutletPrices(channel.outletId, variantIds) : Promise.resolve([] as { variantId: string; price: Prisma.Decimal }[]),
      this.repo.channelItems(channel.id),
    ]);
    const outletRow = new Map(outletRows.map((r) => [r.productId, r]));
    const variantPrice = new Map(variantPrices.map((r) => [r.variantId, r.price]));
    const channelItem = new Map(channelItems.map((r) => [`${r.productId}|${r.variantId}`, r]));
    const markup = D(channel.priceMarkupPercent);
    const rounding = channel.priceRounding as PriceRounding;

    const rows: Row[] = [];
    for (const p of products) {
      const out = outletRow.get(p.id);
      if (out && !out.listed) continue; // the outlet does not sell it, so neither does any channel
      const liquor = isLiquorProduct(p);
      const hasImage = !!p.imageUrl || p.images.length > 0;
      const targets: { variantId: string | null; label: string; basePrice: Prisma.Decimal; outletPrice: Prisma.Decimal }[] =
        p.variants.length > 0
          ? p.variants.map((v) => ({ variantId: v.id, label: `${p.name} (${v.name})`, basePrice: v.price, outletPrice: effectivePrice(D(v.price), variantPrice.get(v.id) ? D(variantPrice.get(v.id)!) : null) }))
          : [{ variantId: null, label: p.name, basePrice: p.price, outletPrice: effectivePrice(D(p.price), out?.price ? D(out.price) : null) }];
      for (const t of targets) {
        const ci = channelItem.get(`${p.id}|${t.variantId ?? ''}`);
        const override = ci?.price ? D(ci.price) : null;
        const price = channelPrice(t.outletPrice, markup, rounding, override);
        const problems = menuProblems({ hasImage, foodType: p.foodType, categoryId: p.categoryId, liquor });
        rows.push({
          liquor,
          item: {
            productId: p.id,
            variantId: t.variantId,
            name: t.label,
            category: p.category?.name ?? null,
            outletPrice: money(t.outletPrice),
            channelPrice: money(price),
            override: override ? money(override) : null,
            listed: !liquor && (ci?.listed ?? true),
            foodType: p.foodType,
            hasImage,
            problems,
          },
          publish: {
            productId: p.id,
            variantId: t.variantId,
            title: t.label,
            description: p.description,
            category: p.category ? { id: p.category.id, name: p.category.name, sortOrder: p.category.sortOrder } : null,
            channelPrice: price,
            foodType: p.foodType,
            imageUrl: p.imageUrl,
            available: !(out?.is86 ?? false),
            sortOrder: p.sortOrder,
            groupIds: p.modifierGroups.map((g) => g.groupId),
          },
        });
      }
    }
    return rows;
  }
}

