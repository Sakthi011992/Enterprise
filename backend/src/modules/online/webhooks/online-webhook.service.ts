import { Injectable, Logger } from '@nestjs/common';
import { ChannelProvider, OnlineChannel, OnlineOrder, OnlineOrderStatus } from '@prisma/client';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { RealtimeService } from '../../realtime/realtime.service';
import { outletEvent } from '../../realtime/realtime.types';
import { OnlineHooks, PlatformRider } from '../online-hooks';
import { ChannelSyncService } from '../sync/channel-sync.service';
import { IngestResult, OnlineIngestService } from './online-ingest.service';
import { classifyBody, parseCallback, parseRiderUpdate, parseStatusChange } from './urbanpiper-payload';
import { WebhooksRepository } from './webhooks.repository';

export interface WebhookOptions {
  providers: ChannelProvider[];
  /** Set by the simulator: ingest into this channel instead of finding it by store id. */
  channel?: OnlineChannel;
}

export type WebhookResponse = { order_ref_id: string } | { received: true; ignored?: string };

const ACTIVE_BEFORE_DISPATCH: OnlineOrderStatus[] = ['ACKNOWLEDGED', 'FOOD_READY'];
const COMPLETABLE: OnlineOrderStatus[] = ['ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'];
const TERMINAL: OnlineOrderStatus[] = ['COMPLETED', 'CANCELLED'];

/** `Customer Cancelled`, `customer_cancelled` and `CUSTOMER-CANCELLED` are the same state. */
const normalizeState = (s: string): string => s.trim().toLowerCase().replace(/[\s-]+/g, '_');

/**
 * The one UrbanPiper webhook handler (PLAN 2.4). It stores first and answers fast; a body it does not understand is
 * logged and answered 200. Status changes go to N-C's lifecycle through `OnlineHooks.transitions` with no acting user
 * and without `canTransition` (a platform may complete or cancel whatever our state is). The simulator runs exactly
 * this code with MOCK-provider channels.
 */
@Injectable()
export class OnlineWebhookService {
  private readonly logger = new Logger(OnlineWebhookService.name);

  constructor(
    private repo: WebhooksRepository,
    private ingest: OnlineIngestService,
    private sync: ChannelSyncService,
    private hooks: OnlineHooks,
    private realtime: RealtimeService,
  ) {}

  /** Runs inside the tenant the webhook token (or the simulating user) belongs to. */
  handle(tenantId: string, body: unknown, opts: WebhookOptions): Promise<WebhookResponse> {
    return TenantContext.run({ tenantId }, async () => {
      switch (classifyBody(body)) {
        case 'ORDER': {
          const res = await this.ingest.ingest({ tenantId, body, providers: opts.providers, channel: opts.channel });
          return res.status === 'IGNORED' ? { received: true as const, ignored: res.reason } : { order_ref_id: res.onlineOrderId };
        }
        case 'STATUS':
          await this.applyStatus(tenantId, body);
          return { received: true as const };
        case 'RIDER':
          await this.applyRider(tenantId, body);
          return { received: true as const };
        case 'CALLBACK':
          await this.applyCallback(tenantId, body);
          return { received: true as const };
        default:
          this.logger.warn('Ignoring an unrecognised channel webhook body');
          return { received: true as const, ignored: 'UNKNOWN_BODY' };
      }
    });
  }

  /** The result of an order relay, for callers that want more than `order_ref_id` (the simulator). */
  ingestOrder(tenantId: string, body: unknown, opts: WebhookOptions): Promise<IngestResult> {
    return TenantContext.run({ tenantId }, () => this.ingest.ingest({ tenantId, body, providers: opts.providers, channel: opts.channel }));
  }

  // ---- status change ------------------------------------------------------------------------------------------

  private async applyStatus(tenantId: string, body: unknown): Promise<void> {
    const change = parseStatusChange(body);
    if (!change) return;
    const order = await this.repo.findOrderForStatus(tenantId, change.orderId);
    if (!order) {
      this.logger.warn(`Status ${change.newState} for an unknown order ${change.orderId}`);
      return;
    }
    if (TERMINAL.includes(order.status)) return; // platforms retry; the order is already done

    const state = normalizeState(change.newState);
    const transitions = this.hooks.transitions;
    const rider = change.rider ?? undefined;
    const run = async (label: string, fn: (t: NonNullable<typeof transitions>) => Promise<void>): Promise<void> => {
      if (!transitions) {
        await this.repo.addEvent(order.id, 'NOTE', `Platform status "${change.newState}" received; the order lifecycle is not available to apply it`);
        return;
      }
      try {
        await fn(transitions);
      } catch (err) {
        this.logger.warn(`Applying platform ${label} to ${order.displayNumber} failed: ${(err as Error).message}`);
        await this.repo.addEvent(order.id, 'NOTE', `Platform status "${change.newState}" could not be applied: ${(err as Error).message}`.slice(0, 500));
      }
    };

    switch (state) {
      case 'completed':
        if (COMPLETABLE.includes(order.status)) await run('completion', (t) => t.platformCompleted(order.id));
        else await this.repo.addEvent(order.id, 'NOTE', `Platform reported "${change.newState}" before the order was accepted`);
        break;
      case 'cancelled':
        await run('cancellation', (t) => t.platformCancelled(order.id, 'PLATFORM', change.reasonCode ?? undefined));
        break;
      case 'customer_cancelled':
      case 'cancelled_by_customer':
        await run('customer cancellation', (t) => t.platformCancelled(order.id, 'CUSTOMER', change.reasonCode ?? undefined));
        break;
      case 'dispatched':
        if (ACTIVE_BEFORE_DISPATCH.includes(order.status)) await run('dispatch', (t) => t.platformDispatched(order.id, rider));
        break;
      default:
        break; // Acknowledged / Food Ready echoes and the rest need nothing from us
    }
  }

  // ---- rider --------------------------------------------------------------------------------------------------

  private async applyRider(tenantId: string, body: unknown): Promise<void> {
    const update = parseRiderUpdate(body);
    if (!update) return;
    const order = await this.repo.findOrderForStatus(tenantId, update.orderId);
    if (!order || TERMINAL.includes(order.status)) return;

    const transitions = this.hooks.transitions;
    if (transitions) {
      try {
        await transitions.riderUpdate(order.id, update.rider);
      } catch (err) {
        this.logger.warn(`Rider update for ${order.displayNumber} failed: ${(err as Error).message}`);
      }
      return;
    }
    await this.writeRider(order, update.rider);
  }

  /** Used only while the lifecycle service has not bound `riderUpdate`: same fields, event and realtime. */
  private async writeRider(order: OnlineOrder, rider: PlatformRider): Promise<void> {
    await this.repo.updateRider(order.id, {
      ...(rider.name ? { riderName: rider.name } : {}),
      ...(rider.phone ? { riderPhone: rider.phone } : {}),
      ...(rider.status ? { riderStatus: rider.status } : {}),
    });
    const text = [rider.name, rider.status].filter(Boolean).join(' · ');
    await this.repo.addEvent(order.id, 'RIDER', text ? `Rider: ${text}` : 'Rider updated');
    this.realtime.publish([outletEvent(order.outletId, 'online.order', { id: order.id, status: order.status, displayNumber: order.displayNumber, kind: order.kind })]);
  }

  // ---- callbacks ----------------------------------------------------------------------------------------------

  private async applyCallback(tenantId: string, body: unknown): Promise<void> {
    const cb = parseCallback(body);
    if (!cb) return;
    const n = await this.sync.applyCallback(tenantId, cb.referenceId, cb.ok, cb.message, body);
    if (n === 0) this.logger.warn(`Callback for an unknown reference ${cb.referenceId}`);
  }
}

