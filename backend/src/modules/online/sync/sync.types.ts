import { ChannelKind, SyncJobKind } from '@prisma/client';

/** Retry ladder (PLAN 2.4): after failed attempt n the next try is `BACKOFF_MS[n - 1]` later; a 6th failure is final. */
export const BACKOFF_MS: readonly number[] = [10_000, 30_000, 120_000, 600_000, 1_800_000];
/** Menu publishes go out at most once per 5 s per tenant. */
export const MENU_PUBLISH_MIN_GAP_MS = 5_000;
/** A claimed job is hidden from other workers for this long; a crashed worker's job comes back after it. */
export const CLAIM_LEASE_MS = 180_000;
export const CLAIM_BATCH = 20;
/** The provider takes up to this many refs per item-toggle job. */
export const MAX_TOGGLE_REFS = 400;
export const SYNC_WORKER_INTERVAL_MS = 5_000;

/** Delay before the next try after the `attempts`-th failed attempt, or null when it was the last one. */
export function backoffMs(attempts: number): number | null {
  return attempts >= 1 && attempts <= BACKOFF_MS.length ? BACKOFF_MS[attempts - 1] : null;
}

export interface EnqueueInput {
  channelId: string;
  kind: SyncJobKind;
  onlineOrderId?: string | null;
  payload: unknown;
  /** Optional: saves a channel lookup when the caller already has them. */
  tenantId?: string;
  outletId?: string;
}

export interface SyncJobView {
  id: string;
  kind: SyncJobKind;
  status: string;
  attempts: number;
  lastError: string | null;
  createdAt: Date;
  updatedAt: Date;
  onlineOrder: { id: string; displayNumber: string } | null;
}

export interface ChannelBasics {
  id: string;
  tenantId: string;
  outletId: string;
  kind: ChannelKind;
  provider: string;
  storeRefId: string | null;
}
