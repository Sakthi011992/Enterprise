# N-B report: provider layer, channels, credentials, webhooks, ingestion, sync worker, channel menu, simulator

Branch `phase10/n-b`. Nothing could be compiled or run here (no toolchain); CI is the first compile. Syntax was
checked with `tsc --noResolve` (no TS1xxx errors); every Prisma name was read from `schema.prisma`.

## Built (all under `backend/src/modules/online/`)
- **`providers/`**: `channel-provider.ts` (`ChannelProviderDriver`, `SyncResult`, `ProviderContext`, `MenuPayload`,
  `OrderStatusJob`, `normalizeOrderStatusPayload`), `urbanpiper.provider.ts`, `mock.provider.ts`,
  `provider-registry.ts`.
- **`sync/`**: `ChannelSyncService` (`enqueue(tx, ...)`, sync log, retry, callbacks, pause expiry),
  `ChannelSyncWorker`, `ChannelSyncRepository` (`FOR UPDATE SKIP LOCKED` claim), `SyncController`, `SyncModule`.
- **`channels/`**: `ChannelsService/Controller` (list, status, create, update, pause, resume), `CredentialsService`,
  `channel-rules.ts` (hours and pincode validation).
- **`webhooks/`**: `UrbanPiperWebhookController`, `OnlineWebhookService` (one handler for every body),
  `OnlineIngestService`, `urbanpiper-payload.ts` (tolerant typed parsers), `ingest-mapping.ts` (item matching).
- **`menu/`**: `ChannelMenuService/Controller` (menu, overrides, publish, 86 toggles), `menu-rules.ts`.
- **`simulator/`**: `SimulatorService/Controller`.
- `online.module.ts` imports `SyncModule, ChannelsModule, WebhooksModule, MenuModule, SimulatorModule`.
- **Outside the module**: `products` DTO/service/entity (`channels`, `foodType`, one `onAvailabilityChanged` call in
  `set86`), `stock-core/stock-ledger.service.ts` (two one-line calls, auto-86 and auto-un-86), `online-hooks.ts`
  (`bindTransitions`, below). Both services take `OnlineHooks` as a trailing `@Optional()` constructor argument, so
  existing specs keep compiling. Specs added next to every file; `products.service.spec.ts` got three tests.

## Transitions hook (N-C implements and binds)
In `online-hooks.ts` (same file as the other hooks, no new import cycle):
```ts
export interface PlatformRider { name?: string | null; phone?: string | null; status?: string | null }
export interface OnlineOrderTransitions {
  platformDispatched(id: string, rider?: PlatformRider): Promise<void>;
  platformCompleted(id: string): Promise<void>;
  platformCancelled(id: string, by: 'PLATFORM' | 'CUSTOMER', reasonCode?: string): Promise<void>;
  riderUpdate(id: string, rider: PlatformRider): Promise<void>;
}
OnlineHooks.bindTransitions(t: OnlineOrderTransitions): void
OnlineHooks.transitions: OnlineOrderTransitions | null     // getter; null until bound
```
`isBound` is unchanged (its spec uses `toEqual`). How N-B calls them (always with no acting user):
- `Completed` -> `platformCompleted` when the order is ACKNOWLEDGED, FOOD_READY or DISPATCHED. On PLACED it only adds
  a `NOTE` event (nothing to settle).
- `Cancelled` -> `platformCancelled(id, 'PLATFORM', reason_code)`; `customer_cancelled` / `Customer Cancelled` ->
  `'CUSTOMER'`. Called in **any** non-terminal state, including PLACED (no POS order yet) and after FOOD_READY. Not gated
  by `canTransition`.
- `Dispatched` -> `platformDispatched(id, rider?)` only when ACKNOWLEDGED or FOOD_READY.
- Rider webhook -> `riderUpdate(id, { name, phone, status })`. If `transitions` is not bound, N-B writes
  `riderName/riderPhone/riderStatus`, a `RIDER` event and realtime itself (fallback).
- Terminal orders (COMPLETED/CANCELLED) are ignored, so platform retries are harmless. A transition that throws is
  logged and recorded as a `NOTE` event; the webhook still answers 200. Echoes (`Acknowledged`, `Food Ready`) are ignored.
- N-C: you must emit realtime `online.order` and write your own events inside these methods.

## For N-C / N-D: what ingest stores
- `OnlineOrder.lines` is `OnlineLine[]` (section 2.2). **`unitPrice` is the item's own price, excluding modifiers**;
  `modifiers[].price` is per unit of the line; `total = qty x (unitPrice + sum(mod.price x mod.qty))`. A size sent as an
  option (a variant ref of the same product) is folded into `variantId` and its price added to `unitPrice`.
  Unmatched lines have `productId = variantId = null` plus `unmatchedReason`, and keep the payload's name/price.
- `subtotal` = sum of line totals; `packaging` = sum of every `charges[].value` (order and item level);
  `discount` = merchant-funded, `platformDiscount` = the rest; `tax = 0`, `deliveryFee = 0`; `total = subtotal + packaging - discount`
  (never below 0); `ecoTax = true`; `paymentMode = PREPAID_PLATFORM`; `deliveredBy` PARTNER only when
  `ext_platforms[0].delivery_type = 'partner'`; `fulfilment = PICKUP` when `details.order_type = 'pickup'`;
  `displayNumber` = `SWG-`/`ZOM-` + last 4 of `ext_platforms[0].id` (fallback: the order id); `otp`, `instructions`,
  `address {line1,line2,landmark,pincode,city,lat,lng}`, `scheduledFor` from `delivery_datetime`; `rawPayload` = the body.
- `onPlaced(id)` is called (not awaited) only when the channel has `autoAccept` **and** nothing is unmatched.
- Notification: `permissionKey 'online.orders'`, `userId null`, type `alert`, title `New Swiggy order SWG-4821`,
  `data { onlineOrderId, kind }`. Realtime `online.order { id, status: 'PLACED', displayNumber, kind }`.

## ORDER_STATUS job payload (N-C enqueues with `ChannelSyncService.enqueue(tx, ...)`)
```ts
enqueue(tx, { channelId, kind: 'ORDER_STATUS', onlineOrderId, payload })
payload = { externalId?, status: 'Acknowledged'|'Food Ready'|'Dispatched'|'Completed'|'Cancelled',
            reasonCode?, prepMinutes?, riderName?, riderPhone?, message? }
```
`externalId` may be left out (the worker reads it from the `onlineOrderId` row). The worker also accepts the
UrbanPiper spellings (`new_status`, `reason_code`, `prep_time_mins`, `rider_name`, `rider_phone`). Jobs on a channel
with provider NONE (own ordering) are marked CONFIRMED with `{ skipped: 'NO_PROVIDER' }`, so N-C may enqueue without
checking. `EnqueueInput` also takes optional `tenantId`/`outletId` to save a channel lookup.

## Response shapes (money as 2-dp strings; every route needs `online.manage` EDIT unless noted)
- `GET /online/channels` -> `{ data: ChannelView[] }`. `ChannelView` = `id, outletId, kind, provider, enabled, storeRefId,
  autoAccept, autoAcceptUserId, acceptWithinSec, prepMinutes, autoReadyOnBump, priceMarkupPercent, priceRounding, hours
  (OpeningHour[]|null), pausedUntil (ISO|null), paused (bool, derived), pickupEnabled, deliveryEnabled, deliveryPincodes,
  deliveryFee, freeDeliveryAbove (string|null), minOrder, packagingCharge, deliveryMinutes, scheduleDays,
  lastMenuPublishAt (ISO|null), createdAt, updatedAt`. No credentials, ever.
- `GET /online/channels/status` (`online.orders` VIEW, **added**) -> `{ data: [{ id, kind, provider, enabled, paused, pausedUntil }] }`
  for the POS board / cashiers, who do not hold `online.manage`.
- `POST /online/channels` `{ kind, provider }` -> ChannelView (disabled; `storeRefId` = outlet code for Swiggy/Zomato).
  Errors: `CHANNEL_EXISTS` 409, `PROVIDER_INVALID` 400 (OWN needs NONE; Swiggy/Zomato need URBANPIPER or MOCK).
- `PATCH /online/channels/:id` -> ChannelView. Errors: `AUTO_ACCEPT_USER_REQUIRED`, `USER_NOT_FOUND` (user must be an
  active user of the outlet), `HOURS_INVALID`, `PINCODE_INVALID`, `FIELD_NOT_FOR_CHANNEL` (`details.field`),
  `PROVIDER_INVALID`, `CHANNEL_NOT_FOUND` 404. `hours: null` clears the hours.
- `POST /online/channels/:id/pause` `{ minutes: 1..1440 }` and `POST .../resume` (`online.orders` EDIT) -> ChannelView.
  Swiggy/Zomato get a STORE_TOGGLE off/on job in the same transaction.
- `GET /online/credentials/:provider` (only `urbanpiper`; `@CompanyScope()`) -> `{ provider: 'URBANPIPER', username, bizId,
  hasApiKey, webhookUrl }`. The row (with its webhook token) is created on the first GET. `PUT` `{ username, apiKey?, bizId? }`
  -> same shape; an API key without `CHANNEL_SECRET_KEY` -> 503 `SECRET_KEY_MISSING`; the key is sealed with secret-box
  and never returned. `POST .../rotate-webhook` -> same shape with a new token.
- `GET /online/channels/:id/menu` -> `{ items: [{ productId, variantId (null = the product), name, category, outletPrice,
  channelPrice, override (string|null), listed, foodType, hasImage, problems }], summary: { listed, problems } }`.
  Rows: active products with `DELIVERY`; one row per active variant (name `Biryani (Large)`) when the product has
  variants; products the outlet does not list are left out. `listed` is false for liquor and for unlisted items.
  `summary.problems` counts listed items with a problem other than LIQUOR.
- `PUT /online/channels/:id/menu` `{ changes: [{ productId, variantId?, price?: string|null, listed? }] }` -> `{ updated }`.
  `price: null` clears the override; no row is kept when the price is null and listed is true. Errors: `PRODUCT_NOT_FOUND`,
  `VARIANT_NOT_FOUND`, `VARIANT_REQUIRED` (product has variants).
- `POST /online/channels/:id/publish` `{ force? }` -> `{ jobId, published, skipped: [{ productId, variantId, name, problems }] }`.
  409 `MENU_HAS_PROBLEMS` with `details.items` (same item shape) unless `force`; 400 `CHANNEL_NOT_PUBLISHABLE` (OWN),
  400 `MENU_EMPTY`.
- `GET /online/sync-jobs?channelId=&status=&from=` -> `{ data: [{ id, kind, status, attempts, lastError, createdAt, updatedAt,
  onlineOrder: { id, displayNumber } | null }] }` (current outlet, newest first, max 200). `POST /online/sync-jobs/:id/retry`
  -> `{ id, status: 'PENDING' }` (409 `JOB_NOT_RETRYABLE` unless FAILED).
- `POST /online/simulate/order` -> `{ onlineOrderId, displayNumber, needsAttention, duplicate }`. `POST /online/simulate/status`
  `{ onlineOrderId, status?, riderStatus?, riderName? }` -> `{ applied: ('rider'|'status')[] }` (a rider update goes first;
  400 `SIMULATOR_NOTHING_TO_DO` when all three are missing). Both 403 `SIMULATOR_DISABLED` unless the provider is MOCK.
- `POST /webhooks/channels/urbanpiper/:token` (public) -> `{ order_ref_id }` for an order, else `{ received: true }`
  (with `ignored: '<reason>'` for unknown platform, unknown store, unknown body). Unknown token -> 404 `WEBHOOK_NOT_FOUND`.
- Sync log job statuses, as the exit test reads them: a Mock menu publish is **SENT**; status pushes are CONFIRMED.

## Behaviour notes
- **Matching** (`ingest-mapping.ts`): product missing, inactive or deleted, a variant ref that is not an active variant of
  the product, or a bare product ref for a product that has active variants -> `UNKNOWN_ITEM`; liquor (product tax class,
  else category's) -> `LIQUOR`; not on `DELIVERY`, hidden at the outlet (`ProductOutlet.listed`), or `OnlineChannelItem.listed = false`
  -> `NOT_ON_CHANNEL`; an option that is not an active `ModifierOption` of a group attached to the product -> `UNKNOWN_OPTION`.
- **Worker**: claim sets `attempts + 1` and a 3-minute lease on `nextAttemptAt`; the driver call runs outside any
  transaction; ok -> SENT (menu/item/store calls that returned a reference id) or CONFIRMED (status pushes, no reference);
  retry ladder 10 s, 30 s, 2 m, 10 m, 30 m then FAILED on the 6th failure (`backoffMs`); FAILED adds a `SYNC_FAILED` order
  event, realtime `online.sync { jobId, kind, channelId, onlineOrderId, status: 'FAILED', error }` and a Notification
  (`permissionKey 'online.manage'`). Menu publishes are spaced 5 s per tenant (in memory, per process; a too-early job is
  deferred without using an attempt). Item toggles are split at 400 refs per job. UrbanPiper without credentials, or a
  key that cannot be decrypted, fails at once without a request.
- **Pause expiry**: each pass clears expired `pausedUntil` (compare-and-clear) and queues STORE_TOGGLE on for Swiggy/Zomato.
- **86**: `ChannelMenuService` binds `OnlineHooks.bindOnAvailabilityChanged` on init; one ITEM_TOGGLE job per enabled
  Swiggy/Zomato channel (provider URBANPIPER or MOCK) of the outlet with the product's refs (all active variants when it has
  any). Skipped: products not on DELIVERY, liquor, outlet-unlisted, or unlisted for that channel.
- **Callbacks**: a body with `reference_id` (and no order/status/rider keys) confirms or fails the jobs with that reference
  (failure when `status` is failed/error/rejected, `errors` is non-empty, or a platform entry failed); the whole body is kept
  in `response`.
- Option prices on the published menu get the channel markup and rounding, like item prices.

## Deviations and interpretations
1. **No `@Interval`**: `@nestjs/schedule` is not a dependency, so the worker uses the `setInterval` pattern of the
   reservation and queue jobs (5 s, off when `NODE_ENV=test`, `unref`-ed). Same for pause expiry (runs in the worker).
2. **SENT vs CONFIRMED for Mock**: 2.4 says Mock jobs end CONFIRMED, the exit test says the publish shows SENT (Mock). I
   followed the exit test: menu/item/store jobs that get a reference id stay SENT until a callback; Mock never calls back,
   so they stay SENT. If you prefer CONFIRMED for Mock, change `awaitsCallback` in `channel-sync.worker.ts`
   (`channel.provider === 'URBANPIPER'` as an extra condition).
3. **UrbanPiper store toggle**: the plan only says "the store toggle endpoint from their docs". I used
   `POST /hub/api/v1/location/` with `{ location_ref_id, action: 'enable'|'disable' }`. Please check it against the
   UrbanPiper docs before going live. The menu body is mapped to their inventory format (`categories`, `items` with numeric
   `food_type` 1/2/3, `option_groups` with `item_ref_ids`, `options` with `opt_grp_ref_ids`, `flush_items/flush_options`).
4. `GET /online/channels` needs `online.manage` (as specced); I added `GET /online/channels/status` for `online.orders`
   VIEW so cashiers can see paused/enabled state. `ChannelView` also has a derived `paused`.
5. `lastMenuPublishAt` is set when the publish is queued, not when the platform confirms.
6. `PUBLIC_API_URL` must include the API prefix (`https://host/api/v1`): `webhookUrl = <PUBLIC_API_URL>/webhooks/channels/urbanpiper/<token>`;
   default `http://localhost:3000/api/v1`. Not in any `.env.example` yet (see Requests).
7. The 86 hook runs `await`ed inside the stock-ledger transaction (auto-86 happens during a send), on its own connection.
   If that outer transaction later rolled back, a toggle job would remain; it is harmless (the platform is told the
   current state on the next change) but worth knowing.
8. `ChannelSyncService.enqueue` and the worker use only repository methods, but the repository's `claimDue` uses
   `$queryRaw` on enum columns with string literals (`"status" = 'PENDING'`); this was not run against Postgres here.
9. Audit rows: channel create/update/pause/resume, menu changes, publish, sync retry. The simulator is not audited.

## Requests
- **N-C**: implement and bind `OnlineOrderTransitions` (above); enqueue ORDER_STATUS with the payload above; call
  `OnlineHooks.onPlaced`-driven accept for auto-accept (N-B only calls it when `autoAccept` and nothing is unmatched; check
  the channel yourself too). Keep `onlineOrder.lines` semantics (unitPrice excludes modifiers) in `createExternal` input.
- **N-D**: `createExternal` gets `unitPrice` excluding modifiers plus `modifierOptionIds`; if you add modifier deltas from
  `ModifierOption.priceDelta` rather than the payload, aggregator totals will not match the platform. Please use the line
  `total` as the source of truth for the order's lines.
- **N-F**: use `GET /online/channels/status` for the board (pause button, Mock detection for the Simulate button) when the
  user lacks `online.manage`; `GET /online/channels` for settings. `MENU_HAS_PROBLEMS` details are in `details.items`.
- **Planner**: add `CHANNEL_SECRET_KEY` (64 hex chars or 32-byte base64), `PUBLIC_API_URL`, optional `URBANPIPER_BASE_URL`
  (default `https://pos-int.urbanpiper.com`) and `PUBLIC_BASE_URL` (prefixes relative product image paths in the published
  menu) to `.env.example` / deployment docs. If CI complains about `Promise.all` tuple typing in
  `channel-menu.service.ts#buildRows`, it is the conditional `Promise.resolve([] as ...)` branch.
