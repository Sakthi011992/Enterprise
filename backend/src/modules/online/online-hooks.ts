import { Global, Injectable, Logger, Module } from '@nestjs/common';
import { OnlineOrder } from '@prisma/client';

/**
 * Hooks between the online-channel workstreams (docs/phase-10/PLAN.md 2.4, 2.5, 2.7). Same pattern as
 * `AccountingHooks` / `CrmHooks`: a tiny file with no import of any online sub-module, so every consumer injects
 * `OnlineHooks` without a circular import. The implementing service binds its handler on module init; until then
 * every call is a no-op. A handler that throws is logged and swallowed: these run after the main work has been
 * committed (a webhook, a 86 toggle, a KDS bump) and must never fail it.
 */

/** Customer-facing events the own-ordering notifier (N-E) turns into WhatsApp `ONLINE_UPDATE` messages. */
export type OnlineNotifyEvent = 'ACCEPTED' | 'READY' | 'DISPATCHED' | 'DELIVERED' | 'CANCELLED';

/** Implemented by N-E (`modules/online/notifier`); N-C's lifecycle calls it through `OnlineHooks.notify`. */
export interface OnlineNotifier {
  notify(order: OnlineOrder, event: OnlineNotifyEvent): Promise<void>;
}

/** Rider details as the platform reports them (all optional: platforms send what they have). */
export interface PlatformRider {
  name?: string | null;
  phone?: string | null;
  status?: string | null;
}

/**
 * Platform-driven status changes (N-B webhooks -> N-C lifecycle). N-B calls these from the UrbanPiper status and rider
 * webhooks with no acting user (the platform). They must NOT be gated by `canTransition`: a platform may complete or
 * cancel an order whatever our state is. N-C implements this and binds it with `OnlineHooks.bindTransitions`.
 */
export interface OnlineOrderTransitions {
  platformDispatched(id: string, rider?: PlatformRider): Promise<void>;
  platformCompleted(id: string): Promise<void>;
  platformCancelled(id: string, by: 'PLATFORM' | 'CUSTOMER', reasonCode?: string): Promise<void>;
  riderUpdate(id: string, rider: PlatformRider): Promise<void>;
}

export type OnPlacedHandler = (onlineOrderId: string) => Promise<void>;
export type OnAvailabilityChangedHandler = (outletId: string, productIds: string[], available: boolean) => Promise<void>;
export type OnOrderTicketsDoneHandler = (orderId: string) => Promise<void>;

@Injectable()
export class OnlineHooks {
  private readonly logger = new Logger('OnlineHooks');
  private placed: OnPlacedHandler | null = null;
  private availability: OnAvailabilityChangedHandler | null = null;
  private ticketsDone: OnOrderTicketsDoneHandler | null = null;
  private notifier: OnlineNotifier | null = null;
  private transitionsImpl: OnlineOrderTransitions | null = null;

  /** N-C binds auto-accept: called after an order was ingested or placed. */
  bindOnPlaced(handler: OnPlacedHandler): void {
    this.placed = handler;
  }

  /** N-B binds the item-toggle enqueue: called when a product's 86 state changed at an outlet. */
  bindOnAvailabilityChanged(handler: OnAvailabilityChangedHandler): void {
    this.availability = handler;
  }

  /** N-C binds auto-ready: called when every KDS ticket of a POS order is bumped. */
  bindOnOrderTicketsDone(handler: OnOrderTicketsDoneHandler): void {
    this.ticketsDone = handler;
  }

  /** N-E binds the customer notifier. */
  bindNotifier(notifier: OnlineNotifier): void {
    this.notifier = notifier;
  }

  /** N-C binds the platform-driven transitions (webhooks call them through `transitions`). */
  bindTransitions(transitions: OnlineOrderTransitions): void {
    this.transitionsImpl = transitions;
  }

  /** The bound transitions, or null until N-C binds them. Callers handle errors themselves (webhooks log them). */
  get transitions(): OnlineOrderTransitions | null {
    return this.transitionsImpl;
  }

  /** A new online order was stored (ingest or own order). Auto-accept runs here when the channel has it. */
  async onPlaced(onlineOrderId: string): Promise<void> {
    await this.run('onPlaced', () => this.placed?.(onlineOrderId));
  }

  /** A product was 86'd (`available` false) or came back (true) at an outlet. */
  async onAvailabilityChanged(outletId: string, productIds: string[], available: boolean): Promise<void> {
    if (productIds.length === 0) return;
    await this.run('onAvailabilityChanged', () => this.availability?.(outletId, productIds, available));
  }

  /** Every KDS ticket of the POS order is bumped. */
  async onOrderTicketsDone(orderId: string): Promise<void> {
    await this.run('onOrderTicketsDone', () => this.ticketsDone?.(orderId));
  }

  /** Tells the customer of an own order what happened. A no-op for aggregator orders is up to the notifier. */
  async notify(order: OnlineOrder, event: OnlineNotifyEvent): Promise<void> {
    await this.run('notify', () => this.notifier?.notify(order, event));
  }

  get isBound(): { placed: boolean; availability: boolean; ticketsDone: boolean; notifier: boolean } {
    return {
      placed: this.placed !== null,
      availability: this.availability !== null,
      ticketsDone: this.ticketsDone !== null,
      notifier: this.notifier !== null,
    };
  }

  private async run(name: string, fn: () => Promise<void> | undefined): Promise<void> {
    try {
      await fn();
    } catch (err) {
      this.logger.error(`${name} failed: ${err instanceof Error ? err.message : String(err)}`);
    }
  }
}

/** Global, no dependencies: safe for any module to rely on. OnlineModule imports it so it is always loaded. */
@Global()
@Module({ providers: [OnlineHooks], exports: [OnlineHooks] })
export class OnlineHooksModule {}
