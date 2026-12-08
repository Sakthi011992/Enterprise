import { ChannelKind, ChannelProvider } from '@prisma/client';

/**
 * Provider layer (docs/phase-10/PLAN.md 2.3). The sync worker talks to a delivery-platform integration only through
 * `ChannelProviderDriver`; UrbanPiper and the Mock driver implement it. Drivers never touch the database.
 */

/** Status words UrbanPiper understands (`new_status`). */
export type PlatformStatus = 'Acknowledged' | 'Food Ready' | 'Dispatched' | 'Completed' | 'Cancelled';

export const PLATFORM_STATUSES: readonly PlatformStatus[] = ['Acknowledged', 'Food Ready', 'Dispatched', 'Completed', 'Cancelled'];

/** Decrypted provider credentials; only ever held in memory for the duration of one call. */
export interface ProviderCredentials {
  username: string;
  apiKey: string;
  bizId: string | null;
}

export interface ProviderContext {
  tenantId: string;
  outletId: string;
  channelId: string;
  kind: ChannelKind;
  /** Our store id at the provider (`location_ref_id`). */
  storeRefId: string | null;
  /** Null for the Mock provider (it needs none). */
  credentials: ProviderCredentials | null;
}

/** ORDER_STATUS job payload (also what the lifecycle service enqueues; see `normalizeOrderStatusPayload`). */
export interface OrderStatusJob {
  externalId: string;
  status: PlatformStatus;
  reasonCode?: string;
  prepMinutes?: number;
  riderName?: string;
  riderPhone?: string;
  message?: string;
}

export interface MenuCategory {
  refId: string;
  name: string;
  sortOrder: number;
}

export interface MenuItem {
  refId: string;
  title: string;
  description: string | null;
  /** Channel price, 2 dp. */
  price: string;
  categoryRefId: string | null;
  foodType: 'VEG' | 'NON_VEG' | 'EGG';
  imageUrl: string | null;
  sortOrder: number;
  /** False while the item is 86'd at the outlet. */
  available: boolean;
  optionGroupRefIds: string[];
}

export interface MenuOptionGroup {
  refId: string;
  title: string;
  minSelect: number;
  maxSelect: number;
  itemRefIds: string[];
}

export interface MenuOption {
  refId: string;
  title: string;
  price: string;
  groupRefIds: string[];
}

/** Provider-neutral menu. Liquor is never in it (D-4). */
export interface MenuPayload {
  storeRefId: string;
  categories: MenuCategory[];
  items: MenuItem[];
  optionGroups: MenuOptionGroup[];
  options: MenuOption[];
}

export interface ToggleItemsJob {
  storeRefId: string;
  itemRefs: string[];
  optionRefs: string[];
  enable: boolean;
  /** Epoch milliseconds; a disabled item comes back on its own at that time. */
  turnOnAt?: number;
}

export interface ToggleStoreJob {
  storeRefId: string;
  enable: boolean;
}

export type SyncResult =
  | { ok: true; referenceId?: string; response?: unknown }
  | { ok: false; retry: boolean; error: string; response?: unknown };

export interface ChannelProviderDriver {
  readonly provider: 'URBANPIPER' | 'MOCK';
  pushOrderStatus(ctx: ProviderContext, job: OrderStatusJob): Promise<SyncResult>;
  publishMenu(ctx: ProviderContext, payload: MenuPayload): Promise<SyncResult>;
  toggleItems(ctx: ProviderContext, job: ToggleItemsJob): Promise<SyncResult>;
  toggleStore(ctx: ProviderContext, job: ToggleStoreJob): Promise<SyncResult>;
}

/** True for the provider values that have a driver (`NONE` = own ordering, nothing to sync). */
export function hasDriver(provider: ChannelProvider): provider is 'URBANPIPER' | 'MOCK' {
  return provider === 'URBANPIPER' || provider === 'MOCK';
}

const str = (v: unknown): string | undefined => (typeof v === 'string' && v.trim() !== '' ? v : undefined);
const num = (v: unknown): number | undefined => {
  const n = typeof v === 'string' && v.trim() !== '' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : undefined;
};

/**
 * Reads an ORDER_STATUS payload leniently: camelCase (ours) or the UrbanPiper snake_case names
 * (`new_status`, `reason_code`, `prep_time_mins`, `rider_name`, `rider_phone`). `fallbackExternalId` is the
 * OnlineOrder's externalId, used when the enqueuer did not put one in the payload. Null = unusable payload.
 */
export function normalizeOrderStatusPayload(raw: unknown, fallbackExternalId?: string | null): OrderStatusJob | null {
  const p = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const status = str(p.status) ?? str(p.new_status) ?? str(p.newStatus);
  const externalId = str(p.externalId) ?? str(p.external_id) ?? str(p.orderId) ?? str(p.order_id) ?? fallbackExternalId ?? undefined;
  if (!status || !externalId || !(PLATFORM_STATUSES as readonly string[]).includes(status)) return null;
  return {
    externalId,
    status: status as PlatformStatus,
    reasonCode: str(p.reasonCode) ?? str(p.reason_code),
    prepMinutes: num(p.prepMinutes) ?? num(p.prep_time_mins) ?? num(p.prepTimeMins),
    riderName: str(p.riderName) ?? str(p.rider_name),
    riderPhone: str(p.riderPhone) ?? str(p.rider_phone),
    message: str(p.message),
  };
}
