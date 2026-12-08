import { Logger } from '@nestjs/common';
import {
  ChannelProviderDriver,
  MenuPayload,
  OrderStatusJob,
  ProviderContext,
  SyncResult,
  ToggleItemsJob,
  ToggleStoreJob,
} from './channel-provider';

export const DEFAULT_URBANPIPER_BASE_URL = 'https://pos-int.urbanpiper.com';
const REQUEST_TIMEOUT_MS = 15_000;
/** UrbanPiper answers an update to the status the order is already in with this code; that is success for us. */
const ALREADY_IN_STATUS = 'err_order_already_in_status';

export type FetchLike = (
  url: string,
  init: { method: string; headers: Record<string, string>; body?: string; signal?: AbortSignal },
) => Promise<{ status: number; ok: boolean; text(): Promise<string> }>;

type Env = Record<string, string | undefined>;

const FOOD_TYPE_CODE = { VEG: 1, NON_VEG: 2, EGG: 3 } as const;

/**
 * UrbanPiper driver (PLAN 2.3). Host from `URBANPIPER_BASE_URL`; `Authorization: apikey <username>:<apiKey>` and
 * `X-UPR-Biz-Id`. 2xx = ok; 429, 5xx and network errors = retry; any other 4xx = no retry. The response body is kept
 * (truncated) for the sync log. Request shapes are in the methods below; the store-toggle endpoint is the one
 * assumption not spelled out in the plan (see the N-B report).
 */
export class UrbanPiperProvider implements ChannelProviderDriver {
  readonly provider = 'URBANPIPER' as const;
  private readonly logger = new Logger('UrbanPiperProvider');

  constructor(
    private env: Env = process.env,
    private fetchFn: FetchLike = (url, init) => fetch(url, init) as ReturnType<FetchLike>,
  ) {}

  private get baseUrl(): string {
    return (this.env.URBANPIPER_BASE_URL?.trim() || DEFAULT_URBANPIPER_BASE_URL).replace(/\/+$/, '');
  }

  pushOrderStatus(ctx: ProviderContext, job: OrderStatusJob): Promise<SyncResult> {
    const extra: Record<string, unknown> = {};
    if (job.prepMinutes !== undefined) extra.prep_time_mins = job.prepMinutes;
    if (job.riderName !== undefined) extra.rider_name = job.riderName;
    if (job.riderPhone !== undefined) extra.rider_phone = job.riderPhone;
    const body: Record<string, unknown> = { new_status: job.status };
    if (job.message !== undefined) body.message = job.message;
    if (job.reasonCode !== undefined) body.reason_code = job.reasonCode;
    if (Object.keys(extra).length > 0) body.extra = extra;
    return this.call(ctx, 'PUT', `/external/api/v1/orders/${encodeURIComponent(job.externalId)}/status/`, body);
  }

  publishMenu(ctx: ProviderContext, payload: MenuPayload): Promise<SyncResult> {
    const body = {
      flush_items: true,
      flush_options: true,
      categories: payload.categories.map((c) => ({ ref_id: c.refId, name: c.name, sort_order: c.sortOrder, active: true })),
      items: payload.items.map((i) => ({
        ref_id: i.refId,
        title: i.title,
        description: i.description ?? '',
        price: Number(i.price),
        available: i.available,
        sold_at_store: true,
        food_type: FOOD_TYPE_CODE[i.foodType],
        category_ref_ids: i.categoryRefId ? [i.categoryRefId] : [],
        image_url: i.imageUrl ?? undefined,
        sort_order: i.sortOrder,
      })),
      option_groups: payload.optionGroups.map((g) => ({
        ref_id: g.refId,
        title: g.title,
        min_selectable: g.minSelect,
        max_selectable: g.maxSelect,
        active: true,
        item_ref_ids: g.itemRefIds,
      })),
      options: payload.options.map((o) => ({
        ref_id: o.refId,
        title: o.title,
        price: Number(o.price),
        available: true,
        opt_grp_ref_ids: o.groupRefIds,
      })),
    };
    return this.call(ctx, 'POST', `/external/api/v1/inventory/locations/${encodeURIComponent(payload.storeRefId)}/`, body);
  }

  toggleItems(ctx: ProviderContext, job: ToggleItemsJob): Promise<SyncResult> {
    const body: Record<string, unknown> = {
      location_ref_id: job.storeRefId,
      item_ref_ids: job.itemRefs,
      option_ref_ids: job.optionRefs,
      action: job.enable ? 'enable' : 'disable',
    };
    if (job.turnOnAt !== undefined) body.turn_on_at = job.turnOnAt;
    return this.call(ctx, 'POST', '/hub/api/v1/items/', body);
  }

  toggleStore(ctx: ProviderContext, job: ToggleStoreJob): Promise<SyncResult> {
    return this.call(ctx, 'POST', '/hub/api/v1/location/', {
      location_ref_id: job.storeRefId,
      action: job.enable ? 'enable' : 'disable',
    });
  }

  private async call(ctx: ProviderContext, method: string, path: string, body: unknown): Promise<SyncResult> {
    const creds = ctx.credentials;
    if (!creds) return { ok: false, retry: false, error: 'UrbanPiper credentials are not set' };
    const headers: Record<string, string> = {
      Authorization: `apikey ${creds.username}:${creds.apiKey}`,
      'Content-Type': 'application/json',
      Accept: 'application/json',
    };
    if (creds.bizId) headers['X-UPR-Biz-Id'] = creds.bizId;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
    let status: number;
    let text: string;
    try {
      const res = await this.fetchFn(`${this.baseUrl}${path}`, { method, headers, body: JSON.stringify(body), signal: controller.signal });
      status = res.status;
      text = await res.text();
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      this.logger.warn(`UrbanPiper ${method} ${path} failed: ${msg}`);
      return { ok: false, retry: true, error: `Network error: ${msg}` };
    } finally {
      clearTimeout(timer);
    }

    const parsed = parseJson(text);
    const response = parsed ?? (text ? text.slice(0, 500) : undefined);
    if (status >= 200 && status < 300) {
      return { ok: true, referenceId: referenceOf(parsed), response };
    }
    if (text.includes(ALREADY_IN_STATUS)) return { ok: true, response };
    const error = `HTTP ${status}${messageOf(parsed, text)}`;
    this.logger.warn(`UrbanPiper ${method} ${path} -> ${error}`);
    return { ok: false, retry: status === 429 || status >= 500, error, response };
  }
}

function parseJson(text: string): Record<string, unknown> | null {
  if (!text) return null;
  try {
    const v: unknown = JSON.parse(text);
    return v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

function referenceOf(body: Record<string, unknown> | null): string | undefined {
  if (!body) return undefined;
  for (const key of ['reference_id', 'reference', 'ref_id']) {
    const v = body[key];
    if (typeof v === 'string' && v !== '') return v;
    if (typeof v === 'number') return String(v);
  }
  return undefined;
}

function messageOf(body: Record<string, unknown> | null, text: string): string {
  const m = body && (body.message ?? body.error ?? body.error_message);
  if (typeof m === 'string' && m) return `: ${m.slice(0, 300)}`;
  return text ? `: ${text.slice(0, 200)}` : '';
}
