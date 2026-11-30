# Q-B report: queue service, host + public + monitor APIs, jobs, hooks

## Files changed
New, all under `backend/src/modules/queue/`:
- `queue.module.ts`, `queue.controller.ts`, `queue-public.controller.ts`, `queue-monitor-access.guard.ts`
- `queue.service.ts` (host API, Q-C methods, suggestions, `onTableFreed`), `queue-public.service.ts`, `queue-monitor.service.ts`, `queue-jobs.service.ts`
- `queue.repository.ts` (only class that touches Prisma for queue entries/messages), `queue-view.ts` (pure: mask, position/ETA, view), `queue.types.ts`, `queue-rate-limiter.ts`, `dto/queue.dto.ts`
- `queue-hooks.ts` (`QueueHooks` + global `QueueHooksModule`, no import of the queue module)
- Specs: `queue.service.spec.ts`, `queue-public.service.spec.ts`, `queue-monitor.service.spec.ts`, `queue-jobs.service.spec.ts`, `queue-view.spec.ts`, `queue.controller.spec.ts`; `queue-test-kit.ts` (in-memory fake repo, no jest import)

Edited outside `modules/queue/`:
- `backend/src/app.module.ts`: `QueueModule` after `QueueConfigModule`.
- `backend/src/modules/floor/floor.service.ts`: `@Optional() QueueHooks` (last ctor arg); `setStatus` calls `tableFreed(id)` when the new status is FREE.
- `backend/src/modules/orders/orders.service.ts`: `@Optional() QueueHooks` (last ctor arg); `tableFreed` after `voidOrder`, `move` (old table) and `merge` (source table).
- `backend/src/modules/tabs/tabs.service.ts`: `@Optional() QueueHooks` (last ctor arg); `tableFreed` after `moveToTable` (old table) and `voidTab`. Not in the plan's list (floor/orders/payments), but these paths also set a table FREE.
- `backend/src/modules/printing/print-renderer.ts`: `renderQueueToken` + `QueueTokenPrintData`.
- `backend/src/modules/printing/print.service.ts`: `queueQueueToken(outletId, data)`. `PrintService` had no generic text job, so this is the minimal addition.
- `payments.service.ts` is untouched: payments only set CLEANING, never FREE (CLEANING to FREE goes through `FloorService.setStatus`).

## Decisions
- **Hooks:** `QueueHooks` is a concrete injectable with `bind(handler)` / `tableFreed(id)`; `QueueService.onModuleInit` binds `onTableFreed`. It lives in a `@Global()` `QueueHooksModule` that `QueueModule` imports, so floor/orders/tabs never import the queue module. Fire-and-forget, errors logged.
- **Consent (as briefed):** Q-B checks `phoneE164 && whatsappConsent` before calling `QueueMessagingService.enqueue`. Q-B does not check `whatsapp.enabled`; Q-C must skip when it is off.
- **`vars` passed to `enqueue`:** `token, name, position, eta, outlet, grace, publicToken, statusUrl` (`statusUrl` = `${GUEST_APP_BASE_URL or http://localhost:8080}/q/s/{publicToken}`). Q-C may rebuild `statusUrl` from `publicToken`. `position`/`eta` are `''` when not applicable.
- **Methods for Q-C (all on `QueueService`):**
  - `cancelBySystem(entryId) -> {cancelled, entry}`: **queues no message**, since the plan has the inbound handler send CANCELLED itself. The guest's "Leave queue" on the public page and the host's cancel do queue CANCELLED.
  - `extendGrace(entryId) -> {extended, entry}`: +5 min once, only while CALLED; **queues no message** (Q-C sends GRACE_EXTENDED / GRACE_REFUSED). It clears `graceAlertedAt` so the host alert fires again for the new deadline.
  - `statusOf(entryId) -> {token, position, etaMinutes, status} | null`.
  - Extra: `recordReply(entryId, lastReply)` stores `lastReply` and publishes `queue.updated`. The plan says Q-C sets `lastReply`; this is there if they want it.
- **Dev endpoint:** `QueueController` injects `@Optional() @Inject('QUEUE_INBOUND_HANDLER')` (token `QUEUE_INBOUND` in `queue.types.ts`). It cannot import Q-C's `QueueInboundService` (circular DI, and the file does not exist yet). Without it the endpoint answers 501. See Requests.
- **Monitor auth:** the route is `@Public()` (global JWT guard skips it) plus `QueueMonitorAccessGuard`. With `X-Device-Key` it passes, and `QueueMonitorService` calls `DeviceAuthService.authenticate` and requires type TV or KIOSK (else `DEVICE_INVALID` 401). Without a key it runs the JWT strategy and requires `guests.queue` VIEW.
- **Public routes:** `@Public()`; outlet found by `Outlet.code` as system, then `TenantContext.set({tenantId, outletId})`. Entry status/cancel look up by `publicToken` as system, then set the context from the entry. Public cancel is idempotent for CANCELLED; SEATED/NO_SHOW give `QUEUE_BAD_STATUS` 409.
- **Rate limits:** own `QueueRateLimiter` (same sliding-window pattern as `GuestRateLimiter`), because that class sweeps keys after 60 s and would break the per-hour phone limit. Join: 10/min per IP and 3/hour per phone (phone key = hash, counted only after the `ALREADY_IN_QUEUE` check). Cancel: 10/min per IP. **GETs: 120/min per IP**, since the status page polls (plan said 10/min per IP without separating reads).
- **Stats:** `waiting` = WAITING + ON_HOLD (called parties are shown separately); `avgWaitMinutes` rounded mean of today's SEATED; `longestWaitMinutes` = max waited over all active entries.
- **ETA:** only WAITING entries have `etaMinutes`; ON_HOLD, CALLED and closed give null (matches the monitor example). Position is shown for all active.
- **Create/consent rules:** phone stored only with consent (D-12). A phone given with whatsapp enabled and no consent gives `CONSENT_REQUIRED`. With whatsapp disabled and no consent the phone is dropped silently. `PATCH` with a phone on an entry without consent gives `CONSENT_REQUIRED`; an empty phone clears phone, hash and consent.
- **Seat:** no tab: `findTable` (404 `TABLE_NOT_FOUND`), `claimTable` (409 `TABLE_OCCUPIED`), then compare-and-set to SEATED, all in one transaction. With an OPEN linked tab: `TabsService.moveToTable` (own transaction, claims the table), then the entry update and `order.covers = partySize` in a second transaction. Not atomic across the two; if the entry changed in between, the tab has already moved.
- **Covers without a tab:** D-6 opens no order, so "OCCUPIED with 2 covers" (exit test step 5) cannot be literal for a no-tab seat. Only the table status changes. Flag for the planner.
- **Error statuses I chose** (the plan gave no status): `QUEUE_DISABLED` 403, `QUEUE_ENTRY_NOT_FOUND` 404, `TAB_NOT_FOUND` 404, `OUTLET_NOT_FOUND` 404, `QUEUE_BAD_STATUS` 409 for every refused transition (including no-show/cancel of a closed entry; `QUEUE_ENTRY_CLOSED` is used for PATCH and link-tab).
- **Job:** every 30 s as system over all CALLED entries. Auto no-show is checked before the grace alert (a late job skips the alert). `graceAlertedAt` is claimed first with a compare-and-set, then the Notification (`GuestNotificationsService.notify`, type `queue_grace`, title `W-002 · grace over`) and `userEvent 'queue.grace'` go out. If the notification fails the alert is lost (logged). Phones older than 90 days are blanked once a day. Off when `NODE_ENV=test`.
- **Print:** stored as a `REPORT` job because `PrintJobKind` has no queue value (an enum change would need a migration in Q-A's area).
- `phoneMasked` follows the stated rule (first 2 + last 2 of the national number): `+919876543210` gives `98••••••10` (6 dots); the plan's example `98•••••10` has 5.

## Deviations
- None from the contracts. `GET /queue/monitor` and `POST /queue/dev/inbound` are declared before all `:id` routes; there is no `GET/POST /queue/:id`.

## Requests
- **Q-C / planner:** provide `{ provide: 'QUEUE_INBOUND_HANDLER', useExisting: QueueInboundService }` in `QueueMessagingModule` and export it, so `POST /queue/dev/inbound` works. `handle(phoneE164, text)` must resolve to `{handled, entryId|null}` (`QueueInboundResult` in `queue.types.ts`). The controller normalises the phone to E.164 first.
- **Q-C:** `QueueModule` imports `forwardRef(() => QueueMessagingModule)`, so `QueueMessagingModule` must import `forwardRef(() => QueueModule)` as planned. Both modules need forwardRef at the module level.
- **Q-C:** `enqueue` must tolerate being called inside the caller's transaction, and with `entry.tenantId` for the row (jobs run as system with no tenant in context).
- **Q-A / planner (optional):** add `QUEUE_TOKEN` to `PrintJobKind` if paper tokens should be told apart from reports.

## Untested / unverified
- Nothing compiled or run (no toolchain). I could only run a global `tsc` for syntax (no TS1xxx errors); type errors against Prisma/Nest are unchecked.
- `QueueMonitorAccessGuard` extends `AuthGuard('jwt')`; its spec spies on the mixin base class, which depends on passport's mixin shape.
- Fake timers in the specs fake only `Date`; if CI's Jest differs, check the `doNotFake` list.
- Seat with a tab was only tested with a mocked `TabsService`.
- The 2 s / 3 s latency targets depend on Q-D/Q-E using the realtime events and polling.
