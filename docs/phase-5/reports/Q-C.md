# Q-C report: messaging (providers, outbox sender, webhook, inbound replies)

## Files changed
- `backend/src/modules/queue-messaging/**`: replaced the planner stub. `queue-messaging.service.ts` (enqueue), `queue-messaging.repository.ts`, `queue-sender.service.ts` (5 s job), `queue-inbound.service.ts`, `whatsapp-webhook.controller.ts`, `whatsapp-signature.ts`, `queue-templates.ts`, `providers/{message-provider,log.provider,meta.provider}.ts`, module, and 6 specs.
- Outside the module: `backend/src/app.module.ts` (import + `QueueMessagingModule` registration), `backend/.env.example` (all requested vars plus `GUEST_APP_BASE_URL`).
- `main.ts` NOT edited: it already calls `NestFactory.create(AppModule, { rawBody: true })` (Nest 10), so `req.rawBody` is available on every route without touching JSON parsing. The webhook reads `req.rawBody`.

## Assumed imports from Q-B (not present in this worktree)
- `../queue/queue.module` exporting `QueueModule` (used with `forwardRef(() => QueueModule)`).
- `../queue/queue.service` exporting `QueueService` with `cancelBySystem(entryId)`, `extendGrace(entryId) -> {extended, entry}`, `statusOf(entryId) -> {token, position, etaMinutes, status}`. Injected with `@Inject(forwardRef(() => QueueService))`.
- Q-B's `QueueModule` must export `QueueService` and should import `QueueMessagingModule` with `forwardRef(() => QueueMessagingModule)` too (circular import).
- Specs use `jest.mock('../queue/queue.service', ..., { virtual: true })`, so they compile before and after the merge.

## Contracts for Q-B
- `QueueMessagingService.enqueue(tx, entry, kind, vars)` unchanged. It fills defaults for `token, name, eta (quotedMinutes), grace (config), statusUrl, outlet (looked up)`; Q-B's `vars` override them. Q-B should pass `position` and `eta` for TOKEN_CREATED.
- `QueueInboundService.handle(phone, text) -> {handled: ReplyKeyword, entryId|null}` (exported; accepts a raw phone, normalises with `normalisePhone`). `normalise(phone)` is also exposed. `QueueInboundService` and `QueueMessagingService` are exported by the module.
- CANCEL: after `cancelBySystem` the inbound service checks whether an OUT `CANCELLED` row was created in that call; if not, it enqueues one. So `cancelBySystem` may or may not send CANCELLED itself without duplicating.
- LATE: only calls `extendGrace` when the entry is CALLED and `graceExtended` is false; `extended:false` from Q-B gives GRACE_REFUSED. Q-B owns adding the 5 minutes.

## Decisions
- hash = `hashToken(e164)` from `modules/auth/token.util` (sha256 hex), same as the seed.
- Today's business date for inbound lookup: `businessDateFor(now, outlet.timezone, '05:00')`, compared with the entry's `businessDate`.
- Outbox claim: `updateMany where {id, status: QUEUED}` sets `status=SENT` and `attempts+1`; only the winner sends. On success stores `providerId`. On failure: back to QUEUED with `nextAttemptAt` (30 s after failure 1, 2 min after failure 2) and FAILED on the 3rd failure (`MAX_ATTEMPTS=3`; the 10 min backoff in the plan is in `BACKOFF_MS` but unreachable with 3 attempts). A crash between claim and send loses that message (at-most-once).
- The `queue_messages` row has no vars column, so template variables (needed for Meta templates) are rebuilt at send time from the entry, config and `QueueService.statusOf` (position/ETA for TOKEN_CREATED; falls back to quoted ETA and "-"). Meta template body parameter order is in `TEMPLATE_PARAMS` (TOKEN_CREATED: name, token, position, eta, outlet; CALLED: name, token, outlet, grace; NO_SHOW: token, outlet). Template names must be created in Meta accordingly.
- Delivery receipts (log driver timers and Meta statuses) go through `repo.advanceStatus`, which never moves a message backwards.
- IN messages are stored with status DELIVERED (so the sender never picks them up).
- Webhook fails closed: no `WHATSAPP_APP_SECRET` means 401 on every POST. GET verify answers plain text via `@Res()`.
- `SMS_DRIVER` is read nowhere beyond documentation: only the log driver exists.
- Log driver prints the masked number (`+91********10`). All inbound logging is masked too.

## Unknown numbers (deviation from "skip storing if no entry")
`tenantId` is required, so with no entry the tenant is resolved by: (1) active entry today, (2) the latest entry for that phone hash of any status (closed entries, so "CANCEL from Rahul" gets HELP and cancels nothing; the IN message is linked to that entry), (3) the only tenant in the DB (pilot is single-tenant). With (3) the IN message and a HELP reply are stored with `entryId` null. With none of these, nothing is stored or sent, only a masked log line. This is what lets exit test step 8 ("STATUS from an unknown number gets the help text") pass. In a multi-tenant deployment an unknown number gets no reply.

## Requests
- Q-B: export `QueueService` from `QueueModule`; use forwardRef on its import of `QueueMessagingModule`; provide `position`/`eta` vars to `enqueue` for TOKEN_CREATED and CALLED.
- Planner: the dev endpoint should call `QueueInboundService.handle(phone, text)` and return its result as-is.

## Untested
Nothing was compiled or run (no toolchain). Specs: signature, log and meta drivers (mocked `fetch`), enqueue/templates, sender (claim lost, success, backoff, FAILED, SMS fallback, cleared phone), inbound (every keyword, LATE twice, closed entry, unknown number, no tenant), webhook controller (signature, receipts, verify).
