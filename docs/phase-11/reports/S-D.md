# S-D report: logging, diagnostics, health, support backend

Branch `phase11/s-d`. No toolchain (CI is the first compile). I only syntax-checked every touched `.ts` file with
`ts.transpileModule` (0 errors). Specs were not executed.

## Built
### Logging and metrics (`common/logging/`, `main.ts`)
- `json-logger.ts`: `JsonLogger` (Nest `LoggerService`), one JSON line per call to stdout (errors to stderr), every line
  through `redactObject`. `LOG_LEVEL` = debug|info|warn|error. `line(level, msg, fields)` for structured lines.
- `request-log.middleware.ts`: `requestLogMiddleware(logger)` is installed in `main.ts` with `app.use` (before the Nest
  router, so it does not touch `AppModule.configure`). Sets `req.requestId` (`X-Request-Id` when it matches
  `[A-Za-z0-9._-]{8,64}`, else a UUID, echoed in the response header), and on `finish` logs
  `{ level, time, msg:'request', requestId, tenantId, outletId, userHash, method, route, status, durationMs, feature }`.
  Tenant fields come from `req.user`; `feature` from `req.featureKey` (see Requests). Feeds `http_requests_total`, the duration
  histogram and `requestStats` (per tenant per minute, used by incidents).
- `metrics.ts`: `MetricsRegistry` singleton `metrics` (`inc(name, labels, by)`, `observeDuration(route, ms)`, `render(gauges)`).
  Other code can count with `metrics.inc('ai_calls_total')` (S-E: one line per provider call).
- `main.ts`: `new JsonLogger()` as Nest logger + `app.useLogger`, middleware, `new AllExceptionsFilter(app.get(DiagnosticsService, { strict: false }))`.
- `all-exceptions.filter.ts`: constructor takes an optional `DiagnosticsService`; for status >= 500 with `request.user.tenantId` it
  calls `record` (source API, ERROR, code, `METHOD route failed: message`, requestId). Response behaviour is unchanged.

### Diagnostics module (`modules/diagnostics/`, `@Global`, exports `DiagnosticsService`, `DiagnosticsRepository`, `ConsentService`, `HealthService`, `WorkerHeartbeats`)
- `DiagnosticsService.record(e)`: never throws. Runs under `TenantContext.runAsSystem`; effective consent = ACTIVE support session
  (counts as FULL_DIAGNOSTIC until `endsAt`, even when the level is OFF) else the consent row (default ERRORS_ONLY);
  `consentAllows`; `redact(message)` (500 chars) and `redactObject(context)`; `fingerprint`; upsert on `(tenantId, fingerprint)` with
  `lastSeenAt` within 1 h (count++, new row afterwards); `diag_events_total{severity}`.
  `effectiveConsent(tenantId, now)` also returns `baseLevel`, `sessionActive`, `sessionScope`.
- Tenant endpoints (`diagnostics/**`, `@Can('support.manage')`):
  - `GET /diagnostics/consent` (VIEW) -> `{ level, fullUntil, liveSessionsAllowed: true }`; an expired FULL window shows as STANDARD.
  - `PUT /diagnostics/consent` `{ level }` (EDIT): FULL sets `fullUntil = now + 24 h`; audited (`AuditLog`, entity `diagnostics_consent`, action `CONSENT_CHANGED`).
  - `POST /diagnostics/consent/end-all-access` (EDIT) -> `{ ended, level: 'ERRORS_ONLY' }`; ends REQUESTED/ACTIVE/APPROVED sessions.
  - `GET /diagnostics/health?outletId=` -> `{ overall, tiles[7], appVersion }` (keys pos_sync, printers, payments, whatsapp, screens, offline_queue, online_channels; status OK|WARN|DOWN).
  - `GET /diagnostics/issues?outletId=&deviceId=` -> `{ data: [{ id, time, device, issue, count, status, actions }] }` (WARN+ERROR of the last 24 h grouped by fingerprint).
  - `GET /diagnostics/checks` -> `{ data: [{ check, ok, detail, durationMs, at, history: [{ ok, at }] }] }` (24 h).
  - `GET /diagnostics/logs` (VIEW): the tenant's own masked events of 24 h ("Download my logs"; not in the plan, cheap addition).
  - `POST /diagnostics/client-events` and `POST /diagnostics/heartbeat` (any signed-in user): `{ deviceId?, appVersion?, mode?, events?: [{ severity, code?, message, context?, at?, flagKeys?, durationMs? }] }`,
    max 50 events, rate limit 30 calls/min per device (429 `RATE_LIMITED {retryAfter}`). Updates `Device.lastSeenAt/appVersion/mode` (and `lastErrorAt` for ERROR events), returns `{ accepted }`.
    Code -> source: `PAYMENT*` PAYMENT; `SLOW_FRAME*`, `DEVICE*`, `HEARTBEAT`, `OFFLINE_QUEUE` DEVICE; else CLIENT.
- `ChecksService.runOnce(now)` (every 10 min): per active tenant `db`, `workers`, `print_agent`, `whatsapp`, `outbox_backlog`, `sync_backlog` (only when the tenant has an online channel) and `device_heartbeat:<id>` per active non-printer device that has been seen (> 10 min = fail). Results in `HealthCheckRun`; ok -> failed transition creates a CHECK event and `AlertService.raise({ kind:'CHECK_FAILED', severity:'P2' })`, a persistent failure raises it only once.
  Print agent = PRINTER devices touched by `/print-jobs/next` (`DeviceAuthService.touchDevice`), fail when none polled in 2 min; no PRINTER device = pass.
- `WorkerHeartbeats` (static `beat/lastBeat/names/reset` plus instance wrappers); `WORKER_INTERVALS_MS`. One-line `WorkerHeartbeats.beat('<name>')` added in the timers of queue-sender, channel-sync, queue-jobs, kds, guest-lifecycle, reservations, attendance. The check only judges workers that have beaten at least once.
- `ConsentService.resetExpired(now)` job (every minute, FULL -> STANDARD, audited), `verboseWindow` (support action), `endAllAccess`.
- `RetentionService.runOnce(now)` (hourly tick, once per UTC day): diag events 30 d, checks 14 d, AiFile (`expiresAt <= now` or older than 7 d): `BlobStorageService.delete(storageKey)` first, rows deleted only for files that were handled; bounded loop.
- `GET /metrics` (`MetricsController`, `@Public`, under the API prefix): `Authorization: Bearer <METRICS_TOKEN>`, constant-time compare, 401 `METRICS_UNAUTHORIZED` when missing/wrong or when `METRICS_TOKEN` is unset. Text: `http_requests_total{route,status}`, `http_request_duration_ms_bucket/_sum/_count`, `diag_events_total{severity}`, `ai_calls_total`, `whatsapp_sent_total`, gauges `queue_outbox_pending`, `channel_sync_pending`.
- `ImpersonationReadOnlyGuard` (global `APP_GUARD` registered by `DiagnosticsModule`, rule in `common/guards/imp-readonly.guard.ts`): a bearer token carrying `imp` may only GET/HEAD/OPTIONS (403 `READ_ONLY_SESSION`); when `req.user` is already attached its permissions are capped at VIEW.
- `DiagnosticsJobs`: timers (off when `NODE_ENV=test`).

### Support module (`modules/support/`)
- `alerts.module.ts` (`@Global`, exports `AlertService`): `raise(...)` stores `PlatformAlert`, redacts the text, posts `{ text }` to `ALERT_WEBHOOK_URL` with 3 attempts (0.5 s, 1 s pause), sets `sentAt` on success, logs when no URL, never throws. `list`, `acknowledge`.
- Tenant `support/**` (`@Can('support.manage')`): `POST/GET /support/tickets`, `GET /support/tickets/:id` (with notes), `POST /support/tickets/:id/notes` (VIEW); `GET /support/sessions?status=`, `POST /support/sessions/:id/decide { approve, minutes?: 15|30|60 }`, `POST /support/sessions/:id/end` (EDIT); `GET /support/access-log` -> `{ data: [{ at, kind: CONSENT|SESSION|ACTION|PLATFORM_VIEW, actor, text, refId }] }` newest first.
  Ticket create: P3, source TENANT, `attachments` = `{ takenAt, events (last hour, masked, max 100), health { overall, tiles }, versions [{ deviceId, name, appVersion, mode }] }`, global `number` = max + 1 inside a transaction (retried on unique conflict; first number 4821), response adds `displayNumber '#4821'`.
  Approve sets status ACTIVE directly (`approvedById/At`, `endsAt = now + minutes`); decline = DECLINED.
- Platform `/platform/support/**` (`@Public()` + `@UseGuards(PlatformAuthGuard)`, `CurrentPlatformUser()`): `GET overview`, `GET tenants/:id` (panel), `GET tenants/:id/logs?after=&severity=&deviceId=` (403 `CONSENT_REQUIRED` unless base consent >= STANDARD or an ACTIVE session with LOGS), tickets `GET tickets?tenantId&status&priority`, `GET tickets/:id`, `POST tickets/:id/notes|assign|priority|status|close`, sessions `POST sessions`, `GET sessions`, `GET sessions/:id`, `POST sessions/:id/actions { action, target? }`, `POST sessions/:id/view-as`, `POST sessions/:id/end`, alerts `GET alerts?open=true`, `POST alerts/:id/ack`.
  - Actions need session ACTIVE, `endsAt` in the future and scope ACTIONS (409 `SESSION_NOT_ACTIVE`, 403 `SCOPE_NOT_GRANTED`). REFRESH_CONFIG / RESTART_APP / CLEAR_PRINT_QUEUE emit `support.command { sessionId, action, deviceId, target }` via `RealtimeService.emitToOutlet` (device outlet, else all active outlets); CLEAR_PRINT_QUEUE also marks QUEUED/SENT print jobs of those outlets FAILED ("Cleared by support"). ROLLBACK_FLAG (`target` = flag key) upserts `TenantFlag(enabled false)`, `EntitlementService.invalidate(tenantId)`, raises a FLAG_ROLLBACK P3 alert. VERBOSE_LOGS = consent FULL with `fullUntil = now + 1 h`. Each is stored as `SupportAction` and audited via `PlatformAuditService.log` (`SUPPORT_ACTION`).
  - `view-as` (scope VIEW_AS): signs with `JWT_ACCESS_SECRET` the normal claims of an active admin (persona key `admin`, preferably at the session device's outlet) plus `imp: platformUserId`, lifetime min(30 min, time left). Returns `{ accessToken, expiresAt, tenantId, outletId, readOnly: true }`; records `SupportAction VIEW_AS` and audits `SUPPORT_VIEW_AS`.
  - Close ticket: status CLOSED, resolution, customerMessage, closedAt, a note, and a tenant notification (type `support`, `permissionKey: 'support.manage'`). Platform replies notify the tenant too. A session request notifies `support.manage` holders.
- `IncidentsService.runOnce(now)` (every minute): per tenant 15 min window: requests from `requestStats`, errors = sum(count) of API ERROR events, failedPayments = sum(count) of PAYMENT ERROR events -> `incidentFor` -> `TicketsService.createIncident` (P1, source AUTO_INCIDENT, only one open) + `AlertService.raise(INCIDENT, P1)`. The same timer runs `SessionsService.runExpiry` (ACTIVE past `endsAt` -> EXPIRED, unanswered requests after 24 h -> EXPIRED).
- One-line `record` calls: print job final failure (`PrintJobsService.result`, PRINT), payment failure (`PaymentsService.pay/legacyCreate` catch: only for non-Http or >= 500 errors, then rethrow, PAYMENT), WhatsApp send failed for good (`QueueSenderService`, WHATSAPP; also `whatsapp_sent_total`), channel sync FAILED (`ChannelSyncService.notifyFailure`, CHANNEL; covers worker and callback paths), check failures (CHECK). All through an extra trailing `@Optional() diagnostics?` constructor parameter, so existing specs still compile.
- Env in `backend/.env.example`: `LOG_LEVEL`, `ALERT_WEBHOOK_URL`, `METRICS_TOKEN`.

## Specs (all new)
`common/logging/json-logger.spec.ts` (redaction through logger and middleware), `diagnostics.service.spec.ts` (redaction through `record`, consent gating incl. OFF, session = FULL, expired FULL, dedupe/count, never throws), `consent.service.spec.ts`, `client-events.service.spec.ts`, `checks.service.spec.ts` (fake clock: 6 pass incl. fresh device + stale device heartbeat fail, alert once, workers, db, print agent, whatsapp), `health.service.spec.ts`, `retention.service.spec.ts`, `metrics.spec.ts` (auth + text), `support/alert.service.spec.ts`, `tickets.service.spec.ts` (snapshot, global number, close/notify, auto incident), `sessions.service.spec.ts` (lifecycle, expiry, access-log merge), `actions.service.spec.ts` (actions, rollback, clear queue, verbose, view-as), `console.service.spec.ts` (logs CONSENT_REQUIRED, panels, incidents), `common/guards/imp-readonly.guard.spec.ts`. Shared fakes: `diagnostics/diagnostics-test-kit.ts`, `support/support-test-kit.ts` (filters mirror the real repositories).

## Decisions and deviations
- **Imp read-only is a separate global guard, not an edit of `jwt-auth.guard.ts`** (S-B edits that file). It decodes the bearer payload itself (no verification needed, it only restricts), so it works whatever the guard order. The "all permissions at VIEW" cap only applies when `req.user` is already set (order dependent); the non-GET refusal is the hard guarantee. If the planner prefers, call `assertImpersonationReadOnly(req)` from `JwtAuthGuard` after authentication and drop the APP_GUARD.
- **`AppModule` edited** (3 imports + 3 module entries, marked `phase 11 S-D`) and `main.ts`, because logger, middleware and filter wiring live there.
- `SupportTicketStatus`: I use string literals (`'OPEN'`, `'CLOSED'`, ...) everywhere, so the enum rename needs no change from me. Repository filters cast `status as never`.
- Session approve goes straight to ACTIVE (the schema also has APPROVED; unused).
- `consentAllows` is called with level FULL_DIAGNOSTIC + `endsAt` for sessions, as S-A asked.
- First ticket number is 4821 (max + 1 over an assumed start of 4820), matching the design's "#4821".
- `sync_backlog` check exists only for tenants with an `OnlineChannel`; this makes a default demo tenant show exactly 5 passing checks + the failing device heartbeat, as the exit test says.
- Issue "actions" (`RESTART_DEVICE`, `RETRY`) are only listed; no endpoint executes them yet (plan has none). Support's RESTART_APP command covers the restart path.
- Request counting for incidents is in-memory per process (single API instance assumption, same as the rate limiters).

## Uncertain spots CI may flag
- `PlatformAuditService` path `modules/platform/audit/platform-audit.service.ts` and `PlatformAuthGuard`/`CurrentPlatformUser` paths, `EntitlementService` at `modules/entitlements/entitlement.service.ts` were coded against the seams (I confirmed the file names in the other worktrees; contents may change).
- Prisma typings: `DiagEventUncheckedCreateInput`, `SupportTicketUncheckedCreateInput` (`status: 'OPEN'` literal), `tenantFlag.upsert` with `tenantId_flagKey`, `healthCheckRun.createMany`, `supportTicketNote` create without `ticket` relation, `$transaction` interactive callback inside `TenantContext.runAsSystem`.
- Specs use jest-fn mock-call tuples cast through `unknown` and `toMatchObject({ status })` on `HttpException` like existing specs.
- Payments: `.catch((e) => this.paymentFailed(auth, e))` on `repo.transaction(...)`; the existing specs' fake `transaction` returns the async `settle` promise, so it should hold.
- `process.env.METRICS_TOKEN` etc. are read per request (not via ConfigService) so specs can set them.

## Requests
- **S-C**: set `req.featureKey = <feature>` in `EntitlementGuard` once it resolves the route (the request log's `feature` and the 5xx event's `featureKey` read it). Also treat `/diagnostics/**`, `/support/**`, `/metrics` and `/platform/support/**` as skip routes (as PLAN says); `/diagnostics/client-events` must stay reachable in READ_ONLY and SUSPENDED (it is a POST).
- **S-B**: `PlatformModule` must export `PlatformAuditService`/`PlatformAuthGuard` globally (seam). Consider using `assertImpersonationReadOnly` if you want the check inside the JWT guard.
- **S-E**: `metrics.inc('ai_calls_total')` from `common/logging/metrics` per provider call; `DiagnosticsRetention` already deletes `AiFile` rows and stored files (`storageKey` is passed to `BlobStorageService.delete`, so store the blob path there).
- **S-G / S-F (frontend)**: client events go to `POST /diagnostics/client-events` (heartbeat with empty `events`); handle the realtime event `support.command { sessionId, action: REFRESH_CONFIG|CLEAR_PRINT_QUEUE|RESTART_APP, deviceId, target }` (a null `deviceId` means every device of the outlet). Access log shape above. Notification `type 'support'` with `data.sessionId` for approval prompts and `data.ticketId` for replies.
- **Planner**: merge `SupportTicketStatus` rename (nothing needed from S-D); check `AppModule` import order (AlertsModule and DiagnosticsModule are global); `WorkerHeartbeats` interval table lives in `diagnostics/worker-heartbeats.ts` (add new workers there).
