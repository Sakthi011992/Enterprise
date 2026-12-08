# S-F report: Platform console (frontend)

Branch `phase11/s-f`. Nothing was compiled or run (no toolchain here); CI is the compiler.

## What was built (`frontend/lib/features/platform/**`)
- **Own session.** `data/platform_session_store.dart`: Hive box `platform_session` (never the venue `session` box) with `HivePlatformSessionStore` and `MemoryPlatformSessionStore` (tests). Keeps access/refresh token, the user JSON and the `X-Platform-Trust` token (the trust token survives sign-out). The box is opened lazily; `main.dart` is untouched.
- **Own Dio.** `data/platform_dio.dart`: `AppConfig.apiBaseUrl`, Bearer platform token, `X-Platform-Trust` header, refresh through `POST /platform/auth/refresh`, its own `platformSessionExpiredSignal`. 401 on `/platform/auth/*` is never refreshed.
- **Session controller.** `PlatformSessionController` (`platformSessionProvider`): `ensureRestored()` (lazy, called by the router redirect on the first platform path), `login` (a trusted browser comes back signed in, step DONE), `verify`, `signOut`.
- **Repositories** (abstract + Http + Mock, `--dart-define=PLATFORM_MOCK=true`): auth, tenants, plans/flags, revenue/invoices, support. Mocks hold the design data (five tenants, plan matrix of PLAN 2.2, qr_ordering.v2 beta 0.4 % vs 0.3 %, 12 MRR bars, pass-through rows, tickets #4821/#4830/#4831, live session `s-4821` with a 23:41 countdown). Mock sign-in: `superadmin@platform.local` / `Platform@123` and `support@platform.local` / `Support@123`, first sign-in enrols (QR + secret), the code is `123456`.
- **Screens.**
  - `/platform/signin` (two steps, wrong-code message from the design, QR from `qr_flutter` plus the secret as `SelectableText`, "Trust this browser for 12 hours").
  - Platform shell with tabs Tenants, Plans & features, Usage & revenue, Support, user label, sign out.
  - Tenants: table at 1000 px or more, cards below; filters; plan-request inbox with approve/reject; New tenant dialog with validation and the invite link; detail panel (plan, cycle, add-ons, apply now/at renewal, feature overrides, limit overrides with reason, beta and flags, read-only consent level, Suspend/Reactivate with reason, "Ask to view as tenant" creating a `LOGS`+`VIEW_AS` session request).
  - Plans: editable matrix (tap a cell to cycle none, included, add-on; limit and price fields), Publish with confirm (saveDraft then publish per edited plan), version history dialog, add-on prices, Feature rollout card (stage chips, beta error rate vs normal, threshold, kill switch with required reason, switch back on).
  - Revenue: KPI tiles, MRR bars, feature-use bars, pass-through table, invoices list with status filter, Record payment dialog (date, method, reference) and PDF.
  - Support console: tenant health list with P1/P3, ticket queue, tenant panel signals, live log tail (poll 5 s via `platformLogPollProvider`, severity filter, text filter, `CONSENT_REQUIRED` shown as a message), Request live session dialog.
  - Session page `/platform/support/sessions/:id`: banner and countdown (1 s ticker, also re-checks every 5 s while REQUESTED), five actions each behind a confirm, rollback flag field, timeline plus add note, close ticket and notify (resolution, customer message, end session checkbox), End session.
- **Roles.** Support sees everything but edit controls are hidden (new tenant, plan/override/flag edits, suspend, publish, kill, record payment).
- **Router.** `platform_routes.dart` exports `isPlatformPath`, `platformRedirect` and `platformRoutes()`. In `core/router/app_router.dart` (blocks marked `// phase 11 S-F`): imports, a `ref.listen` on `platformSessionProvider`, an early branch in `redirect` for `/platform` paths (own session only; unauthenticated goes to `/platform/signin`, signed-in on signin goes to `/platform/tenants`; while the stored session loads nothing redirects), and `...platformRoutes()` outside the venue ShellRoute. No tenant screen touched.
- **ARB.** 333 `plt_*` keys appended to `app_en.arb`; `app_ta.arb` and `app_hi.arb` carry English copies with `x-untranslated`. Generated `app_localizations*.dart` untouched (committed ones are already stale, CI regenerates).

## Tests (`frontend/test/platform/`)
`platform_test_helpers.dart` (committed; `tapKey`, `typeKey`, `pressedOf`, `waitToast`, `pltSurface` 1400x4000, `pltUnmount` to cancel timers) plus sign-in (two steps, wrong code, trust), redirect logic, tenants (list, search, New tenant validation, suspend needs reason, Support cannot create), plans (publish confirm, kill switch reason, stage move, Support read-only), support (health + masked logs, 5 s polling, consent-required, session request, countdown + action confirm + rollback, close ticket).

## Backend shapes assumed (please confirm; parsing is tolerant)
- `GET /platform/tenants/:id`: summary fields at top level (`plan`, `status`, ...), plus `subscription { cycle, currentPeriodEnd, trialEndsAt, addons: [{key, quantity}|key] }`, `overrides { features: [{featureKey, enabled, until, reason}], limits: [{key, value, reason}] }` (or top-level `featureOverrides`/`limitOverrides`), `flags: [{flagKey|key, description, enabled|null}]`, `beta`, `consentLevel` (or `consent.level`), `createdAt`.
- `GET /platform/support/overview`: `{ tenants|data: [{ id, name, health, healthText, priority?, ticketNumber? | ticket {number, priority}, outlets }], incidents?, openTickets? }`. `GET /platform/support/tenants/:id`: `{ id, name, city, outlets, plan {name}, appVersion|appVersions[], accessLevel|consentLevel, errorRatePct|errorRate, failedPayments, devicesOnline/devicesTotal | devices {online,total}, syncBacklog }`. Logs: `{data:[{id, createdAt|at|time, severity, message, deviceId}]}`; `severity` is sent as the lowest level wanted (`WARN`, `ERROR`, `INFO`).
- `PUT /platform/plans/:key/draft` then publish returns `{ version }`; add-on `PUT /platform/addons/:key` body `{ name, priceMonthly, priceYearly, isActive }`.

## Requests (for S-D / planner)
1. S-D: the contract has no way to read or end a session from the platform side. The UI calls `GET /platform/support/sessions/:id` returning `{ id, tenantId, tenantName, ticketId?, ticket? {id, number, subject, notes[]}, deviceName?, status, scope[], endsAt, approvedByName?, actions: [{action, target, result, createdAt}], flagHint? }` and `POST /platform/support/sessions/:id/end`. Also `GET /platform/support/tickets` (list with `number, tenantId, tenantName, subject, priority, status`) and `POST /platform/support/tickets/:id/notes {body}`. `POST .../close` is sent `{ resolution: FIXED_CONFIG|FIXED_RESTART|CODE_FIX, customerMessage }`.
2. S-B: invoice PDF needs the bearer header, so the UI downloads bytes and only toasts the file name (same as the franchise statement PDF); no save/open mechanism exists in the app yet. A signed short-lived URL would let the button open it.
3. Planner: `app_router.dart` import block and redirect branch are small and marked; merge with S-G/S-H blocks.

## Uncertain spots CI may flag
- `GoRouter.maybeOf` (go_router 13) is used in the support screens; if missing, replace with a try around `GoRouter.of`.
- Dropdown `AppSelect` values always come from the item list; the filter selects reset to "all" when a plan disappears.
- `find.textContaining(..., findRichText: true)` for the log lines; the log level filter default is WARN, so INFO lines are not shown.
- Price/limit fields in the plans matrix use `AppTextField(label: '')`, which leaves a small empty label gap.
- Venue memory: nothing new to save.
