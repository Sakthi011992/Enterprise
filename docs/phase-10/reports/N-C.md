# N-C report: online order lifecycle

Branch `phase10/n-c`. Nothing could be compiled or run (no toolchain); CI is the first compile. This branch
**does not compile alone**: `OrdersExternalAdapter` calls N-D's `createExternal`, `settleExternal` and `voidExternal`
on `OrdersService`, which exist only after N-D merges.

## Files
- `backend/src/modules/online/orders/`: `online-orders.{controller,service,repository,module}.ts`,
  `online-order-view.ts` (pure mappers), `external-order.port.ts` (port + adapter + DI token),
  `dto/online-orders.dto.ts`, specs, and `online-orders-test-kit.ts` (fakes; no jest API).
- `online.module.ts`: one import line on the `// phase 10 N-C` marker.
- `kds/kds.service.ts`: `@Optional() onlineHooks?: OnlineHooks` injected last, plus one line after the bump:
  `if (action === 'bump') void this.onlineHooks?.onOrderTicketsDone(done.updated.orderId);`

## Endpoints (all under `online/orders`, `@Can('online.orders')`: VIEW for GETs, EDIT for POSTs; POSTs return 200)
Money is always a 2 dp string. Timestamps are ISO strings.

**`GET /online/orders?status=&from=&to=&kind=`** -> `{ data: OnlineOrderSummary[] }`
- `status`: one value or a comma list (case-insensitive); unknown -> 400 `INVALID_STATUS`. `from` inclusive, `to`
  exclusive, on `createdAt`. `kind` = SWIGGY|ZOMATO|OWN.
- No `status` and no `from`: every live order (PLACED, ACKNOWLEDGED, FOOD_READY, DISPATCHED, any age) plus anything
  created in the last 24 h (this feeds "Done today"). Order: PLACED oldest first, then other live newest first,
  then finished newest first. With a status or `from`: newest first. Max 300 rows.
```
OnlineOrderSummary = { id, kind, displayNumber, status, fulfilment, deliveredBy, paymentMode, customerName: string|null,
  total, itemsCount (sum of line qty), needsAttention, createdAt, secondsLeftToAccept (PLACED only, else 0),
  readyBy: string|null, riderStatus: string|null, orderId: string|null }
```
**`GET /online/orders/alerts`** -> `{ placed: n, oldestSecondsLeft: n, needsAttention: n }`. `oldestSecondsLeft` is the
time left on the oldest PLACED order (0 when none or already past); `needsAttention` counts PLACED orders with it.
Declared before `:id`.

**`GET /online/orders/:id`** -> `OnlineOrderDetail` = summary plus:
```
{ channelId, platformOrderId, lines: OnlineLine[] (plan 2.2, incl. unmatchedReason), address (json|null), instructions,
  customerPhone (masked "98******10" unless online.orders EDIT), scheduledFor, subtotal, packaging, deliveryFee,
  discount, platformDiscount, tax, otp, ecoTax, prepMinutes, rider: { name, phone, status }|null,
  acceptedAt, readyAt, dispatchedAt, completedAt, cancelledAt, cancelledBy: 'RESTAURANT'|'CUSTOMER'|'PLATFORM'|null,
  cancelReason: string|null,
  events: [{ id, kind, fromStatus, toStatus, actorId: string|null, message, createdAt }] (oldest first) }
```
All action endpoints below return the same `OnlineOrderDetail`. **`accept` adds `kotSent: boolean`** (false when the
post-commit KOT send failed; the order stays accepted and a NOTE event says why).

| Endpoint | Body | Rules and errors |
|---|---|---|
| `POST :id/map-line` | `{ index, productId, variantId?, modifierOptionIds? }` | PLACED only (409 `ONLINE_INVALID_TRANSITION`). 400 `LINE_INDEX_INVALID`; 404 `PRODUCT_NOT_FOUND` / `VARIANT_NOT_FOUND` / `OPTION_NOT_FOUND`; 409 `LIQUOR_NOT_ALLOWED`. Clears the line's `unmatchedReason`, keeps `ref` and `name`, recomputes `needsAttention`, event `MAPPED`. `modifierOptionIds` fill the line's unmatched options in order; leftovers keep it `UNKNOWN_OPTION`. |
| `POST :id/accept` | `{ prepMinutes? }` (1..240, default channel `prepMinutes`) | PLACED, else 409 `ONLINE_INVALID_TRANSITION`; unmatched -> 409 `ORDER_NEEDS_ATTENTION` (`details.unmatched`). One transaction: status ACKNOWLEDGED + `acceptedAt/By`, `prepMinutes`, `readyBy`, `createExternal`, `orderId`, event, ORDER_STATUS job `Acknowledged` (+`prepMinutes`), audit. After commit: `send`, realtime, notify ACCEPTED (OWN). |
| `POST :id/reject` | `{ reasonCode, message? }` | PLACED -> CANCELLED by RESTAURANT; job `Cancelled` with `reasonCode`; reason must be one of `CANCEL_REASON_CODES` (400 by DTO). |
| `POST :id/ready` | none | ACKNOWLEDGED -> FOOD_READY, job `Food Ready`, notify READY (OWN). |
| `POST :id/dispatch` | `{ riderName?, riderPhone? }` | FOOD_READY -> DISPATCHED. Pickup orders refused (409). Own orders and aggregator `deliveredBy SELF` need both fields (400 `RIDER_REQUIRED`); PARTNER needs none. Job `Dispatched` (+rider). Notify DISPATCHED (OWN). |
| `POST :id/complete` | `{ tender?: 'CASH'|'UPI' }` | FOOD_READY (pickup only) or DISPATCHED -> COMPLETED. Refused (409) for platform-delivered aggregator orders and for a delivery order still FOOD_READY. Aggregator kinds settle by `AGGREGATOR` (tender ignored); OWN needs a tender (400 `TENDER_REQUIRED`). Job `Completed`. Notify DELIVERED (OWN). |
| `POST :id/cancel` | `{ reasonCode, message? }` | `canTransition(..., CANCELLED)`: PLACED, ACKNOWLEDGED; later only for self-delivered/own. Voids the POS order via `voidExternal` in the same transaction; job `Cancelled`; notify CANCELLED (OWN). |

Realtime on every change: `outletEvent(outletId, 'online.order', { id, status, displayNumber, kind })`.
Audit actions: `online.order.accept|reject|ready|dispatch|complete|cancel|platform_dispatched|platform_completed|platform_cancelled`.

## Hook bindings (planner: reconcile with N-B's `online-hooks.ts`)
`OnlineOrdersService.onModuleInit()`:
```ts
this.hooks.bindOnPlaced((id) => this.autoAccept(id));                 // exists (N-A)
this.hooks.bindOnOrderTicketsDone((orderId) => this.onTicketsDone(orderId)); // exists (N-A)
(this.hooks as OnlineHooks & { bindTransitions?: (t: OnlineOrderTransitions) => void }).bindTransitions?.(this);
```
- `bindTransitions` does not exist on this branch; the guarded optional call is a no-op until N-B's `online-hooks.ts`
  merges. When it does, remove the local cast and import N-B's `OnlineOrderTransitions` (my local interface is
  exported from `online-orders.service.ts` with the same four methods; `RiderInfo` accepts both
  `{ name, phone, status }` and `{ riderName, riderPhone, riderStatus }`).
- `onOrderTicketsDone(orderId)` is fired from the KDS bump on **every** bump (the one added line); the handler checks
  that every non-cancellation ticket of the order is READY or SERVED, the online order is ACKNOWLEDGED, and the
  channel has `autoReadyOnBump`.
- Auto-accept builds the `AuthUser` from the channel's `autoAcceptUserId` at the order's outlet: live user + `UserOutlet`
  persona, permissions from `PermissionsService.forPersona`, `role` from `legacyRoleFor` (same fields as `JwtStrategy`).
  If the user is missing or has no access, a NOTE event is added and the order stays PLACED.
- Platform-driven methods run in `TenantContext.run({ tenantId, outletId })` after a system-context lookup, and act
  as the cashier who accepted the order (else the channel's auto-accept user). Events and audit rows have
  `actorId = null`. They are idempotent: terminal orders are ignored, a lost compare-and-set is ignored.
  - `platformDispatched`: ACKNOWLEDGED|FOOD_READY -> DISPATCHED, stores rider fields.
  - `platformCompleted`: -> COMPLETED with `settleExternal(..., 'AGGREGATOR')`. A PLACED order (no POS order) only
    gets a NOTE; so does a missing cashier.
  - `platformCancelled(id, by, reasonCode?)`: any live status -> CANCELLED (`canTransition` is deliberately not
    used), voids the POS order, notifies OWN customers. If the void throws, the cancel is still recorded with a note
    "void it by hand".
  - `riderUpdate`: rider name/phone/status + a `RIDER` event, no status change.
  - None of these enqueue a platform job (the platform already knows).

## Outbox
`ChannelSyncJob` rows are written in the move transaction by `OnlineOrdersRepository.enqueueStatusJob` (kind
`ORDER_STATUS`, tenant/outlet/channel/onlineOrderId set, default PENDING). Payload exactly
`{ externalId, status: 'Acknowledged'|'Food Ready'|'Dispatched'|'Completed'|'Cancelled', reasonCode?, prepMinutes?, riderName?, riderPhone?, message? }`.
Only aggregator channels get jobs; OWN orders never do. If N-B ships `ChannelSyncService.enqueue`, swap the repository
call for it (one place).

## Deviations and interpretations
1. `ExternalOrderPort` (token `EXTERNAL_ORDER_PORT`, adapter `OrdersExternalAdapter`) also carries `send`, so the
   service has no direct `OrdersService` dependency. **Money in `ExternalOrderInput` is decimal strings**
   (`unitPrice`, `packaging`, `deliveryFee`, `discount`) and the return type is `{ id: string }`. If N-D's input uses
   Decimal or numbers, adjust only the adapter.
2. `lines[].unitPrice` is passed as recorded on the `OnlineLine` (the per-unit price from the platform payload / own
   quote), with the modifier option ids alongside. Whether that unit price already includes modifier prices is up to
   N-B (ingest) and N-E (own order) to keep consistent with how N-D prices modifiers; N-D should treat it as the final
   unit price and not add `priceDelta` again.
3. `canTransition` is called with `deliveredBy = SELF` for pickup orders (the restaurant hands them over whatever the
   platform's delivery type was). Aggregator PICKUP orders can therefore complete from FOOD_READY.
4. `complete` for own orders requires an explicit tender (strict per the plan); it is not inferred from
   `paymentMode`.
5. A restaurant cancel of an own order in PLACED is allowed (same as reject) and so is `cancel` on PLACED aggregator
   orders; no POS order exists then, so nothing is voided.
6. `voidExternal` takes only a reason string, so the "marked wasted" requirement is met in text only: when the order
   was FOOD_READY or later the reason ends with "(food already prepared: wasted)". No void-with-waste option exists in
   `VoidOrderDto`/`VoidItemsDto` today.
7. Customer notifications go through `OnlineHooks.notify` for OWN orders only; events used are the existing
   `ACCEPTED | READY | DISPATCHED | DELIVERED | CANCELLED`.
8. No `Notification` rows are created here (N-B creates them at ingest).

## Requests
- **N-D:** `createExternal` must return an object with `id`; `settleExternal`/`voidExternal` run inside the caller's
  transaction and the `auth` passed may be the accepting cashier for webhook-driven moves (permissions are loaded,
  but the call has no HTTP request). Consider adding an optional `wasted` flag to `voidExternal` (a 4th argument is
  compatible with my adapter) so prepared food is marked wasted in stock.
- **N-B:** after merging, bind transitions with the exact call above; on webhook completion/cancel call the
  `OnlineHooks` transitions (or `OnlineOrdersService`, exported from `OnlineOrdersModule`). Call `hooks.onPlaced(id)`
  after ingest; I re-check `autoAccept`, `needsAttention` and PLACED myself.
- **N-E:** `OnlineNotifier.notify(order, event)` receives the updated `OnlineOrder` row (post-commit) for OWN orders
  only.
- **N-F:** build against the shapes above; refresh the board from `online.order` realtime plus `alerts`.
- **Planner:** CI risks to look at first: the adapter (N-D names), `PermissionKey` for `'online.orders'` (N-A added),
  overloads of the private `move` in the service, and `Prisma.OnlineOrderUncheckedUpdateManyInput` use in the
  repository.
