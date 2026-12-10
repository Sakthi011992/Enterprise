# S-A report: data model, catalog seed, permissions, math, TOTP, redaction

Branch `phase11/s-a`. No toolchain was available (CI is the first real compile), but I could run the pure specs
(`saas-math`, `totp`, `redact`) through esbuild with a small Decimal/jest shim, and typecheck those files with `tsc`
against stubs: 86 + 22 + 17 tests pass and the three modules typecheck. Schema, migration, seed and `menu-fixture.spec.ts`
(needs exceljs) were NOT executed.

## Built
- **Schema** (`prisma/schema.prisma`): every Phase 11 enum and model of PLAN 2.1, normal multi-line style, plus
  `Device.appVersion`, `mode`, `lastErrorAt`.
- **Migration** `20261226100000_saas_monitoring_ai/migration.sql`: the DDL part was *generated from the schema text* by a
  small script (so names/defaults cannot drift by typo), then data SQL appended (catalog, plans v1, add-ons, per-tenant
  subscription/consent/profile, permission grants).
- **Permissions**: `subscription.view` (41), `support.manage` (42), `ai.use` (43), all group Admin. Grants: admin
  EDIT/EDIT/EDIT; outletadmin VIEW/VIEW/EDIT; manager NONE/VIEW/EDIT. `outletadmin` is derived from the admin matrix, so
  its two VIEW rows are explicit overrides in `OUTLET_ADMIN_MATRIX`. Spec extended. Dart: `Perm.subscriptionView`,
  `Perm.supportManage`, `Perm.aiUse`.
- **`modules/saas/saas-catalog.ts`** (extra file, not in the plan): `FEATURE_CATALOG`, `DEFAULT_PLANS`, `DEFAULT_ADDONS`,
  `LIMIT_KEYS` and types. The seed uses it; S-B/S-C can use it for specs. The migration SQL holds the same rows.
- **Math / TOTP / redact** with specs (names below).
- **Seed** `seedSaas(...)` after `seedOnlineChannels` (see credentials).
- **AI fixture** `backend/test/fixtures/ai/menu-fixture.ts` + `src/modules/saas/menu-fixture.spec.ts`.

## Decisions
### TENANT_MODELS (added)
`Subscription, TenantFeatureOverride, TenantLimitOverride, OutletFeatureToggle, UsageMeter, PlanChangeRequest,
SaasInvoice, TenantProfile, TenantFlag, DiagnosticsConsent, DiagEvent, SupportTicket, SupportSession, SupportAction,
AiSession, AiFile, ChangeSet, ColumnMappingProfile, AiInsight`.
- **Not added**: platform-only (`PlatformUser, PlatformTrustedDevice, PlatformAuditLog, PlatformAlert, Feature, Plan,
  PlanFeature, PlanLimit, Addon, Coupon, FeatureFlag, BetaTenant`); `HealthCheckRun` (nullable tenantId: platform-wide
  runs have none); child rows without tenantId (`SubscriptionAddon, SupportTicketNote, AiMessage, ChangeSetItem`).
- How the extension treats them: it only filters when a tenant context exists and `system` is not set. `where.tenantId`
  is added to `findUnique/update/delete/upsert` as an extra filter, which is fine for models whose `@id` is `tenantId`
  or contains it (`TenantProfile`, `DiagnosticsConsent`, composite ids). `create` forces/validates `tenantId`.
- **Consequences for others**: platform routes and jobs (dunning, billing, health checks, flag rollback, AI file cleanup,
  insight job) run with no tenant context so they see all tenants. Any code that runs *inside a tenant request* but needs
  other tenants' rows (e.g. an entitlement cache refresh, `BetaTenant` reads are fine since it is unscoped) must wrap in
  `TenantContext.runAsSystem`. Creates on these models must pass `tenantId` explicitly (not in `TenantScopedDelegate`).
- `BetaTenant` is deliberately unscoped (platform-only, read by `flagOn` callers for the current tenant's own id).

### FKs
- Real FKs: `PlatformTrustedDevice -> PlatformUser` (CASCADE), `PlanFeature/PlanLimit -> Plan` (CASCADE),
  `Subscription -> Plan` (RESTRICT), `SubscriptionAddon -> Subscription` (CASCADE) and `-> Addon` (RESTRICT),
  `SupportTicketNote -> SupportTicket` (CASCADE), `AiMessage -> AiSession` (CASCADE), `ChangeSetItem -> ChangeSet`
  (CASCADE). All `ON UPDATE CASCADE`.
- No FK to `tenants` or `outlets` (plain ids, as in Phase 10), none from `PlanFeature.featureKey -> Feature`, from
  `pendingPlanId`, `couponId`, `SupportAction.sessionId`, `SupportSession.ticketId`, `AiMessage.changeSetId`.
- Extra indexes beyond the plan (cheap lookups): `platform_trusted_devices(platformUserId)`, `subscriptions(planId)`,
  `subscriptions(status)`, `outlet_feature_toggles(tenantId)`, `plan_change_requests(tenantId)`, `ai_files(tenantId)`,
  `ai_files(expiresAt)`.
- Arrays are `TEXT[] DEFAULT ...` without NOT NULL (what Prisma emits, as in Phase 10).

### Semantics I had to choose (saas-math)
- `resolveEntitlements`: an add-on that lists a feature turns it on even if the plan has no row for it; override cannot
  disable a `core` feature; `until` is exclusive; only catalog keys appear in `features`; limit keys = plan limits +
  add-on delta keys + override keys; a delta on a key the plan lacks starts from 0; unlimited (null) stays null;
  limit override replaces everything.
- `flagOn(flag, tenant, isInternal)`: **`flag` takes an optional `key`** (needed for the PERCENT_25 hash; PLAN's
  `{stage, killed}` alone cannot hash tenantId+flagKey). Order: killed -> override -> stage. Stages are cumulative
  (BETA includes internal, PERCENT_25 includes beta and internal). Hash = FNV-1a 32 over `tenantId + flagKey`, `% 100`
  (`flagBucket` is exported).
- `dunningStatus(current, oldestUnpaidDueAt, now, cfg = DUNNING)`: whole days (floor) after `dueAt`; fewer than 1 day or
  nothing unpaid: dunning states return to ACTIVE, TRIAL/ACTIVE stay. `trialStatus` null end date = TRIAL; `now >=
  trialEndsAt` = READ_ONLY. `modeFor(CANCELLED)` = SUSPENDED.
- `periodFor` returns `YYYY-MM-DD` strings; month-end clamp means 31 Jan -> end 27 Feb (next period starts 28 Feb).
- `invoiceLines(plan: {name, price|null}, addons: {name, price, quantity?}[], coupon|null, cycle)`: prices are already the
  price for `cycle`; coupon percent wins over amount, capped at the gross, no line for a zero discount.
- `proration`: dates may be `YYYY-MM-DD` or `Date` (UTC calendar day); change day counts; out-of-period changes clamp.
  Growth -> Pro on 20 Dec in 10 Dec..9 Jan: credit 2031.58, charge 4063.84, net 2032.26.
- `saasTax` uses `gstSplit(base, 18, platformState, tenantState)`: **a null tenant state counts as same state**
  (CGST+SGST), that is how `gstSplit` behaves.
- `financialYear(Date)` reads the instant in IST; a string is read as a date.
- `consentAllows`: STANDARD stores ERROR/WARN from any source plus INFO from sources `DEVICE` and `CHECK`; DEBUG and other
  INFO only in FULL. FULL needs `fullUntil` in the future; **null or past counts as STANDARD** (callers for a live
  support session should pass FULL_DIAGNOSTIC with the session's `endsAt`). Perf events (slow frame/request) should be
  emitted as WARN or source DEVICE to be stored at Standard.
- `incidentFor`: failedPayments >= 5, or requests >= 20 and errors/requests > 0.10.
- `forecast(history, from, days = 7)`: `from` is a business date (`YYYY-MM-DD` or a Date read in UTC); returns
  `{ days: {date, net, covers}[], topItems: {productId, qty}[] }` with plain numbers (net 2 dp, covers integer).

## Exported names (exact)
### `backend/src/modules/saas/saas-math.ts`
Types: `FeatureMode, EntitlementInput, Entitlements, OutletDecision, FlagStageName, SubscriptionStatusName, AppMode,
BillingCycleName, InvoiceLineKind, InvoiceLine, InvoiceCoupon, ForecastDay, ForecastResult, DiagLevelName,
DiagSeverityName, DiagSourceName`.
```ts
resolveEntitlements(i: EntitlementInput): { features: Record<string, boolean>; limits: Record<string, number | null> }
outletAllowed(features: Record<string, boolean>, outletToggles: Record<string, boolean>, key: string): 'ok' | 'NOT_IN_PLAN' | 'OFF_AT_OUTLET'
flagBucket(tenantId: string, flagKey: string): number
flagOn(flag: { key?: string; stage: FlagStageName; killed: boolean }, tenant: { id: string; isBeta: boolean; override: boolean | null }, isInternal: boolean): boolean
const DUNNING = { pastDue: 1, grace: 7, readOnly: 14, suspend: 30 }
dunningStatus(current: SubscriptionStatusName, oldestUnpaidDueAt: Date | null, now: Date, cfg = DUNNING): SubscriptionStatusName
trialStatus(trialEndsAt: Date | null, now: Date): 'TRIAL' | 'READ_ONLY'
modeFor(status: SubscriptionStatusName): 'NORMAL' | 'BANNER' | 'READ_ONLY' | 'SUSPENDED'
periodFor(cycle: BillingCycleName, start: string): { start: string; end: string }
invoiceLines(plan: { name: string; price: Num | null }, addons: { name: string; price: Num; quantity?: number }[], coupon: InvoiceCoupon | null, cycle: BillingCycleName): InvoiceLine[]
invoiceSubtotal(lines: { amount: Decimal }[]): Decimal
proration(oldPrice: Num, newPrice: Num, periodStart: Date | string, periodEnd: Date | string, changeDate: Date | string): { credit: Decimal; charge: Decimal; net: Decimal }
const SAAS_GST_PERCENT = 18
saasTax(subtotal: Num, platformState: string, tenantState: string | null): { cgst: Decimal; sgst: Decimal; igst: Decimal; total: Decimal }
financialYear(date: Date | string): string          // '2026-27'
mrr(subs: { cycle: BillingCycleName; price: Num }[]): Decimal
usagePercent(used: number, limit: number | null): number | null
creditsFor(inputTokens: number, outputTokens: number): number
consentAllows(level: DiagLevelName, fullUntil: Date | null, now: Date, severity: DiagSeverityName, source: DiagSourceName): boolean
fingerprint(source: string, code: string | null | undefined, message: string): string   // 12 hex chars
incidentFor(window: { requests: number; errors: number; failedPayments: number }): 'P1' | null
forecast(history: ForecastDay[], from: Date | string, days = 7): { days: { date: string; net: number; covers: number }[]; topItems: { productId: string; qty: number }[] }
```
(`Num = Decimal | number | string`, `ForecastDay = { date: 'YYYY-MM-DD'; net: number; covers: number; items: Record<string, number> }`.)
Also exported constants: `INCIDENT_MIN_REQUESTS, INCIDENT_ERROR_RATE, INCIDENT_FAILED_PAYMENTS, FORECAST_WEEKS,
FORECAST_TREND_MIN, FORECAST_TREND_MAX, FORECAST_TOP_ITEMS`.

### `backend/src/common/crypto/totp.ts`
```ts
base32Encode(bytes: Uint8Array): string; base32Decode(text: string): Buffer
generateSecret(): string                                  // 20 random bytes, 32 base32 chars
otpauthUrl(email: string, secret: string, issuer: string): string
totpCode(secret: string, now: Date): string               // handy for specs/tests
verifyTotp(secret: string, code: string, now: Date, window = 1): boolean
encryptSecret(secret: string, env = process.env): string  // wraps Phase 10 secret-box encrypt (needs CHANNEL_SECRET_KEY)
decryptSecret(sealed: string, env = process.env): string
```
### `backend/src/common/logging/redact.ts`
```ts
redact(text: string): string            // phone -> ••••7720, card -> [card], e-mail -> [email], JWT -> [token], pin=/password=/otp=/token=/name=/phone= -> =•••, ₹amount -> ₹•••
redactObject<T>(obj: T): T              // deep copy; keys /name|phone|email|card|pin|password|token|otp|address/i masked (phone keeps last 4), other strings go through redact
maskDigits(raw: string): string; const MASK = '•••'; const SENSITIVE_KEY: RegExp
```
Notes: ISO dates, UUIDs and ids like `ORD-20261208-0042` are left alone; digit runs of 10-12 digits are phones, 13-19 cards,
`+` prefixed 8-15 phones; shorter numbers are untouched. Free-text names are only masked in `name=`/`customerName:` pairs.
The key regex follows PLAN literally, so keys such as `mapping`, `shipping`, `inputTokens` are masked too.

## Seed (all idempotent; `update: {}` so platform edits survive)
- Platform: `superadmin@platform.local` / `Platform@123` (SUPER_ADMIN), `support@platform.local` / `Support@123`
  (SUPPORT); TOTP not enrolled.
- Default tenant `default`: Enterprise ACTIVE customPrice 0 (this month), profile Coimbatore / 33, consent STANDARD
  (moved up from ERRORS_ONLY only when untouched, `updatedById` null). Adds a KDS device "Kitchen display 1"
  (lastSeenAt 25 min ago), 5 masked diag events (PRINT/PAYMENT/CLIENT errors, DEVICE/API warnings) and 6 check runs
  (5 ok, `device_heartbeat:<deviceId>` failed) once.
- **Hop House**: slug `hop-house`, outlet `HOP`, admin `hop` / `Hop@12345` (email `hop@demo`), Pune / state 27, Growth
  TRIAL with `trialEndsAt` = now + 9 days, period start today, ERRORS_ONLY consent, `BetaTenant` row.
- Platform-demo tenants (admin password `Demo@12345`): `tap-room` (Pro ACTIVE, user `taproom`), `dosa-corner` (Growth
  PAST_DUE, user `dosacorner`, ISSUED invoice due 3 days ago, number `SAAS/<FY>/DEMO-PAST-DUE`, 2999 + 18 % CGST/SGST),
  `skyline-hospitality` (Enterprise ACTIVE, user `skyline`). One outlet each, default personas, no orders.
- Flags: `qr_ordering.v2` BETA (previous INTERNAL), `printing.retry_v2` ALL.
- The seeded invoice number is deliberately non-numeric so the first real invoice is still `SAAS/2026-27/0001`.

## AI fixture
`backend/test/fixtures/ai/menu-fixture.ts`: `buildMenuWorkbook(): Promise<Buffer>` (sheet `Menu`, header row 1, columns
`Item Name, Category, Rate, Btl Rate, 30ml, 60ml, Veg/Non-Veg, Tax`), `EXPECTED = { new: 172, update: 10, needsInput: 4 }`,
`EXPECTED_ROWS` 186, `EXPECTED_CATEGORIES` 14, `EXPECTED_APPLIED` 182, plus `MENU_ROWS`, `HEADERS`, `SHEET_NAME`,
`UPDATE_NAMES` and `ISSUE_ROWS` (1-based sheet rows 89 duplicate "Espresso Martini", 162 and 163 no price, 187 "N/A").
Spirits (Whisky, Vodka, Rum, Gin, Tequila & Brandy) carry `30ml`/`60ml`/`Btl Rate`; the rest `Rate`. Ten rows are the
seeded products House Whisky, Single Malt 12Y, Premium Lager 650 ml, Classic Mojito, Old Fashioned, House Red Wine, Virgin
Mojito, Cola, Chicken Biryani, Paneer Butter Masala with new prices; no other row reuses a seeded name (including
Chicken Wings, Masala Peanuts, Chocolate Brownie, Paneer Tikka, Coffee, Pizza, Water Bottle). Note the update rows sit in
fixture categories (Whisky, Beer, Cocktails, Wine, Mocktails, Mains) that differ from the seeded ones (Spirits, ...).

## Uncertain / please check in CI
- **Migration vs schema**: DDL is generated from my schema text with Prisma's naming rules (`<table>_<cols>_key|idx`,
  `<fkcol>_fkey`, `ON DELETE RESTRICT|CASCADE ON UPDATE CASCADE`, `TEXT[] DEFAULT ARRAY[...]::TEXT[]`, `DECIMAL(p,s)`,
  `DATE`, `JSONB`, `TIMESTAMP(3)`). The one place I would look first if the drift check fails: the `devices` ALTER
  (column order is irrelevant to drift) and the `@@unique([number])` on `support_tickets` (named `support_tickets_number_key`).
  No Postgres server was available, so the SQL was never executed; the data part uses `ON CONFLICT DO NOTHING`.
- Seed was not compiled; Prisma input types were read from the schema (`SubscriptionUncheckedCreateInput` via scalar
  `planId`, `DiagEventCreateManyInput`, etc.).
- `schema.prisma` field alignment inside the new models is hand-formatted, not `prisma format`ted.

## Requests
- **S-B**: platform user TOTP secrets are sealed with `encryptSecret` (env `CHANNEL_SECRET_KEY`, 503-style handling when
  missing like Phase 10); `PLATFORM_STATE_CODE` is `'33'` in the seed, make it config (`PLATFORM_STATE_CODE`) in the
  billing job. Invoice numbering must ignore the seeded non-numeric `DEMO-PAST-DUE` number. `Plan.priceMonthly` null =
  custom (Enterprise).
- **S-C**: pass `fullUntil = session.endsAt` with level FULL_DIAGNOSTIC to `consentAllows` during a live session; run any
  cross-tenant read inside tenant requests under `TenantContext.runAsSystem`. The entitlement input's `limitDeltas` comes
  from `Addon.limitDeltas` (Json): cast to `Record<string, number> | null`.
- **S-D/E (monitoring)**: emit perf events as WARN (or source DEVICE) so Standard stores them. Use `redactObject` before
  `DiagEvent.context` and `redact` for `message`.
- **S-H (AI)**: use `EXPECTED`/`ISSUE_ROWS` from the fixture; `creditsFor` and `forecast` live in `saas-math`.
- **Planner**: no other file touched outside S-A ownership except `tenant-scope.extension.ts` (TENANT_MODELS, as in
  Phases 9 and 10) and the new `modules/saas/saas-catalog.ts` and `menu-fixture.spec.ts`.
