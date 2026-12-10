# S-G report: tenant subscription, entitlements, monitoring, client diagnostics (frontend)

Branch `phase11/s-g`. No toolchain was available: nothing was compiled, analysed or run. CI is the first compile.
Everything was written against PLAN 2.5/2.6 contracts and the existing Phase 9/10 patterns.

## Built
### `core/entitlements/**`
- `entitlements_models.dart`: `Entitlements` (`status, mode, banner, features, limits, flags`), `AppMode`, `FeatureEntitlement`,
  `LimitUsage`, `EntitlementBanner`. `allows(key)` is true for unknown keys; `Entitlements.allowAll` is the fallback.
- `entitlements_repository.dart`: `EntitlementsRepository`, `HttpEntitlementsRepository` (404 -> allow-all, other errors thrown),
  `MockEntitlementsRepository` (+ `growthTrialEntitlements()`), `saasMockEnabled` (`--dart-define=SAAS_MOCK=true`, shared by the
  subscription and monitoring repositories).
- `entitlements_provider.dart`: `entitlementsProvider` (StateNotifier<Entitlements>), refreshed at login and on outlet switch (listens
  to user id + outlet id), every 60 s (`entitlementsRefreshIntervalProvider`, null in tests), and on 402/403 feature errors via
  `EntitlementsInterceptor` (codes FEATURE_NOT_IN_PLAN, FEATURE_OFF_AT_OUTLET, SUBSCRIPTION_READ_ONLY, SUBSCRIPTION_SUSPENDED,
  LIMIT_REACHED). A failed refresh keeps the last map (allow-all if there never was one). `canWriteProvider`,
  `featureAllowedProvider`, `saasClockProvider`. The interceptor is added to the shared `dioProvider` Dio by
  `entitlementsDioHookProvider` (so `providers.dart` is untouched).
- `feature_nav.dart`: `navFeatureById` (incl. `ai`/`ai-assistant` -> `ai_assistant`), `featureForRoute` (also `/ai`,
  `/menu/outlet-prices`, `/reservations`, `/settings/guest-ordering`), `applyNavEntitlements` (admin = `subscription.view`: NOT_IN_PLAN
  stays visible and locked; OFF_AT_OUTLET and staff: hidden), `entitlementRedirect` (locked feature -> `/locked?feature=&reason=`;
  SUSPENDED -> `/settings/subscription` for admins, `/locked?reason=SUSPENDED` for others).
- `locked_feature_screen.dart`, `subscription_banner.dart` (`SubscriptionBanner`, `NavUpgradeChip`, `entitledNavProvider`), `sub_l10n.dart`.

### Shell, nav, router, POS
- `nav_registry.dart`: two new Settings items `subscription` (`subscription.view`) and `monitoring` (`support.manage`). This is how
  the settings section list works in this app (nav items). `test/shell/nav_filter_test.dart` `adminMatrix` got the two keys so
  "Admin sees every nav item" still holds.
- `app_shell.dart`: uses `entitledNavProvider`; locked tiles show the Upgrade chip (compact rail: lock icon); `SubscriptionBanner` and
  `SupportSessionStrip` under the top bar.
- `app_router.dart` (marked `phase 11 S-G`): routes `/locked`, `/settings/subscription`, `/settings/monitoring`; entitlement redirect
  after the permission redirect; router refreshes when `entitlements.routingKey` changes.
- `pos_screen.dart`: one line, `canStart` also needs `canWriteProvider` (covers table grid, "Start order", "Open tab").
- `main.dart`: one line, `ref.watch(saasLifecycleProvider)`.

### `core/diagnostics/**` (not started in tests)
- `DiagnosticsReporter` (injectable transport + clock): queue cap 200, batches <= 50, flush every 30 s or at 20 events, heartbeat
  every 60 s (a call with `events: []`), consent from `GET /diagnostics/consent` (OFF drops and clears; ERRORS_ONLY keeps ERROR;
  STANDARD adds WARN; FULL keeps all while `fullUntil` is in the future), client-side masking (`maskPii`, `maskContext`: phones
  `••••7720`, emails, card runs, `pin=`/`password=`, rupee amounts; ids, ISO dates and UUIDs left alone), flag keys attached.
- `DiagnosticsInterceptor` (5xx and timeouts, skips `/diagnostics/`), `DiagnosticsHooks` (FlutterError.onError,
  PlatformDispatcher.onError, slow frames > 700 ms as WARN `SLOW_FRAME`; chains and restores).
- `diagnosticsReporterProvider` (never started by itself), `diagnosticsLifecycleProvider` and `saasLifecycleProvider` (start/stop on
  sign-in/out; watched only by `PosApp`).
- `support_commands.dart`: listener on `support.command` (`realtimeClientProvider.on`). REFRESH_CONFIG -> entitlements + `/auth/me`
  refresh; RESTART_APP -> web `launchUrl(Uri.base, webOnlyWindowName: '_self')`, otherwise `router.go('/login')` (no splash route
  exists, a signed-in user lands on home); VERBOSE_LOGS -> re-read consent; CLEAR_PRINT_QUEUE -> `clearPrintQueueProvider`
  (default: unsupported, reports a WARN `COMMAND_UNSUPPORTED`, because the app has no print queue API; the print agent owns it).

### `features/subscription/**`
`/settings/subscription`: plan cards with monthly/yearly toggle (Upgrade / Downgrade / Talk to sales all send requests), features table
with outlet selector (only when the session has more than one outlet) and per-outlet switches (dependency error shown), usage bars with
limit banner, Buy add-on and "Upgrade to X", SaaS invoices with PDF (through `subFileSaverProvider`, `FilePicker.saveFile` like the
ledger export), "Export my data" (`GET /subscription/export`).

### `features/monitoring/**`
`/settings/monitoring`: five consent cards (the fifth, Live support session, is informational), masking note, health tiles + app
version, recent issues with actions, automatic checks, tickets list/detail with notes, support access log, End all support access
(confirm), Download my logs (a JSON file built from health, issues and checks), Raise a ticket dialog.
`SupportSessionStrip` (in the shell): banner with Review for `support.manage` EDIT holders, `showSessionApprovalDialog` (15/30/60 min,
Approve/Decline), countdown chip + End session for sessions running. Polls `GET /support/sessions` every 30 s
(`supportPollIntervalProvider`).

### Tests (`frontend/test/{entitlements,diagnostics,subscription,monitoring}`)
Own helper `entitlements/saas_test_helpers.dart` (`saasTestApp`, `saasSession`, `saasSurface` 1400x4000, `tapKey`, `typeKey`, `pressedOf`).
Covers: locked nav for admin vs hidden for staff, outlet-off hidden, route redirects, banner per mode (past due, grace, read-only,
suspended), locked screen, provider (keeps last map, allow-all on failure, no read signed out), interceptor, subscription page (cards,
cycle, outlet toggle, dependency error, upgrade request, add-on request, downgrade, PDF, export, no access), monitoring (consent change,
end all access with confirm, raise ticket, ticket notes, download logs, issue action, view-only), session approval (approve with
minutes + countdown chip, decline, end, permissions), reporter (masking, 50-per-call batching, auto flush at 20, failure keeps events,
heartbeat, consent filters, queue cap), Dio interceptor, support commands.

## Decisions and deviations
- Settings registration is by `NavItem` (that is how the app lists settings); no separate settings section list exists.
- READ_ONLY: the POS buttons are disabled via `canWriteProvider`; there is no tooltip (a banner already explains it). The floor plan's
  "Start order" button lives in a non-consumer widget and was not touched; it opens `/pos?tableId=` where the table grid is disabled.
- Entitlement/diagnostics background work is wired through `saasLifecycleProvider`, not in `main()`; error hooks are therefore
  installed after sign-in only.
- `GET /subscription` gets an optional `?outletId=` so the features table can show another outlet's switches (contract has no param).
- Locked admin entries navigate to the route, and the router sends them to `LockedFeatureScreen` (with an Upgrade button).
- The `customers` nav item (CRM + reservations tab) is gated by `crm`; `reservation-settings` by `reservations`; `my-shifts` by `hr`.

## Uncertain spots CI may flag
- `ref.listen(..., fireImmediately: true)` inside the StateNotifierProvider body; `ErrorInterceptorHandler()` constructed directly in
  tests; `dart:ui` typedef imports in `diagnostics_hooks.dart` (`ErrorCallback`, `TimingsCallback`).
- Test text finders rely on the English strings of the new ARB keys; toasts are pumped out with `waitToast`.
- Interceptor ordering: the entitlement and diagnostics interceptors are appended after the auth interceptor (so they see the
  response after the refresh-and-retry path).
- ARB: `ta`/`hi` carry English copies marked `x-untranslated`; generated l10n files were not touched.
- No slow-frame unit test (`FrameTiming` has no stable public constructor across Flutter versions).

## Requests
- **S-D**: `POST /diagnostics/issues/:id/action` `{ action: 'RESTART_DEVICE' | 'RETRY' }` is called by "Recent issues" actions but is not
  in the PLAN contract. Please add it (or tell me to drop the buttons). Also: the heartbeat is `POST /diagnostics/client-events` with
  `events: []` plus `appVersion`, `mode` and optional `deviceId`; it must accept an empty batch and update the device.
  `GET /support/access-log` rows are read leniently (`text`/`summary`/`message`, `at`/`createdAt`); `GET /diagnostics/checks` as
  `[{ check, ok, durationMs, detail, createdAt }]`; `GET /support/sessions` rows with `status, reason, scope, minutes, endsAt`,
  `device.name` (or `deviceName`), `requestedBy.name` (or `requestedByName`), `ticketNumber`. `support.command` payload
  `{ sessionId, action, deviceId, target }`; clients ignore a command whose `deviceId` is another device (the app has no own device id
  yet, so it accepts all).
- **S-C**: `GET /subscription` `features[].includedIn` is shown as text; accept an optional `outletId` query; `FEATURE_DEPENDENCY`
  should carry `details.dependents` (names); `/entitlements` `banner.kind` in PAST_DUE | GRACE | READ_ONLY | SUSPENDED and `mode`
  in NORMAL | BANNER | READ_ONLY | SUSPENDED.
- **S-H**: register the AI nav item with id `ai` or `ai-assistant` and route `/ai`; both map to `ai_assistant`.
- **Planner**: `Perm`-gated nav items `subscription` and `monitoring` were added to `nav_registry.dart`; the `nav_filter_test.dart`
  `adminMatrix` edit is the only change to an existing test.
