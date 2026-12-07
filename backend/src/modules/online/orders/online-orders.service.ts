import { Inject, Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { OnlineOrder, OnlineOrderStatus, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { legacyRoleFor } from '../../auth/legacy-role';
import { PermissionsService } from '../../personas/permissions.service';
import { outletEvent } from '../../realtime/realtime.types';
import { RealtimeService } from '../../realtime/realtime.service';
import { canTransition, isAggregatorKind, secondsLeftToAccept } from '../online-math';
import { OnlineHooks, OnlineNotifyEvent } from '../online-hooks';
import { EXTERNAL_ORDER_PORT, ExternalOrderPort } from './external-order.port';
import { AcceptOnlineOrderDto, CancelOnlineOrderDto, CompleteOnlineOrderDto, DispatchOnlineOrderDto, ListOnlineOrdersQueryDto, MapLineDto, RejectOnlineOrderDto } from './dto/online-orders.dto';
import { anyUnmatched, boardOrder, readLines, toDetail, toExternalLines, toSummary } from './online-order-view';
import { OnlineOrdersRepository, StatusJobPayload } from './online-orders.repository';

const ALL_STATUSES: OnlineOrderStatus[] = ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED', 'COMPLETED', 'CANCELLED'];
const LIVE: OnlineOrderStatus[] = ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'];
const DAY_MS = 86_400_000;
const LIST_LIMIT = 300;

/** Rider data from the platform. N-B may send either spelling; both are read. */
export type RiderInfo = {
  name?: string | null;
  phone?: string | null;
  status?: string | null;
  riderName?: string | null;
  riderPhone?: string | null;
  riderStatus?: string | null;
};

/** The binder interface N-B declares in `online-hooks.ts` (`bindTransitions`). Webhook-driven moves, actor = platform. */
export interface OnlineOrderTransitions {
  platformDispatched(id: string, rider?: RiderInfo): Promise<void>;
  platformCompleted(id: string): Promise<void>;
  platformCancelled(id: string, by: 'PLATFORM' | 'CUSTOMER', reasonCode?: string): Promise<void>;
  riderUpdate(id: string, rider: RiderInfo): Promise<void>;
}

type HooksWithTransitions = OnlineHooks & { bindTransitions?: (t: OnlineOrderTransitions) => void };

type Move = {
  from: OnlineOrderStatus[];
  to: OnlineOrderStatus;
  /** null = the platform or the system. */
  actor: AuthUser | null;
  data?: Prisma.OnlineOrderUncheckedUpdateManyInput;
  action: string;
  message?: string;
  /** Runs inside the transaction after the claim; may return more columns to write. */
  extra?: (tx: Prisma.TransactionClient, o: OnlineOrder) => Promise<Prisma.OnlineOrderUncheckedUpdateInput | void>;
  /** Pushed to the platform (aggregators only, written to the outbox in the same transaction). */
  job?: Omit<StatusJobPayload, 'externalId'>;
  notify?: OnlineNotifyEvent;
  /** Lost race or wrong state: return null instead of throwing (platform and auto moves). */
  quiet?: boolean;
};

/**
 * Online order lifecycle (PLAN 2.5): list, detail, alerts, map-line, accept, reject, ready, dispatch, complete,
 * cancel and the platform-driven transitions. Every move is a compare-and-set on status inside one transaction
 * together with its event, audit row and (for aggregators) the outbox job. Realtime, KOT and customer
 * notifications run after the commit.
 */
@Injectable()
export class OnlineOrdersService implements OnModuleInit, OnlineOrderTransitions {
  private readonly logger = new Logger(OnlineOrdersService.name);

  constructor(
    private repo: OnlineOrdersRepository,
    @Inject(EXTERNAL_ORDER_PORT) private external: ExternalOrderPort,
    private audit: AuditTrailService,
    private permissions: PermissionsService,
    private realtime: RealtimeService,
    private hooks: OnlineHooks,
  ) {}

  onModuleInit(): void {
    this.hooks.bindOnPlaced((id) => this.autoAccept(id));
    this.hooks.bindOnOrderTicketsDone((orderId) => this.onTicketsDone(orderId));
    // N-B declares `bindTransitions` in online-hooks.ts; until that file is merged this is a no-op.
    (this.hooks as HooksWithTransitions).bindTransitions?.(this);
  }

  // ===================================================================== reads

  async list(q: ListOnlineOrdersQueryDto, auth: AuthUser, now = new Date()) {
    const statuses = parseStatuses(q.status);
    const from = q.from ? new Date(q.from) : undefined;
    const to = q.to ? new Date(q.to) : undefined;
    const rows = await this.repo.list({
      outletId: auth.outletId,
      statuses,
      kind: q.kind,
      from,
      to,
      liveOrSince: !statuses && !from ? new Date(now.getTime() - DAY_MS) : undefined,
      take: LIST_LIMIT,
    });
    if (!statuses) rows.sort(boardOrder);
    const channels = new Map((await this.repo.channelsByIds([...new Set(rows.map((r) => r.channelId))])).map((c) => [c.id, c]));
    return { data: rows.map((r) => toSummary(r, channels.get(r.channelId), now)) };
  }

  async detail(id: string, auth: AuthUser, now = new Date()) {
    const o = await this.own(id, auth);
    const [events, channel] = await Promise.all([this.repo.events(o.id), this.repo.channel(o.channelId)]);
    return toDetail(o, events, channel ?? undefined, this.permissions.check(auth, 'online.orders', 'EDIT'), now);
  }

  /** `GET /online/orders/alerts`: PLACED orders waiting, the time left on the oldest, and how many need mapping. */
  async alerts(auth: AuthUser, now = new Date()) {
    const placed = await this.repo.placedForAlerts(auth.outletId);
    const channels = new Map((await this.repo.channelsByIds([...new Set(placed.map((p) => p.channelId))])).map((c) => [c.id, c]));
    const oldest = placed[0];
    return {
      placed: placed.length,
      oldestSecondsLeft: oldest ? secondsLeftToAccept(oldest.createdAt, channels.get(oldest.channelId)?.acceptWithinSec ?? 180, now) : 0,
      needsAttention: placed.filter((p) => p.needsAttention).length,
    };
  }

  // ===================================================================== map-line

  async mapLine(id: string, dto: MapLineDto, auth: AuthUser) {
    const o = await this.own(id, auth);
    if (o.status !== 'PLACED') throw invalid(o, 'PLACED', 'Lines can only be mapped before the order is accepted');
    const lines = readLines(o).map((l) => ({ ...l, modifiers: l.modifiers.map((m) => ({ ...m })) }));
    const line = lines[dto.index];
    if (!line) throw apiError(400, 'LINE_INDEX_INVALID', 'This order has no such line', { index: dto.index });

    const product = await this.repo.productForMapping(dto.productId, auth.tenantId);
    if (!product || !product.isActive) throw apiError(404, 'PRODUCT_NOT_FOUND', 'Product not found');
    if (product.liquor) throw apiError(409, 'LIQUOR_NOT_ALLOWED', 'Liquor cannot be sold on online channels');
    const variantId = dto.variantId ?? null;
    if (variantId && !product.variants.some((v) => v.id === variantId)) {
      throw apiError(404, 'VARIANT_NOT_FOUND', 'Variant not found for this product');
    }
    const optionIds = [...new Set(dto.modifierOptionIds ?? [])];
    const names = await this.repo.optionNames(optionIds);
    const missing = optionIds.filter((x) => !names.has(x));
    if (missing.length) throw apiError(404, 'OPTION_NOT_FOUND', 'Modifier option not found', { optionIds: missing });

    line.productId = product.id;
    line.variantId = variantId;
    // Offered option ids fill the unmatched options in order; any left over keep the line unmatched.
    const queue = [...optionIds];
    for (const m of line.modifiers) {
      if (m.modifierOptionId == null && queue.length) m.modifierOptionId = queue.shift() as string;
    }
    line.unmatchedReason = line.modifiers.some((m) => m.modifierOptionId == null) ? 'UNKNOWN_OPTION' : null;
    const needsAttention = anyUnmatched(lines);

    const ok = await this.repo.updateIfStatus(o.id, 'PLACED', { lines: lines as unknown as Prisma.InputJsonValue, needsAttention });
    if (!ok) throw invalid(o, 'PLACED', 'The order was accepted or cancelled meanwhile');
    await this.repo.addEventNow({
      onlineOrderId: o.id,
      kind: 'MAPPED',
      actorId: auth.userId,
      message: `Line ${dto.index + 1} "${line.name}" mapped to ${product.name}`,
    });
    this.publish(o, o.status);
    return this.detail(o.id, auth);
  }

  // ===================================================================== staff actions

  /** Accept: creates the POS order in the same transaction, then prints the KOT/BOT. */
  async accept(id: string, dto: AcceptOnlineOrderDto, auth: AuthUser) {
    const o = await this.own(id, auth);
    if (o.status !== 'PLACED') throw invalid(o, 'ACKNOWLEDGED');
    const lines = readLines(o);
    if (o.needsAttention || anyUnmatched(lines)) {
      throw apiError(409, 'ORDER_NEEDS_ATTENTION', 'Map every item before accepting, or reject the order', { unmatched: lines.filter((l) => l.productId == null || l.unmatchedReason).length });
    }
    const channel = await this.repo.channel(o.channelId);
    const prep = dto.prepMinutes ?? channel?.prepMinutes ?? 20;
    const now = new Date();

    const updated = await this.move(o, {
      from: ['PLACED'],
      to: 'ACKNOWLEDGED',
      actor: auth,
      action: 'online.order.accept',
      message: `Accepted, ready in ${prep} min`,
      data: { acceptedAt: now, acceptedById: auth.userId, prepMinutes: prep, readyBy: new Date(now.getTime() + prep * 60_000) },
      job: { status: 'Acknowledged', prepMinutes: prep },
      notify: 'ACCEPTED',
      extra: async (tx) => {
        const pos = await this.external.createExternal(
          tx,
          {
            outletId: o.outletId,
            channelId: o.channelId,
            onlineOrderId: o.id,
            source: o.kind === 'OWN' ? 'ONLINE' : 'AGGREGATOR',
            type: o.fulfilment === 'DELIVERY' ? 'DELIVERY' : 'TAKEAWAY',
            ecoTax: o.ecoTax,
            lines: toExternalLines(lines),
            packaging: o.packaging.toFixed(2),
            deliveryFee: o.deliveryFee.toFixed(2),
            discount: o.discount.toFixed(2),
            customerId: o.customerId,
            note: o.instructions,
            orderNumberHint: o.displayNumber,
          },
          auth,
        );
        return { orderId: pos.id };
      },
    });

    let kotSent = true;
    try {
      await this.external.send(updated.orderId as string, auth);
    } catch (e) {
      kotSent = false;
      const msg = e instanceof Error ? e.message : String(e);
      this.logger.error(`KOT send failed for ${o.displayNumber}: ${msg}`);
      await this.repo.addEventNow({ onlineOrderId: o.id, kind: 'NOTE', actorId: auth.userId, message: `Tickets were not sent to the kitchen: ${msg}` });
    }
    return { ...(await this.detail(updated.id, auth)), kotSent };
  }

  async reject(id: string, dto: RejectOnlineOrderDto, auth: AuthUser) {
    const o = await this.own(id, auth);
    if (o.status !== 'PLACED') throw invalid(o, 'CANCELLED');
    const updated = await this.move(o, {
      from: ['PLACED'],
      to: 'CANCELLED',
      actor: auth,
      action: 'online.order.reject',
      message: `Rejected: ${dto.reasonCode}${dto.message ? ` (${dto.message})` : ''}`,
      data: { cancelledAt: new Date(), cancelledBy: 'RESTAURANT', cancelReason: dto.reasonCode },
      job: { status: 'Cancelled', reasonCode: dto.reasonCode, ...(dto.message ? { message: dto.message } : {}) },
      notify: 'CANCELLED',
    });
    return this.detail(updated.id, auth);
  }

  async ready(id: string, auth: AuthUser) {
    const o = await this.own(id, auth);
    if (o.status !== 'ACKNOWLEDGED') throw invalid(o, 'FOOD_READY');
    const updated = await this.move(o, this.readyMove(auth));
    return this.detail(updated.id, auth);
  }

  async dispatch(id: string, dto: DispatchOnlineOrderDto, auth: AuthUser) {
    const o = await this.own(id, auth);
    if (o.fulfilment === 'PICKUP') throw invalid(o, 'DISPATCHED', 'Pickup orders are completed, not dispatched');
    if (!canTransition(o.status, 'DISPATCHED', effectiveDeliveredBy(o), o.kind)) throw invalid(o, 'DISPATCHED');
    const riderName = dto.riderName?.trim() || undefined;
    const riderPhone = dto.riderPhone?.trim() || undefined;
    if (selfDelivered(o) && (!riderName || !riderPhone)) {
      throw apiError(400, 'RIDER_REQUIRED', 'Enter the rider name and phone for our own delivery');
    }
    const updated = await this.move(o, {
      from: ['FOOD_READY'],
      to: 'DISPATCHED',
      actor: auth,
      action: 'online.order.dispatch',
      message: riderName ? `Dispatched with ${riderName}` : 'Handed over to the platform rider',
      data: { dispatchedAt: new Date(), ...(riderName ? { riderName } : {}), ...(riderPhone ? { riderPhone } : {}) },
      job: { status: 'Dispatched', ...(riderName ? { riderName } : {}), ...(riderPhone ? { riderPhone } : {}) },
      notify: 'DISPATCHED',
    });
    return this.detail(updated.id, auth);
  }

  /** Our own delivery and pickup orders only; platform-delivered aggregator orders complete from the webhook. */
  async complete(id: string, dto: CompleteOnlineOrderDto, auth: AuthUser) {
    const o = await this.own(id, auth);
    const platformDelivered = o.kind !== 'OWN' && o.deliveredBy === 'PARTNER' && o.fulfilment === 'DELIVERY';
    const needsDispatchFirst = o.status === 'FOOD_READY' && o.fulfilment === 'DELIVERY';
    if (platformDelivered || needsDispatchFirst || !canTransition(o.status, 'COMPLETED', effectiveDeliveredBy(o), o.kind)) {
      throw invalid(o, 'COMPLETED', platformDelivered ? 'The platform completes this order' : undefined);
    }
    const tender: 'AGGREGATOR' | 'CASH' | 'UPI' | undefined = isAggregatorKind(o.kind) ? 'AGGREGATOR' : dto.tender;
    if (!tender) throw apiError(400, 'TENDER_REQUIRED', 'Choose how the customer paid: cash or UPI');

    const updated = await this.move(o, {
      from: ['FOOD_READY', 'DISPATCHED'],
      to: 'COMPLETED',
      actor: auth,
      action: 'online.order.complete',
      message: tender === 'AGGREGATOR' ? 'Completed, settled to the aggregator' : `Completed, paid by ${tender}`,
      data: { completedAt: new Date() },
      job: { status: 'Completed' },
      notify: 'DELIVERED',
      extra: async (tx, row) => {
        if (row.orderId) await this.external.settleExternal(tx, row.orderId, tender, auth);
      },
    });
    return this.detail(updated.id, auth);
  }

  /** Cancel within the transition rules; the linked POS order is voided without an approval. */
  async cancel(id: string, dto: CancelOnlineOrderDto, auth: AuthUser) {
    const o = await this.own(id, auth);
    if (!canTransition(o.status, 'CANCELLED', effectiveDeliveredBy(o), o.kind)) throw invalid(o, 'CANCELLED');
    const reason = voidReason(o, `cancelled: ${dto.reasonCode}${dto.message ? ` – ${dto.message}` : ''}`);
    const updated = await this.move(o, {
      from: ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'],
      to: 'CANCELLED',
      actor: auth,
      action: 'online.order.cancel',
      message: `Cancelled: ${dto.reasonCode}${dto.message ? ` (${dto.message})` : ''}`,
      data: { cancelledAt: new Date(), cancelledBy: 'RESTAURANT', cancelReason: dto.reasonCode },
      job: { status: 'Cancelled', reasonCode: dto.reasonCode, ...(dto.message ? { message: dto.message } : {}) },
      notify: 'CANCELLED',
      extra: async (tx, row) => {
        if (row.orderId) await this.external.voidExternal(tx, row.orderId, reason, auth);
      },
    });
    return this.detail(updated.id, auth);
  }

  // ===================================================================== kitchen and auto moves

  /** Hook `onOrderTicketsDone`: fires on every bump; marks FOOD_READY once every real ticket is READY or SERVED. */
  async onTicketsDone(posOrderId: string): Promise<void> {
    const o = await this.repo.findByPosOrderSystem(posOrderId);
    if (!o || o.status !== 'ACKNOWLEDGED') return;
    const channel = await this.repo.channel(o.channelId);
    if (!channel?.autoReadyOnBump) return;
    const states = await this.repo.ticketStatuses(posOrderId);
    if (states.length === 0 || states.some((s) => s !== 'READY' && s !== 'SERVED')) return;
    await this.inTenant(o, () => this.move(o, { ...this.readyMove(null), quiet: true }));
  }

  /** Hook `onPlaced`: accepts as the channel's auto-accept cashier when the channel asks for it. */
  async autoAccept(onlineOrderId: string): Promise<void> {
    const o = await this.repo.findSystem(onlineOrderId);
    if (!o || o.status !== 'PLACED' || o.needsAttention) return;
    const channel = await this.repo.channel(o.channelId);
    if (!channel?.autoAccept) return;
    const note = (message: string) => this.repo.addEventNow({ onlineOrderId: o.id, kind: 'NOTE', message });
    if (!channel.autoAcceptUserId) return void (await note('Auto-accept failed: no cashier is set on the channel'));
    const auth = await this.buildAuth(channel.autoAcceptUserId, o.outletId);
    if (!auth) return void (await note('Auto-accept failed: the cashier has no access to this outlet'));
    try {
      await this.inTenant(o, () => this.accept(o.id, {}, auth));
    } catch (e) {
      const code = (e as { getResponse?: () => { code?: string } }).getResponse?.()?.code ?? (e instanceof Error ? e.message : 'ERROR');
      await note(`Auto-accept failed: ${code}`);
      throw e;
    }
  }

  // ===================================================================== platform-driven (OnlineOrderTransitions)

  async platformDispatched(id: string, rider?: RiderInfo): Promise<void> {
    const o = await this.repo.findSystem(id);
    if (!o) return this.missing('platformDispatched', id);
    const r = normaliseRider(rider);
    await this.inTenant(o, () =>
      this.move(o, {
        from: ['ACKNOWLEDGED', 'FOOD_READY'],
        to: 'DISPATCHED',
        actor: null,
        action: 'online.order.platform_dispatched',
        message: 'Picked up by the platform rider',
        data: { dispatchedAt: new Date(), ...r },
        quiet: true,
      }),
    );
  }

  /** The platform delivered it: the POS order is paid by AGGREGATOR and closed. */
  async platformCompleted(id: string): Promise<void> {
    const o = await this.repo.findSystem(id);
    if (!o) return this.missing('platformCompleted', id);
    if (isTerminal(o.status)) return;
    await this.inTenant(o, async () => {
      if (!o.orderId || !isAggregatorKind(o.kind)) {
        await this.repo.addEventNow({ onlineOrderId: o.id, kind: 'NOTE', message: 'The platform reported Completed, but this order has no POS order to settle' });
        return;
      }
      const auth = await this.platformAuth(o);
      if (!auth) {
        await this.repo.addEventNow({ onlineOrderId: o.id, kind: 'NOTE', message: 'The platform reported Completed, but no cashier is available to settle the POS order' });
        return;
      }
      await this.move(o, {
        from: ['ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'],
        to: 'COMPLETED',
        actor: null,
        action: 'online.order.platform_completed',
        message: 'Completed by the platform',
        data: { completedAt: new Date() },
        extra: async (tx, row) => {
          if (row.orderId) await this.external.settleExternal(tx, row.orderId, 'AGGREGATOR', auth);
        },
        quiet: true,
      });
    });
  }

  /** The platform or the customer cancelled. Not gated by `canTransition`: the POS order is voided whatever the state. */
  async platformCancelled(id: string, by: 'PLATFORM' | 'CUSTOMER', reasonCode?: string): Promise<void> {
    const o = await this.repo.findSystem(id);
    if (!o) return this.missing('platformCancelled', id);
    if (isTerminal(o.status)) return;
    await this.inTenant(o, async () => {
      const who = by === 'CUSTOMER' ? 'the customer' : 'the platform';
      const move: Move = {
        from: LIVE,
        to: 'CANCELLED',
        actor: null,
        action: 'online.order.platform_cancelled',
        message: `Cancelled by ${who}${reasonCode ? `: ${reasonCode}` : ''}`,
        data: { cancelledAt: new Date(), cancelledBy: by, ...(reasonCode ? { cancelReason: reasonCode } : {}) },
        notify: 'CANCELLED',
        quiet: true,
      };
      if (!o.orderId) {
        await this.move(o, move);
        return;
      }
      const auth = await this.platformAuth(o);
      const reason = voidReason(o, `cancelled by ${who}${reasonCode ? ` (${reasonCode})` : ''}`);
      try {
        if (!auth) throw new Error('no cashier available');
        await this.move(o, { ...move, extra: async (tx, row) => void (row.orderId && (await this.external.voidExternal(tx, row.orderId, reason, auth))) });
      } catch (e) {
        // The platform's cancel is a fact: record it, and tell staff the POS order still needs a manual void.
        const msg = e instanceof Error ? e.message : String(e);
        this.logger.error(`POS order of ${o.displayNumber} could not be voided: ${msg}`);
        await this.move(o, { ...move, message: `${move.message}. The POS order could not be voided (${msg}); void it by hand` });
      }
    });
  }

  async riderUpdate(id: string, rider: RiderInfo): Promise<void> {
    const o = await this.repo.findSystem(id);
    if (!o || isTerminal(o.status)) return;
    const r = normaliseRider(rider);
    if (Object.keys(r).length === 0) return;
    await this.repo.transaction(async (tx) => {
      await this.repo.update(tx, o.id, r);
      await this.repo.addEvent(tx, {
        onlineOrderId: o.id,
        kind: 'RIDER',
        message: [r.riderName, r.riderPhone, r.riderStatus].filter(Boolean).join(' · '),
      });
    });
    this.publish(o, o.status);
  }

  // ===================================================================== internals

  private async own(id: string, auth: AuthUser): Promise<OnlineOrder> {
    const o = await this.repo.findInOutlet(id, auth.outletId);
    if (!o) throw apiError(404, 'ONLINE_ORDER_NOT_FOUND', 'Online order not found');
    return o;
  }

  private readyMove(actor: AuthUser | null): Move {
    return {
      from: ['ACKNOWLEDGED'],
      to: 'FOOD_READY',
      actor,
      action: 'online.order.ready',
      message: actor ? 'Food ready' : 'Food ready (every kitchen ticket bumped)',
      data: { readyAt: new Date() },
      job: { status: 'Food Ready' },
      notify: 'READY',
    };
  }

  /**
   * One status move: claim, extra work, event, outbox job and audit in a single transaction; then realtime and
   * the customer notification. A lost claim throws ONLINE_INVALID_TRANSITION (or returns null when `quiet`).
   */
  private move(o: OnlineOrder, m: Move & { quiet: true }): Promise<OnlineOrder | null>;
  private move(o: OnlineOrder, m: Move): Promise<OnlineOrder>;
  private async move(o: OnlineOrder, m: Move): Promise<OnlineOrder | null> {
    const result = await this.repo.transaction(async (tx) => {
      const won = await this.repo.claim(tx, o.id, m.from, { status: m.to, ...(m.data ?? {}) });
      if (!won) {
        if (m.quiet) return null;
        throw invalid(o, m.to);
      }
      const row = (await this.repo.findInTx(tx, o.id)) as OnlineOrder;
      const more = m.extra ? await m.extra(tx, row) : undefined;
      const updated = more ? await this.repo.update(tx, o.id, more) : row;
      await this.repo.addEvent(tx, { onlineOrderId: o.id, kind: 'STATUS', fromStatus: o.status, toStatus: m.to, actorId: m.actor?.userId ?? null, message: m.message ?? null });
      if (m.job && isAggregatorKind(o.kind)) await this.repo.enqueueStatusJob(tx, o, { externalId: o.externalId, ...m.job });
      await this.audit.record(tx, {
        tenantId: o.tenantId,
        actorId: m.actor?.userId ?? null,
        action: m.action,
        entity: 'OnlineOrder',
        entityId: o.id,
        metadata: { displayNumber: o.displayNumber, from: o.status, to: m.to, kind: o.kind },
      });
      return updated;
    });
    if (!result) return null;
    this.publish(result, m.to);
    if (m.notify && result.kind === 'OWN') await this.hooks.notify(result, m.notify);
    return result;
  }

  private publish(o: Pick<OnlineOrder, 'id' | 'outletId' | 'displayNumber' | 'kind'>, status: OnlineOrderStatus): void {
    this.realtime.publish([outletEvent(o.outletId, 'online.order', { id: o.id, status, displayNumber: o.displayNumber, kind: o.kind })]);
  }

  /** Runs `fn` with the order's tenant in context (webhook and hook calls have no request). */
  private inTenant<T>(o: OnlineOrder, fn: () => Promise<T>): Promise<T> {
    return TenantContext.run({ tenantId: o.tenantId, outletId: o.outletId }, fn);
  }

  /** The cashier a platform-driven move is recorded under: whoever accepted, else the channel's auto-accept user. */
  private async platformAuth(o: OnlineOrder): Promise<AuthUser | null> {
    let userId = o.acceptedById;
    if (!userId) userId = (await this.repo.channel(o.channelId))?.autoAcceptUserId ?? null;
    return userId ? this.buildAuth(userId, o.outletId) : null;
  }

  /** AuthUser for a user at an outlet, built like the JWT strategy does (live user, outlet access, persona grants). */
  private async buildAuth(userId: string, outletId: string): Promise<AuthUser | null> {
    const a = await this.repo.actorFor(userId, outletId);
    if (!a) return null;
    const permissions = await this.permissions.forPersona(a.personaId);
    return { ...a, permissions, role: legacyRoleFor(a.personaKey) };
  }

  private missing(where: string, id: string): void {
    this.logger.warn(`${where}: online order ${id} not found`);
  }
}

// ======================================================================= helpers

const isTerminal = (s: OnlineOrderStatus): boolean => s === 'COMPLETED' || s === 'CANCELLED';

/** Pickup orders are handed over by us, whoever the aggregator's delivery partner would have been. */
const effectiveDeliveredBy = (o: OnlineOrder) => (o.fulfilment === 'PICKUP' ? 'SELF' : o.deliveredBy);

/** True when our own rider delivers: own ordering, or an aggregator order marked self-delivery. */
const selfDelivered = (o: OnlineOrder): boolean => o.kind === 'OWN' || o.deliveredBy === 'SELF';

function invalid(o: Pick<OnlineOrder, 'status'>, to: OnlineOrderStatus, message?: string) {
  return apiError(409, 'ONLINE_INVALID_TRANSITION', message ?? `An order that is ${o.status} cannot move to ${to}`, { status: o.status, to });
}

function voidReason(o: OnlineOrder, what: string): string {
  const made = o.status === 'FOOD_READY' || o.status === 'DISPATCHED' ? ' (food already prepared: wasted)' : '';
  return `Online order ${o.displayNumber} ${what}${made}`;
}

function normaliseRider(r?: RiderInfo): { riderName?: string; riderPhone?: string; riderStatus?: string } {
  if (!r) return {};
  const out: { riderName?: string; riderPhone?: string; riderStatus?: string } = {};
  const name = r.riderName ?? r.name;
  const phone = r.riderPhone ?? r.phone;
  const status = r.riderStatus ?? r.status;
  if (name) out.riderName = name;
  if (phone) out.riderPhone = phone;
  if (status) out.riderStatus = status;
  return out;
}

function parseStatuses(raw?: string): OnlineOrderStatus[] | undefined {
  if (!raw) return undefined;
  const parts = raw.split(',').map((s) => s.trim().toUpperCase()).filter(Boolean);
  const bad = parts.filter((p) => !ALL_STATUSES.includes(p as OnlineOrderStatus));
  if (bad.length) throw apiError(400, 'INVALID_STATUS', 'Unknown order status', { status: bad });
  return parts.length ? (parts as OnlineOrderStatus[]) : undefined;
}

