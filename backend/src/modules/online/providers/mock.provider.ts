import { randomUUID } from 'node:crypto';
import {
  ChannelProviderDriver,
  MenuPayload,
  OrderStatusJob,
  ProviderContext,
  SyncResult,
  ToggleItemsJob,
  ToggleStoreJob,
} from './channel-provider';

/** Mock driver (pilots, demos, CI): every call succeeds with `referenceId = "mock-<uuid>"` and no network. */
export class MockChannelProvider implements ChannelProviderDriver {
  readonly provider = 'MOCK' as const;

  private done(response: unknown): Promise<SyncResult> {
    return Promise.resolve({ ok: true, referenceId: `mock-${randomUUID()}`, response });
  }

  pushOrderStatus(_ctx: ProviderContext, job: OrderStatusJob): Promise<SyncResult> {
    return this.done({ mock: true, status: job.status, externalId: job.externalId });
  }

  publishMenu(_ctx: ProviderContext, payload: MenuPayload): Promise<SyncResult> {
    return this.done({ mock: true, items: payload.items.length, categories: payload.categories.length });
  }

  toggleItems(_ctx: ProviderContext, job: ToggleItemsJob): Promise<SyncResult> {
    return this.done({ mock: true, items: job.itemRefs.length, options: job.optionRefs.length, enable: job.enable });
  }

  toggleStore(_ctx: ProviderContext, job: ToggleStoreJob): Promise<SyncResult> {
    return this.done({ mock: true, enable: job.enable });
  }
}
