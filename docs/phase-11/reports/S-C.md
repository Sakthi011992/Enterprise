# S-C report: entitlements and subscription backend

Branch `phase11/s-c`. No toolchain: nothing was compiled or run by jest. What I did run (node with type stripping): the route
map against every real controller (122 paths, all covered, no duplicate prefixes) and the zip writer (readable by Python's
`zipfile`, CRC check passes). Everything else, including all specs, is CI's first compile.

## Built
`backend/src/modules/entitlements/` (`@Global()` `EntitlementsModule`):
- `feature-routes.ts`: `FEATURE_ROUTES`, `CORE_ROUTES`, `SKIP_ROUTES`, `PUBLIC_FEATURE_ROUTES`, `READ_ONLY_ALLOWED`,
  `SUSPENDED_ALLOWED` + `classifyPath`, `publicFeatureFor`, `methodRouteAllows`, `normalizePath`, `prefixMatches`.
- `entitlement.service.ts` `EntitlementService`: `forTenant(tenantId)` (60 s cache, concurrent loads share one promise, failed
  loads are not cached), `invalidate(tenantId?)` (no arg = all, also flags and plan list), `check(tenantId, outletId|null, key)`,
  `limit(tenantId, key)`, `flagsFor(tenantId)`, `publishedPlans()`; public `clock` property for specs.
- `limit.service.ts` `LimitService`: `assertCanAdd(tenantId, 'users'|'screens'|'outlets', n = 1)`, `meter(tenantId, 'whatsapp_messages'|'ai_credits', n)`,
  `remaining(tenantId, key)`, plus extras `used(tenantId, key)` and `refund(tenantId, key, n)`.
- `entitlement.guard.ts` `EntitlementGuard`, `entitlements.controller.ts` + `entitlements.service.ts` (`GET /entitlements`),
  `entitlement-view.ts` (pure: features/upgradeTo/banner), `entitlements.repository.ts` (every read in `TenantContext.runAsSystem`),
  `entitlements-test-kit.ts` (fake repo + services for specs).
`backend/src/modules/subscription/`: controller, service, repository, `data-export.*`, `zip-writer.ts`, DTOs.
One-line hooks: `UsersService.create` (users), `DevicesService.create` (screens, only KDS/TV/KIOSK), `OutletsService.create`
(outlets), queue sender (WhatsApp meter). `app.module.ts`: both modules + `EntitlementGuard` as the LAST `APP_GUARD`
(after Jwt, Permission, FranchiseScope, Roles).

## Endpoints
- `GET /entitlements` (any signed-in user): `{ status, mode: 'NORMAL'|'BANNER'|'READ_ONLY'|'SUSPENDED', banner: { kind: 'PAST_DUE'|'GRACE'|'READ_ONLY'|'SUSPENDED', text, dueAt: ISO|null }|null, features: { [key]: { allowed, reason: null|'NOT_IN_PLAN'|'OFF_AT_OUTLET', inPlan: 'INCLUDED'|'ADDON'|'NONE', upgradeTo: 'growth'|'pro'|'enterprise'|null } }, limits: { [key]: { limit: number|null, used } }, flags: { [flagKey]: boolean } }`.
  `mode` is saas-math `modeFor`, so PAST_DUE/GRACE give `BANNER` (not NORMAL). `upgradeTo` = cheapest published plan that INCLUDES the feature (set only for NOT_IN_PLAN). `dueAt` = oldest unpaid SaaS invoice due date (only queried when mode != NORMAL).
- `GET /subscription` (`subscription.view` VIEW): `{ plan: { key, name, version, cycle, price, renewsOn, status, trialEndsAt }, plans: [{ key, name, version, priceMonthly, priceYearly, limits: {k: n|null}, features: [{ key, mode }] }], features: [{ key, name, core, includedIn: planKey[], needs: key[], status: 'INCLUDED'|'ADDON_ACTIVE'|'NOT_IN_PLAN'|'OVERRIDE', outletEnabled }], usage: [{ key, used, limit }], addons: [{ key, name, active, quantity, price }], pendingRequests: [...] }`. Money is a 2 dp string (or null); `renewsOn` is `YYYY-MM-DD` (period end + 1 day).
- `PUT /subscription/outlet-features` `{ outletId, featureKey, enabled }` (EDIT): 404 outlet; 400 `UNKNOWN_FEATURE` / `FEATURE_CORE`; 403 `FEATURE_NOT_IN_PLAN`; 409 `FEATURE_DEPENDENCY` with `details.needs` (enabling) or `details.dependents` (disabling). Audited, then `invalidate(tenantId)`. Returns `{ outletId, featureKey, enabled }`.
- `POST /subscription/requests` `{ kind, planKey?, addonKey?, cycle?, note? }` (EDIT): 400 `UNKNOWN_PLAN|UNKNOWN_ADDON|CYCLE_REQUIRED`, 409 `REQUEST_PENDING` for an identical pending one; creates `PlanChangeRequest` and `AlertService.raise({ tenantId, kind: 'PLAN_REQUEST', severity: 'P3', title, detail })`.
- `GET /subscription/invoices` (VIEW; drafts hidden), `GET /subscription/invoices/:id/pdf` (VIEW; `SaasInvoicePdfService.render(id)`, 501 `NOT_IMPLEMENTED` when absent, 404 for another tenant's invoice).
- `GET /subscription/export` (EDIT): `application/zip` attachment, one CSV per main table (outlets, users, categories, products, customers, orders, payments, stock_items, vendors, purchase_orders, expenses, reservations, saas_invoices) + README. Secret-looking columns (hash/secret/token/pin/password) are dropped, formula-leading cells are quoted with `'`.

## Guard behaviour (in order)
1. Route classified by the longest matching prefix across the three lists (`req.route.path` with the global prefix `API_PREFIX/API_VERSION` stripped). SKIP routes pass untouched (no feature, no mode check): that is how auth, subscription, entitlements, platform, support, diagnostics, metrics, health and webhooks stay reachable when suspended.
2. `@Public()` handler: only `PUBLIC_FEATURE_ROUTES` (`public/order`, `public/reservations`, `public/queue`, `guest`); feature off for the tenant -> 404. Tenant is found from `:outletCode` (outlet by code), `:qrToken` (table), or the (unverified) claims of a guest bearer token; if none of these is present (e.g. `entry/:publicToken`) the request passes. Lookups cached 60 s.
3. No `request.user.tenantId` -> pass. Feature routes: 403 `FEATURE_NOT_IN_PLAN` / `FEATURE_OFF_AT_OUTLET`, both `{ feature }`, outlet = `request.user.outletId`.
4. Mode: SUSPENDED (and CANCELLED) -> 402 `SUBSCRIPTION_SUSPENDED` unless in `SUSPENDED_ALLOWED` (`GET accounting/export*`, `GET hr/payroll/export*`); READ_ONLY -> POST/PUT/PATCH/DELETE give 402 `SUBSCRIPTION_READ_ONLY` unless in `READ_ONLY_ALLOWED` (`POST orders/:id/payments`, `orders/:id/close`, `orders/:id/bill`, `POST payments`, `POST reports/z`, `reports/x/print`, `day-close/z-lock`, and any method on `notifications`). A TRIAL whose `trialEndsAt` has passed counts as READ_ONLY immediately.
Routes found for the plan's "settle/close/day close/export": payments `POST /orders/:id/payments` and `/orders/:id/close` (order-payments controller), `POST /payments`, day close `POST /reports/z` (+ `reports/x/print`) and `POST /day-close/z-lock`; exports are GET.

## Decisions and deviations
- Route map (judgement calls): `online/orders` and `online/channels` -> `online_ordering` (the channels list also holds the OWN channel); `online/credentials|sync-jobs|settlements|simulate` -> `aggregators`. `crm/customers` is `crm` even for the house-account sub-routes in the accounting module. `tables/qr-sheet`, `tables/:id/guest-pin`, `tables/:id/qr` -> `qr_ordering` (inside core `tables`). `kiosk`, `admin/kiosk`, `tabs`, `locker`, `cash-drawer`, `printers`, `devices`... are core. `webhooks` added to SKIP_ROUTES (not in the brief). `ai` -> `ai_assistant` and `platform|diagnostics|support|metrics|health` are listed although those controllers are not in this tree.
- Coverage rule in the spec: the LONGEST matching prefix across the 3 lists must exist, the same prefix may not be in two lists; path-less `@Controller()` files are covered by their method paths. PUBLIC_FEATURE_ROUTES must be a subset of FEATURE_ROUTES.
- Tenant with no `Subscription` row: everything allowed, no limits, NORMAL (never lock out by a missing row).
- Internal tenants for `flagOn` = env `PLATFORM_INTERNAL_TENANTS` (comma tenant ids or slugs), default `default`.
- Usage period = IST calendar month. `meter` adds first (atomic upsert increment), then if over the limit gives the amount back and throws; the queue sender refunds when the send fails after metering. Over-limit WhatsApp -> row fails for good (`NonRetryable`, "LIMIT_REACHED: ...") and the existing SMS fallback runs.
- `GET /subscription/export` is synchronous (the plan said "async"): built in memory, 100k rows per table cap; no job table exists.
- Zip: no zip library in `package.json` (archiver/jszip/adm-zip are only transitive via exceljs), so `zip-writer.ts` is a store-only writer (CRC-32 table, UTF-8 names, no ZIP64, throws beyond 65,534 files / 4 GiB).
- `apiError` has no name for 402 ("Error" is used as the `error` string); the `code` is correct.
- Entitlement reads run as system (cache keyed by explicit tenant id); the guard runs after JwtStrategy so tenant context is set.

## Uncertain spots CI may flag
- `import { SaasInvoicePdfService } from '../platform/saas-invoice-pdf.service'` and `import { AlertService } from '../support/alert.service'` in `subscription.service.ts` are paths I guessed/derived from the seams; neither file exists in this tree, so these two imports (and `subscription.service.spec.ts`, which loads the service) only compile after merge. Also `SaasInvoicePdfService` must be EXPORTED by the global `PlatformModule`, otherwise the optional injection is silently undefined and the PDF route answers 501.
- Prisma types: `usageMeter.upsert` with `tenantId_key_period`, `outletFeatureToggle.upsert` with `outletId_featureKey`, `SubscriptionRow` payload type, `device.count` with `type: { in: [...] }`.
- `entitlements.repository.ts` reads `prisma.tenant`, `featureFlag`, `betaTenant`, `diningTable` (qrToken) in system context.
- Specs were never run: the fake repo (`entitlements-test-kit.ts`) is hand-built to the repository's method names.

## Requests
- **Planner (merge)**: fix the two import paths above if S-B/S-D name their files differently; ensure `app.module.ts` keeps `EntitlementGuard` after `RolesGuard` and that `EntitlementsModule`/`SubscriptionModule` stay imported.
- **S-B**: call `EntitlementService.invalidate(tenantId)` after every subscription/override/addon/limit change, plan approval and suspend/reactivate (changes otherwise show within 60 s), and `invalidate()` after a plan publish; export `SaasInvoicePdfService` from the global `PlatformModule` with `render(invoiceId): Promise<Buffer>`; when approving a `PlanChangeRequest`, update its status (this module only creates them).
- **S-D**: flag changes/kill switch -> `EntitlementService.invalidate(tenantId)` (or no-arg) for the 1-minute promise to hold at the edge; `support`/`diagnostics`/`metrics`/`platform` route prefixes are skipped by the guard.
- **S-E**: call `LimitService.meter(tenantId, 'ai_credits', n)` (402 `AI_CREDITS_EXHAUSTED` `{ key, limit, used }`); `assertCanAdd(tenantId, 'users', n)` supports a batch size; the `ai` prefix is feature-gated by `ai_assistant`.
- **S-G**: `mode` can be `BANNER`; banner `kind` values are the 4 above; money in `GET /subscription` is a string.
- **Planner (api-error)**: optionally add `402: 'Payment Required'` to `ERROR_NAMES` in `common/filters/api-error.ts`.
