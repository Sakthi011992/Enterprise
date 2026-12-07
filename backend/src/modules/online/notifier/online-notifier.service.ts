import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { OnlineOrder } from '@prisma/client';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { maskPhone } from '../../queue-messaging/queue-templates';
import { OnlineHooks, OnlineNotifier, OnlineNotifyEvent } from '../online-hooks';
import { OnlineMessagesRepository } from './online-messages.repository';
import { OnlineMessenger } from './online-messenger.service';
import { updateMessage } from './online-messages';

/** `${GUEST_APP_BASE_URL}/o/s/{publicToken}`: the tracking page of the public ordering web (PLAN 2.8). */
export function onlineStatusUrl(publicToken: string | null): string {
  const base = (process.env.GUEST_APP_BASE_URL ?? 'http://localhost:8080').replace(/\/$/, '');
  return publicToken ? `${base}/o/s/${publicToken}` : base;
}

/**
 * The customer notifier of own online orders (PLAN 2.7). Bound to `OnlineHooks` on init; N-C's lifecycle calls it on
 * accepted, ready, dispatched, delivered and cancelled. Aggregator orders (Swiggy, Zomato) and orders without a phone
 * are skipped: the platform talks to its own customers. Failures are logged without the phone number and never
 * reach the caller.
 */
@Injectable()
export class OnlineNotifierService implements OnlineNotifier, OnModuleInit {
  private readonly logger = new Logger(OnlineNotifierService.name);

  constructor(
    private hooks: OnlineHooks,
    private repo: OnlineMessagesRepository,
    private messenger: OnlineMessenger,
  ) {}

  onModuleInit(): void {
    this.hooks.bindNotifier(this);
  }

  async notify(order: OnlineOrder, event: OnlineNotifyEvent): Promise<void> {
    if (order.kind !== 'OWN' || !order.customerPhone) return;
    try {
      await TenantContext.run({ tenantId: order.tenantId, outletId: order.outletId }, async () => {
        const outlet = await this.repo.outlet(order.outletId);
        const message = updateMessage(
          {
            fulfilment: order.fulfilment,
            readyBy: order.readyBy,
            riderName: order.riderName,
            cancelledBy: order.cancelledBy,
            cancelReason: order.cancelReason,
          },
          event,
          outlet?.timezone ?? 'Asia/Kolkata',
        );
        await this.messenger.sendUpdate(order.tenantId, order.customerPhone as string, {
          number: order.displayNumber,
          outlet: outlet?.name ?? '',
          message,
          statusUrl: onlineStatusUrl(order.publicToken),
        });
      });
    } catch (e) {
      this.logger.warn(`Update ${event} for ${order.displayNumber} to ${maskPhone(order.customerPhone)} failed: ${(e as Error).message}`);
    }
  }
}
