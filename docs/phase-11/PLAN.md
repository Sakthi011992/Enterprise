# Phase 11 — SaaS platform, monitoring & support, AI assistant: implementation plan

Branch: `phase-11-saas-monitoring-ai` from `main` (Phases 1–10 merged). ERP spec: `docs/ERP_REQUIREMENTS.md`:
- §18 SaaS subscription & feature entitlements;
- §19 AI assistant panel;
- §21 Central logging & live monitoring with consent;
- §22.2 synthetic checks.

**UI source of truth** (`docs/ui-design/project/`):

| Design file | Screen |
|---|---|
| `PlatformSignin.dc.html` | Platform sign-in, 2 steps (email + password → 6-digit authenticator code, "Trust this browser for 12 hours") |
| `PlatformTenants.dc.html` | Tenants list (plan, outlets, MRR, health, status, last active) + detail drawer (plan, billing, overrides, limit override, beta flags, support access level, Suspend, Ask to view as tenant) |
| `PlatformPlans.dc.html` | Plan × feature/limit matrix, price per month, Publish plan changes, version history; feature rollout stages (Internal · Beta · 25 % · All), beta error rate vs normal, auto-rollback threshold, kill switch with reason |
| `PlatformRevenue.dc.html` | MRR, paying tenants, trials (+ conversion), logo churn, outlets live, MRR by month, feature use share, pass-through costs (WhatsApp, AI credits, SMS) vs add-on revenue |
| `Subscription.dc.html` | Tenant **Settings → Subscription & features**: plan cards (monthly/yearly), feature table (included in, needs, status, per-outlet on/off), usage this month (users, screens, WhatsApp, AI credits, storage), limit-reached banner, Buy add-on / Upgrade |
| `Monitoring.dc.html` | Tenant **Monitoring & support**: consent levels (Off · Errors only · Standard · Full diagnostic 24 h · Live support session), masking note, system health tiles, recent issues with actions, automatic checks every 10 min, app version, support access log, "End all support access", "Download my logs", "Raise a ticket with logs" |
| `SupportConsole.dc.html` | Platform **Support**: tenant health list with P1/P3 tickets, tenant panel (plan, app version, access level, Request live session, error rate, failed payments, devices online, sync backlog), live logs (errors & warnings, masked) |
| `SupportSession.dc.html` | Live session (approved by the owner, countdown): ticket, device, actions (Refresh config, Clear print queue, Restart POS app, Verbose logs 1 h, Roll back feature flag for this tenant), "What happened" timeline, resolution, message to customer, end session, close ticket & notify |
| `AIAssistant.dc.html` | AI Assistant (credits x / y, setup checklist, change history): chat with file drops, proposal summary, plan-limit warning, quick actions, column mapping with confidence + "Save mapping for next time", preview (New · Update · Needs input), "Nothing changes until you apply. You can undo the whole import afterwards.", Skip rows with issues, Apply N changes |
| `Flow-superadmin.dc.html`, `Flow-support.dc.html` | The personas' journeys |

**Status: READY TO BUILD.** All decisions are in section 6.

---

## What we are building

### A. SaaS platform (vendor side) — the "Platform console"
- **Platform staff accounts** (Super Admin, Support), separate from venue users:
  - email + password + **TOTP 2FA** (any authenticator app), "trust this browser 12 h";
  - optional IP allowlist;
  - every sign-in logged.
- **Tenants:**
  - list with plan, outlets, MRR, health, subscription status and last active;
  - **New tenant** (name, city, plan, trial or paid, first admin user + first outlet);
  - detail: change plan/cycle, add-ons, **feature overrides** (on/off, pilot until date), **limit overrides**, beta flags, suspend/reactivate;
  - **Ask to view as tenant**: the tenant must approve each time.
- **Plans & features:**
  - the feature catalog;
  - a Starter / Growth / Pro / Enterprise matrix (included · add-on · not included), limits and prices (monthly and yearly);
  - add-ons (signage, AI Assistant credits, WhatsApp pack, screen pack, aggregators);
  - **Publish** creates a new plan version: existing subscriptions keep their version until renewal, and a notice goes out.
- **Feature rollout:** flags with stages Internal → Beta → 25 % → All, a per-flag error-rate watch with **auto-rollback**, and a **kill switch** (reason required; takes effect within 1 minute).
- **SaaS billing (no payment gateway yet; that's the payments phase):**
  - monthly or yearly **SaaS invoices** with 18 % GST from the platform's GSTIN, proration on mid-cycle upgrades, coupons, trials;
  - Super Admin **records payments** (bank/UPI reference);
  - **dunning:** due → past due → grace → read-only → suspended. Data is never deleted.
- **Usage & revenue:** MRR, paying tenants, trials and conversion, churn, outlets live, MRR by month, feature use, pass-through costs vs add-on revenue (WhatsApp messages, AI credits).

### B. Entitlements (tenant side)
- **Every module is a feature.** A request is allowed only when the chain allows it:
  platform release (flag) → tenant plan + add-ons + overrides → **outlet toggle** → persona permission.
  Otherwise **403 `FEATURE_NOT_IN_PLAN`** or **403 `FEATURE_OFF_AT_OUTLET`**.
- **Limits:** users, screens, outlets (checked on create, 403 `LIMIT_REACHED` with the limit), and the monthly WhatsApp messages and AI credits (metered).
- **Subscription status** drives app mode:
  - TRIAL / ACTIVE / PAST_DUE / GRACE → normal, with a banner from PAST_DUE;
  - **READ_ONLY** → no new orders or edits, but open orders can still be settled and closed, the day closed, and data exported;
  - **SUSPENDED** → only sign-in, Subscription, invoices and data export.
- **Settings → Subscription & features** for the tenant Admin: plan cards, features table with outlet toggles, usage meters, upgrade / add-on **requests** (the platform approves; billing follows), SaaS invoices (PDF).
- **The frontend reads an entitlement map:**
  - nav items and routes hide features that aren't in the plan;
  - admins see a **locked** entry with "Upgrade" instead of nothing;
  - a banner shows past due, grace, read-only and suspended.

### C. Monitoring & support
- **Consent:**
  - the tenant Admin sets the diagnostics level: Off · Errors only · Standard · Full diagnostic (24 h, then back to Standard) · Live support session (approved each time);
  - changes are audited and shown in the support access log;
  - "End all support access" revokes everything.
- **Structured logging:**
  - one JSON logger for the API: request id, tenant, outlet, hashed user, feature key, duration, status;
  - **PII redaction at source** (names, phones, emails, card data, tokens, PINs, passwords);
  - stdout JSON lines ready for Loki/Promtail.
- **Diagnostic events** are stored per tenant **only as the consent level allows**:
  - errors always unless Off;
  - performance and device health from Standard;
  - info/debug only in Full diagnostic or a live session.
  They're kept 30 days.
- **Client errors from every Flutter device** (uncaught errors, failed requests, slow frames over 700 ms, app version, device mode) are batched to the API under the same consent rules.
- **System health** per tenant/outlet: POS sync, printers (failed and retried jobs), payments, WhatsApp, screens online, online channel sync, offline queue. Plus **recent issues** with simple actions (restart a device, retry).
- **Automatic checks every 10 minutes:** DB, workers alive, print agent reachable, WhatsApp provider, outbox and sync backlogs, device heartbeats. They're stored with pass/fail and duration and shown to the tenant and support.
- **Tickets:** "Raise a ticket with logs" attaches the last hour of masked events, health and app versions. Support sees them in the console with P1/P2/P3. Replies go back to the tenant as notifications.
- **Support console** (platform): tenant health list, incidents (auto P1 when error rate > 10 % or ≥ 5 failed payments in 15 min), tenant panel with key signals, **live log tail** (polling, masked, only with consent ≥ Standard).
- **Live support session:**
  - support requests → tenant Admin approves (per device or whole tenant, 30 min default) → countdown;
  - actions:
    - Refresh config;
    - Clear print queue;
    - Restart app;
    - Verbose logs 1 h;
    - Roll back a feature flag for this tenant;
    - **view as tenant read-only**;
  - timeline, resolution and customer message;
  - everything audited and visible to the tenant.
- **Alerts:** P1 incidents and failed checks are posted to `ALERT_WEBHOOK_URL` (Slack-compatible JSON) and listed in the console.
- `/metrics` (Prometheus text, token-protected): request counts and latency, error counts, outbox/sync backlogs, AI and WhatsApp call counts.

### D. AI Assistant
- An admin side panel/screen (entitlement `ai_assistant`, permission `ai.use`).
- **Chat with file drops:** Excel, CSV, PDF and photos of menus.
- **Imports through change sets**, never direct writes: menu (categories, items, variants such as 30/60 ml, bottle, pitcher; tax class; food type), staff (users with personas; **invite links**, no passwords imported), inventory items, vendors, a happy-hour price rule from plain words.
- The flow: AI **column mapping** with confidence (+ "save mapping for next time") → normalise → validate against the real DTO rules → **preview** (New · Update · Needs input, with per-row issues) → the admin **applies** (the whole set or skipping rows with issues) → summary → **undo the whole change set**.
- **Plan-aware:** proposals that would exceed limits are flagged ("Your plan allows 15 users, so 3 staff can't be added yet").
- **Setup checklist** (7 steps) and **change history**.
- **Credits:** each AI call costs credits by size; usage is metered against the plan/add-on monthly allowance. 402 `AI_CREDITS_EXHAUSTED`.
- **Safety:**
  - AI proposes only;
  - it runs with the user's permissions and the tenant's entitlements;
  - audit "via AI by {user}";
  - PII masked in prompts where not needed;
  - raw files kept 7 days, then deleted.
- **Insights:**
  - on the dashboard, a daily **AI summary of yesterday** (sales, covers, top movers, voids/discount outliers, stock-outs) in 4–6 plain sentences;
  - a **forecast for the next 7 days** (sales and covers by day, top items to prep). The forecast is statistical (same weekday average of the last 8 weeks with a trend factor), so it works without AI.

**Exit test (pilot gate):**
1. **Platform sign-in:**
   - `superadmin@platform.local` / `Platform@123` → enrol TOTP (QR or secret) → code → "trust 12 h";
   - a wrong code → "That code didn't work…";
   - a support account `support@platform.local` / `Support@123` can't edit plans (403 `PLATFORM_FORBIDDEN`).
2. **Plans & features:**
   - Growth includes Inventory and Walk-in queue; Signage and AI are add-ons;
   - limits 15 users / 5 screens / 1 outlet;
   - change the Growth price → Publish → version 2;
   - existing Growth subscriptions stay on version 1 until renewal.
3. **New tenant** "Hop House", Pune, **Growth**, 14-day trial, admin `hop@demo` → the tenant can sign in.
   - In Hop House:
     - Accounting and HR are hidden in the nav for staff, and admins see them locked with "Upgrade";
     - `GET /accounting/accounts` → 403 `FEATURE_NOT_IN_PLAN`;
     - creating a 16th user → 403 `LIMIT_REACHED` (users 15).
   - The tenant requests **Upgrade to Pro** → the platform approves → Accounting appears without re-login, within 1 minute (entitlement cache).
4. **Outlet toggle:** turn **Walk-in queue** off at Main outlet → `/queue` routes give 403 `FEATURE_OFF_AT_OUTLET` there and the nav item disappears.
5. **Billing:**
   - Hop House converts to paid Growth monthly on the 10th;
   - invoice SAAS/2026-27/0001: plan + AI add-on, GST 18 % → due in 7 days;
   - **upgrade to Pro on the 20th** → a proration invoice for the remaining days (the Growth credit is shown);
   - record payment (UTR) → PAID;
   - a second tenant with an unpaid invoice moves past due (+1 day) → grace banner (+7) → **read-only** (+14):
     - new orders are refused with 402 `SUBSCRIPTION_READ_ONLY`;
     - settling an already-open order works;
   - **suspended** (+30) → only Subscription and exports.
   - The dunning job is driven by a test clock (the job takes `now`).
6. **Feature rollout:**
   - `qr_ordering.v2` at Beta for Hop House only;
   - simulate client errors tagged with the flag above 2 % → **auto-rollback** to Internal + an alert;
   - the kill switch with a reason turns it off for everyone.
7. **Monitoring:**
   - Your Venue sets **Standard** → a printer job failure, a failed payment and a crashing tablet (simulated client error) appear in Recent issues and in the support console within 1 minute;
   - names and phone numbers in messages are masked (`••••7720`);
   - at **Off**, nothing new is stored;
   - automatic checks run (5 pass, 1 fail: a screen heartbeat older than 10 min).
8. **Ticket and live session:**
   - "Raise a ticket with logs" → a P3 ticket in the console with the last hour's events;
   - support requests a **live session** for POS terminal 1 → Priya approves → a 30 min countdown on both sides;
   - support runs **Clear print queue** and **Roll back feature flag** `printing.retry_v2` for this tenant → each appears in the tenant's access log;
   - support closes the ticket with a message → the tenant is notified;
   - the session ends.
9. **AI Assistant:** upload `menu-2026.xlsx` (14 categories; the fixture is in `backend/test/fixtures/ai/`):
   - mapping shows "Item Name → Item name (High)", "Btl Rate → Variant price · bottle (Check)";
   - preview: New 172, Update 10, Needs input 4;
   - **Skip rows with issues** → apply 182 → the menu has them;
   - **Undo** → the menu is back to before.
   - "Happy hour Mon–Thu 5–8 pm 30 % off beer" → a proposed price rule → apply.
   - With the Mock AI provider (no API key) the same flow runs on deterministic mapping.
   - Credits decrease; at 0 → 402.
10. **Insights:** the dashboard shows "Yesterday at a glance" (AI or a template fallback) and a 7-day forecast with top items to prep.

---

## 0. Ground rules (as in Phases 5–10)

1. Edit only the files your workstream owns (section 3); cross-workstream needs go in your report under "Requests".
   Contracts in section 2 are exact.
2. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can`,
   `@CurrentUser()`, `apiError`, `TenantContext`. Mutations run in `repo.transaction`. Use `@Optional()` hooks in a
   `@Global()` module for cross-module calls. Pass `tenantId` explicitly on creates of new tenant models and add
   them to `TENANT_MODELS`. **Platform models (no tenant scope) must NOT be in `TENANT_MODELS`** and are only
   reached from platform routes.
3. **No new npm packages:** CI runs `npm ci` against the committed lockfile, and the sandbox can't reach the
   registry.
   - TOTP: implement RFC 6238 with `node:crypto`.
   - Anthropic: plain `fetch` to `https://api.anthropic.com/v1/messages` (headers `x-api-key`,
     `anthropic-version: 2023-06-01`).
   - Logger: our own JSON logger (`LoggerService`).
   - Metrics: hand-written Prometheus text.
   - xlsx: `exceljs` (already present).
   - PDF/images go to the model as base64 `document`/`image` blocks.
   - Flutter packages already in `pubspec.yaml` only (`file_picker`, `url_launcher`, `hive`, and the QR package
     used by Phase 10).
4. Jobs use the existing `setInterval` worker pattern (reservation jobs, the channel sync worker) and must take an
   injectable clock (`now: () => Date`) so specs drive time.
5. Money: `Decimal`, half-up to 2 dp per line; GST 18 % on SaaS invoices (CGST+SGST when the tenant's state = the
   platform's, else IGST; `gstSplit` from `multi-outlet-math.ts`).
6. Frontend:
   - kit `core/ui/ui.dart`; tokens;
   - repositories: abstract + Http + Mock (`--dart-define=PLATFORM_MOCK=true` / `SAAS_MOCK=true` / `AI_MOCK=true`);
   - ARB prefixes: `plt_` (S-F), `sub_` (S-G), `ai_` (S-H); ta/hi = English copies marked `x-untranslated`;
   - never edit the generated `app_localizations*.dart`.
7. **Frontend traps (these failed CI before):**
   - `AppButton` never shrinks its label;
   - `ListTile` on decorated cards needs `Material(type: transparency)`;
   - wide tables need ~1000 px (cards below);
   - **finders skip off-screen widgets**: give tests a tall surface (e.g. 1400 × 4000) or scroll first;
   - `tester.pump()` after `enterText`;
   - your own committed test helper file with `tapKey`/`pressedOf`;
   - don't mutate const mocks;
   - import riverpod whole;
   - unique key prefixes;
   - `ref.listen` for data loaded elsewhere;
   - never `results?.add(await showX())`;
   - toasts replace each other and can cover bottom bars (pump 5 s);
   - no `const` with string interpolation;
   - a collection-`if` covers one element;
   - cancel timers on dispose and avoid pending timers in tests.
8. **TypeScript traps:**
   - `Promise.resolve([])` is `never[]`;
   - transaction clients are strictly typed (pass `tenantId`, cast to `Prisma.XUncheckedCreateInput`);
   - typed spec helpers (`as unknown as …` for mock call args);
   - **fake repos must mirror real filters**;
   - copy shared fixtures per test;
   - **read a value before an update that may mutate the same object** (fakes update in place);
   - `jest.fn` call tuples need casts.
9. **Git:** each agent works only in its worktree on `phase11/s-<letter>`, commits early and often, never pushes,
   and writes `docs/phase-11/reports/S-<letter>.md`. There's no toolchain in the sandbox: CI is the compiler. Read
   every type you use.

---

## 1. Reuse map

| Need | Reuse | New |
|---|---|---|
| Auth | `JwtService`, guards, `@Public()`, PasswordResetToken (invite links) | platform JWT (`aud: platform`), TOTP |
| Permissions | `@Can`, personas, catalog | `@RequireFeature` (by route map), limit checks, `ai.use`, `support.manage` |
| Devices | `Device.lastSeenAt`, realtime outlet rooms | `support.command` events, client heartbeats with app version |
| Notifications | `Notification` | ticket replies, session approvals, subscription banners |
| Outboxes | queue `queue_messages` (WhatsApp counts), `channel_sync_jobs`, print jobs | health signals |
| Imports | `ProductImportLog`, products, categories, variants, tax classes, users, price rules, inventory items, vendors services | change sets that call those services |
| Reports | `reports.service` dashboard queries | insights |
| PDF | `invoice-pdf.service.ts` | SaaS invoice PDF |

---

## 2. Shared contracts

### 2.1 Data model (S-A) — migration `20261226100000_saas_monitoring_ai`

```prisma
// ---------- Platform ----------
enum PlatformRole { SUPER_ADMIN SUPPORT }
model PlatformUser { id String @id @default(uuid()); email String @unique; name String; passwordHash String; role PlatformRole
  totpSecretEnc String? ; totpEnabled Boolean @default(false); isActive Boolean @default(true); lastLoginAt DateTime?
  createdAt DateTime @default(now()); updatedAt DateTime @updatedAt; @@map("platform_users") }
model PlatformTrustedDevice { id String @id @default(uuid()); platformUserId String; tokenHash String @unique; expiresAt DateTime; userAgent String?; ip String?; createdAt DateTime @default(now()); @@map("platform_trusted_devices") }
model PlatformAuditLog { id String @id @default(uuid()); platformUserId String?; tenantId String?; action String; entity String?; entityId String?; reason String?; metadata Json?; ip String?; createdAt DateTime @default(now())
  @@index([tenantId, createdAt]); @@index([createdAt]); @@map("platform_audit_logs") }

// ---------- Catalog, plans, subscriptions ----------
enum FeatureStatus { BETA GA DEPRECATED }
model Feature { key String @id; name String; module String; description String?; dependsOn String[] @default([]); core Boolean @default(false)  // core = always on
  status FeatureStatus @default(GA); sortOrder Int @default(0); @@map("features") }
enum BillingCycle { MONTHLY YEARLY }
model Plan { id String @id @default(uuid()); key String; version Int; name String; priceMonthly Decimal? @db.Decimal(12,2); priceYearly Decimal? @db.Decimal(12,2)  // null = custom
  isPublic Boolean @default(true); publishedAt DateTime?; publishedById String?; notes String?; createdAt DateTime @default(now())
  features PlanFeature[]; limits PlanLimit[]; @@unique([key, version]); @@map("plans") }
enum PlanFeatureMode { INCLUDED ADDON }
model PlanFeature { planId String; featureKey String; mode PlanFeatureMode @default(INCLUDED); @@id([planId, featureKey]); @@map("plan_features") }
model PlanLimit { planId String; key String /* users|screens|outlets|whatsapp_messages|ai_credits|storage_gb */; value Int? /* null = unlimited */; @@id([planId, key]); @@map("plan_limits") }
model Addon { id String @id @default(uuid()); key String @unique /* signage|ai_assistant|whatsapp_pack|screen_pack|aggregators|campaigns */
  name String; featureKeys String[] @default([]); limitDeltas Json? /* {"screens":5} or {"ai_credits":500} */; priceMonthly Decimal @db.Decimal(12,2); priceYearly Decimal @db.Decimal(12,2); stackable Boolean @default(false); isActive Boolean @default(true); @@map("addons") }
enum SubscriptionStatus { TRIAL ACTIVE PAST_DUE GRACE READ_ONLY SUSPENDED CANCELLED }
model Subscription { id String @id @default(uuid()); tenantId String @unique; planId String; cycle BillingCycle @default(MONTHLY); status SubscriptionStatus @default(TRIAL)
  trialEndsAt DateTime?; currentPeriodStart DateTime @db.Date; currentPeriodEnd DateTime @db.Date; customPrice Decimal? @db.Decimal(12,2)
  couponId String?; couponCyclesLeft Int?; pendingPlanId String?; pendingCycle BillingCycle?  // applied at renewal (downgrades, new plan versions)
  statusChangedAt DateTime @default(now()); cancelledAt DateTime?; createdAt DateTime @default(now()); updatedAt DateTime @updatedAt
  addons SubscriptionAddon[]; @@map("subscriptions") }
model SubscriptionAddon { subscriptionId String; addonId String; quantity Int @default(1); startedAt DateTime @default(now()); @@id([subscriptionId, addonId]); @@map("subscription_addons") }
model TenantFeatureOverride { tenantId String; featureKey String; enabled Boolean; until DateTime?; reason String?; setById String?; createdAt DateTime @default(now()); @@id([tenantId, featureKey]); @@map("tenant_feature_overrides") }
model TenantLimitOverride { tenantId String; key String; value Int?; reason String?; @@id([tenantId, key]); @@map("tenant_limit_overrides") }
model OutletFeatureToggle { outletId String; featureKey String; tenantId String; enabled Boolean; updatedAt DateTime @updatedAt; @@id([outletId, featureKey]); @@map("outlet_feature_toggles") }
model UsageMeter { tenantId String; key String /* whatsapp_messages|ai_credits */; period String /* "2026-12" */; used Int @default(0); @@id([tenantId, key, period]); @@map("usage_meters") }
enum PlanRequestKind { UPGRADE DOWNGRADE ADD_ADDON REMOVE_ADDON CHANGE_CYCLE }
enum PlanRequestStatus { PENDING APPROVED REJECTED CANCELLED }
model PlanChangeRequest { id String @id @default(uuid()); tenantId String; kind PlanRequestKind; planKey String?; addonKey String?; cycle BillingCycle?; note String?; status PlanRequestStatus @default(PENDING)
  requestedById String; decidedById String?; decidedAt DateTime?; decisionNote String?; createdAt DateTime @default(now()); @@index([status]); @@map("plan_change_requests") }
model Coupon { id String @id @default(uuid()); code String @unique; percentOff Decimal? @db.Decimal(5,2); amountOff Decimal? @db.Decimal(12,2); cycles Int @default(1); validUntil DateTime?; isActive Boolean @default(true); @@map("coupons") }
enum SaasInvoiceStatus { DRAFT ISSUED PAID OVERDUE VOID }
model SaasInvoice { id String @id @default(uuid()); tenantId String; number String @unique /* SAAS/2026-27/0001 */; periodStart DateTime @db.Date; periodEnd DateTime @db.Date
  lines Json /* [{ kind: PLAN|ADDON|PRORATION_CREDIT|PRORATION_CHARGE|COUPON, description, amount }] */; subtotal Decimal @db.Decimal(12,2); cgst Decimal @db.Decimal(12,2) @default(0); sgst Decimal @db.Decimal(12,2) @default(0); igst Decimal @db.Decimal(12,2) @default(0); total Decimal @db.Decimal(12,2)
  status SaasInvoiceStatus @default(ISSUED); issuedAt DateTime @default(now()); dueAt DateTime; paidAt DateTime?; paymentRef String?; paymentMethod String?; recordedById String?
  tenantGstin String?; tenantStateCode String?; @@index([tenantId, issuedAt]); @@index([status, dueAt]); @@map("saas_invoices") }
model TenantProfile { tenantId String @id; city String?; stateCode String?; gstin String?; billingEmail String?; billingPhone String?; @@map("tenant_profiles") }

// ---------- Feature flags ----------
enum FlagStage { OFF INTERNAL BETA PERCENT_25 ALL }
model FeatureFlag { key String @id; description String?; stage FlagStage @default(INTERNAL); previousStage FlagStage?; killed Boolean @default(false); killedReason String?
  errorThresholdPct Decimal @db.Decimal(5,2) @default(2); normalErrorPct Decimal? @db.Decimal(5,2); updatedAt DateTime @updatedAt; @@map("feature_flags") }
model TenantFlag { tenantId String; flagKey String; enabled Boolean; reason String?; setById String?; createdAt DateTime @default(now()); @@id([tenantId, flagKey]); @@map("tenant_flags") }
model BetaTenant { tenantId String @id; addedAt DateTime @default(now()); @@map("beta_tenants") }

// ---------- Monitoring & support ----------
enum DiagLevel { OFF ERRORS_ONLY STANDARD FULL_DIAGNOSTIC }
model DiagnosticsConsent { tenantId String @id; level DiagLevel @default(ERRORS_ONLY); fullUntil DateTime?; updatedById String?; updatedAt DateTime @updatedAt; @@map("diagnostics_consents") }
enum DiagSeverity { DEBUG INFO WARN ERROR }
enum DiagSource { API CLIENT DEVICE PRINT PAYMENT WHATSAPP CHANNEL CHECK }
model DiagEvent { id String @id @default(uuid()); tenantId String; outletId String?; deviceId String?; source DiagSource; severity DiagSeverity; code String?; message String /* masked */
  featureKey String?; flagKeys String[] @default([]); requestId String?; traceId String?; appVersion String?; durationMs Int?; context Json? /* masked */; fingerprint String?; count Int @default(1)
  status String @default("OPEN") /* OPEN|AUTO_FIXED|SENT_TO_SUPPORT|RESOLVED */; createdAt DateTime @default(now()); lastSeenAt DateTime @default(now())
  @@index([tenantId, createdAt]); @@index([tenantId, fingerprint]); @@index([createdAt]); @@map("diag_events") }
model HealthCheckRun { id String @id @default(uuid()); tenantId String?; outletId String?; check String /* db|workers|print_agent|whatsapp|outbox_backlog|sync_backlog|device_heartbeat:<deviceId> */
  ok Boolean; durationMs Int; detail String?; createdAt DateTime @default(now()); @@index([tenantId, createdAt]); @@map("health_check_runs") }
enum TicketPriority { P1 P2 P3 }
enum TicketStatus { OPEN IN_PROGRESS WAITING_CUSTOMER RESOLVED CLOSED }
model SupportTicket { id String @id @default(uuid()); tenantId String; number Int /* #4821, global sequence */; outletId String?; deviceId String?; subject String; description String?; priority TicketPriority @default(P3)
  status TicketStatus @default(OPEN); source String @default("TENANT") /* TENANT|AUTO_INCIDENT|PLATFORM */; attachments Json? /* masked events snapshot, health, versions */
  createdById String?; assignedToId String? /* PlatformUser */; resolution String?; customerMessage String?; createdAt DateTime @default(now()); updatedAt DateTime @updatedAt; closedAt DateTime?
  @@unique([number]); @@index([tenantId, status]); @@index([status, priority]); @@map("support_tickets") }
model SupportTicketNote { id String @id @default(uuid()); ticketId String; authorKind String /* TENANT|PLATFORM|SYSTEM */; authorId String?; body String; createdAt DateTime @default(now()); @@index([ticketId]); @@map("support_ticket_notes") }
enum SupportSessionStatus { REQUESTED APPROVED DECLINED ACTIVE ENDED EXPIRED }
model SupportSession { id String @id @default(uuid()); tenantId String; ticketId String?; deviceId String?; requestedById String /* PlatformUser */; reason String
  scope String[] @default(["LOGS"]) /* LOGS|ACTIONS|VIEW_AS */; minutes Int @default(30); status SupportSessionStatus @default(REQUESTED); approvedById String?; approvedAt DateTime?; endsAt DateTime?; endedAt DateTime?; endedBy String?
  createdAt DateTime @default(now()); @@index([tenantId, status]); @@map("support_sessions") }
model SupportAction { id String @id @default(uuid()); sessionId String; tenantId String; action String /* REFRESH_CONFIG|CLEAR_PRINT_QUEUE|RESTART_APP|VERBOSE_LOGS|ROLLBACK_FLAG|VIEW_AS */; target String?; result String?; platformUserId String; createdAt DateTime @default(now()); @@index([tenantId, createdAt]); @@map("support_actions") }
model PlatformAlert { id String @id @default(uuid()); tenantId String?; kind String /* INCIDENT|CHECK_FAILED|FLAG_ROLLBACK|DUNNING */; severity TicketPriority; title String; detail String?; acknowledgedAt DateTime?; sentAt DateTime?; createdAt DateTime @default(now()); @@index([createdAt]); @@map("platform_alerts") }

// ---------- AI ----------
enum AiMessageRole { USER ASSISTANT TOOL }
model AiSession { id String @id @default(uuid()); tenantId String; outletId String?; userId String; title String?; createdAt DateTime @default(now()); updatedAt DateTime @updatedAt; @@index([tenantId, userId]); @@map("ai_sessions") }
model AiMessage { id String @id @default(uuid()); sessionId String; role AiMessageRole; content String; attachments Json? /* [{fileId,name,kind,size}] */; changeSetId String?; credits Int @default(0); createdAt DateTime @default(now()); @@index([sessionId, createdAt]); @@map("ai_messages") }
model AiFile { id String @id @default(uuid()); tenantId String; userId String; name String; mime String; size Int; storageKey String; sheets Json? /* parsed preview: [{name, headers, rows (first 50), rowCount}] */; expiresAt DateTime; createdAt DateTime @default(now()); @@map("ai_files") }
enum ChangeSetKind { MENU STAFF INVENTORY_ITEMS VENDORS PRICE_RULE TRANSLATIONS }
enum ChangeSetStatus { DRAFT APPLIED PARTIALLY_APPLIED UNDONE DISCARDED }
model ChangeSet { id String @id @default(uuid()); tenantId String; outletId String?; sessionId String?; kind ChangeSetKind; title String; status ChangeSetStatus @default(DRAFT); summary Json? /* {new, update, needsInput} */
  createdById String; appliedById String?; appliedAt DateTime?; undoneById String?; undoneAt DateTime?; createdAt DateTime @default(now()); items ChangeSetItem[]; @@index([tenantId, createdAt]); @@map("change_sets") }
enum ChangeItemAction { CREATE UPDATE SKIP }
enum ChangeItemState { READY NEEDS_INPUT APPLIED SKIPPED FAILED UNDONE }
model ChangeSetItem { id String @id @default(uuid()); changeSetId String; row Int?; entity String /* product|category|variant|user|stockItem|vendor|priceRule|translation */; action ChangeItemAction; targetId String?
  data Json /* proposed DTO */; before Json? /* snapshot for undo */; issues String[] @default([]) /* codes: PRICE_MISSING|DUPLICATE|UNKNOWN_CATEGORY|NOT_A_NUMBER|OVER_LIMIT|... */
  state ChangeItemState @default(READY); createdId String?; error String?; @@index([changeSetId]); @@map("change_set_items") }
model ColumnMappingProfile { id String @id @default(uuid()); tenantId String; kind ChangeSetKind; name String; headerSignature String; mapping Json; createdAt DateTime @default(now()); @@unique([tenantId, kind, headerSignature]); @@map("column_mapping_profiles") }
model AiInsight { id String @id @default(uuid()); tenantId String; outletId String; date DateTime @db.Date; kind String /* DAILY_SUMMARY */; text String; facts Json; byAi Boolean; createdAt DateTime @default(now()); @@unique([outletId, date, kind]); @@map("ai_insights") }
```

(The field lists above are written compactly. In `schema.prisma` use the normal one-field-per-line style and
choose FKs sensibly, e.g. cascade from `ChangeSet` to items and from `SupportTicket` to notes.)

- `JournalSource` needs nothing new.
- `Notification.type` gains the values "subscription", "support" and "ai" (it's a string).
- `Device` gains `appVersion String?`, `mode String?` and `lastErrorAt DateTime?`.

**Migration data for existing tenants:**
- every tenant gets a `Subscription` on **Enterprise v1**, ACTIVE, with `customPrice` 0 and the current period =
  this month (D-3);
- a `DiagnosticsConsent` at ERRORS_ONLY;
- a `TenantProfile` with `stateCode` 33.

### 2.2 Feature catalog and default plans (S-A seed, also in the migration)

| Feature key | Name | Starter | Growth | Pro | Enterprise |
|---|---|---|---|---|---|
| `pos` (core) | POS, tables, bar tabs, happy hours | ✔ | ✔ | ✔ | ✔ |
| `kds` | Kitchen & bar display | ✔ | ✔ | ✔ | ✔ |
| `qr_ordering` | QR ordering & guest requests | ✔ | ✔ | ✔ | ✔ |
| `inventory` | Inventory & liquor variance (incl. recipes, counts, wastage) | — | ✔ | ✔ | ✔ |
| `procurement` | Vendors, POs, GRNs | — | ✔ | ✔ | ✔ |
| `queue` | Walk-in queue + WhatsApp | — | ✔ | ✔ | ✔ |
| `online_ordering` | Own online ordering page | — | ✔ | ✔ | ✔ |
| `aggregators` | Swiggy/Zomato | — | add-on | add-on | ✔ |
| `signage` | Digital signage + Display Control (future phase; flag only) | — | add-on | ✔ | ✔ |
| `campaigns` | Brand campaigns (future) | — | — | add-on | ✔ |
| `crm` | CRM & loyalty | — | — | ✔ | ✔ |
| `reservations` | Reservations & events | — | — | ✔ | ✔ |
| `accounting` | Accounting | — | — | ✔ | ✔ |
| `hr` | Staff & HR | — | — | ✔ | ✔ |
| `multi_outlet` | Head office, central kitchen, franchise, outlet prices | — | — | ✔ | ✔ |
| `ai_assistant` | AI Assistant & insights | — | add-on | ✔ | ✔ |

| Limit | Starter | Growth | Pro | Enterprise |
|---|---|---|---|---|
| `users` | 5 | 15 | 50 | ∞ |
| `screens` | 2 | 5 | 20 | ∞ |
| `outlets` | 1 | 1 | 3 | ∞ |
| `whatsapp_messages` (per month) | 0 | 5,000 | 20,000 | ∞ |
| `ai_credits` (per month) | 0 | 0 | 500 | ∞ |
| `storage_gb` | 2 | 10 | 50 | ∞ |
| Price / month (₹, excl. GST, editable) | 1,499 | 2,999 | 5,999 | custom |
| Price / year | 14,990 | 29,990 | 59,990 | custom |

Add-ons (₹ per month / per year), all editable:
- `signage` (feature signage) 499 / 4,990;
- `ai_assistant` (feature ai_assistant + `ai_credits` 500) 799 / 7,990;
- `whatsapp_pack` (+5,000 messages, stackable) 999 / 9,990;
- `screen_pack` (+5 screens, stackable) 499 / 4,990;
- `aggregators` 999 / 9,990;
- `campaigns` 1,499 / 14,990.

Dependencies:
- `aggregators` → `online_ordering`? No: aggregators don't need it, so leave them independent.
- `procurement` → `inventory`;
- `multi_outlet` → `inventory`;
- `online_ordering` → `qr_ordering`.

### 2.3 Pure logic (S-A) — `modules/saas/saas-math.ts`, `common/crypto/totp.ts`, `common/logging/redact.ts`, 100 % spec coverage

```ts
// entitlements
type EntitlementInput = { plan: { features: {key, mode}[], limits: {key, value|null}[] }, addons: { featureKeys, limitDeltas, quantity }[],
  overrides: { featureKey, enabled, until|null }[], limitOverrides: { key, value|null }[], catalog: { key, core, dependsOn }[], now: Date };
resolveEntitlements(i): { features: Record<string, boolean>; limits: Record<string, number|null> }   // core always on; ADDON mode = off unless an addon grants it; override wins until `until`; dependency missing ⇒ off
outletAllowed(features, outletToggles: Record<string, boolean>, key): 'ok'|'NOT_IN_PLAN'|'OFF_AT_OUTLET'
flagOn(flag: {stage, killed}, tenant: { id, isBeta, override: boolean|null }, isInternal: boolean): boolean  // PERCENT_25 = stable hash(tenantId+flagKey) % 100 < 25
// subscription lifecycle (days after the earliest unpaid invoice's dueAt; configurable, defaults)
DUNNING = { pastDue: 1, grace: 7, readOnly: 14, suspend: 30 }
dunningStatus(current: SubscriptionStatus, oldestUnpaidDueAt: Date|null, now): SubscriptionStatus   // never downgrades CANCELLED; paid → ACTIVE
trialStatus(trialEndsAt, now): 'TRIAL'|'READ_ONLY'
modeFor(status): 'NORMAL'|'BANNER'|'READ_ONLY'|'SUSPENDED'
// billing
periodFor(cycle, start: 'YYYY-MM-DD'): { start, end }                // monthly: same day next month − 1; yearly: +1 y − 1
invoiceLines(plan price, addons, coupon, cycle): Line[]
proration(oldPrice, newPrice, periodStart, periodEnd, changeDate): { credit, charge, net }   // by days remaining incl. change day, half-up
saasTax(subtotal, platformState, tenantState|null): { cgst, sgst, igst, total }   // 18 %
financialYear(date): '2026-27'
mrr(subs: { cycle, price }[]): Decimal                                 // yearly / 12
// usage
usagePercent(used, limit|null): number|null
creditsFor(inputTokens, outputTokens): number                         // 1 credit per 2,000 input tokens + 1 per 500 output tokens, min 1
// monitoring
consentAllows(level, fullUntil, now, severity, source): boolean        // OFF: nothing; ERRORS_ONLY: ERROR; STANDARD: ERROR+WARN + perf/device/check; FULL (until): all
fingerprint(source, code, message): string                            // digits/ids stripped, sha1 short
incidentFor(window: { requests, errors, failedPayments }): 'P1'|null  // errors/requests > 10 % (min 20 requests) or failedPayments ≥ 5
// forecast
forecast(history: { date, net, covers, items: Record<productId, qty> }[], from: Date, days: 7): { date, net, covers }[] & topItems   // same-weekday mean of last 8 weeks × trend (last 4 vs previous 4, clamped 0.8–1.2)
```

- **`totp.ts`:** `generateSecret()` (20 random bytes → base32), `otpauthUrl(email, secret, issuer)`,
  `verifyTotp(secret, code, now, window = 1)` (SHA-1, 30 s, 6 digits; RFC 6238 test vectors in the spec).
- **`redact.ts`:** `redact(text)` masks phones (keeps the last 4 as `••••7720`), emails, card-like digit runs
  (13–19), JWT-like tokens, `pin=…`/`password=…` and amounts after `₹` (`₹•••`). `redactObject(obj)` masks values
  of keys matching /name|phone|email|card|pin|password|token|otp|address/i.

### 2.4 Platform backend (S-B) — `modules/platform/**`, routes under `/platform/**`

**Auth:**
- `POST /platform/auth/login` `{ email, password }` → `{ step: 'TOTP_REQUIRED'|'TOTP_ENROL', challenge, enrol?: { secret, otpauthUrl } }`.
  If a valid `trustToken` (header `X-Platform-Trust`) matches → it returns tokens directly `{ step: 'DONE', accessToken, refreshToken, user }`.
- `POST /platform/auth/verify` `{ challenge, code, trustBrowser?: boolean }` → `{ accessToken, refreshToken, user, trustToken? }`.
  `TOTP_INVALID` (401); 5 failures → 15 min lockout `TOO_MANY_ATTEMPTS`.
- `POST /platform/auth/refresh`, `POST /platform/auth/logout`, `GET /platform/me`.
- Tokens: `aud: 'platform'`, `role`.
  - `PlatformAuthGuard` on all `/platform/**` except auth.
  - **The tenant JWT guard must reject `aud: platform` tokens and the platform guard must reject tenant tokens.**
  - `@PlatformRole('SUPER_ADMIN')` else 403 `PLATFORM_FORBIDDEN`.
- IP allowlist `PLATFORM_ALLOWED_IPS` (comma CIDRs/IPs; empty = any) → 403 `IP_NOT_ALLOWED`.
- Every sign-in and failure goes to `PlatformAuditLog`.
- `POST /platform/users` (SUPER_ADMIN) creates staff; `POST /platform/users/:id/reset-2fa` (SUPER_ADMIN, not self).

**Tenants:**
- `GET /platform/tenants?plan=&status=&q=` →
  `{ data: [{ id, name, slug, city, plan: { key, name, version }, addons: string[], outlets, mrr, health: 'OK'|'ISSUES'|'INCIDENT', healthText, status, trialDaysLeft, lastActiveAt }], totals: { count } }`.
- `GET /platform/tenants/:id` → summary + subscription, overrides, limit overrides, flags, consent level,
  invoices (last 12), usage this month.
- `POST /platform/tenants` `{ name, city, stateCode, gstin?, planKey, cycle, trialDays (0 = paid now), admin: { name, username, email?, phone? }, outlet: { name, code, timezone } }`
  → creates the tenant, outlet, default personas (reuse the existing tenant bootstrap/seed helpers), the admin
  user with an **invite link** (PasswordResetToken, 72 h), subscription, consent and profile →
  `{ tenantId, inviteUrl }`.
- `PATCH /platform/tenants/:id/subscription` `{ planKey?, cycle?, customPrice?, addons?: [{ key, quantity }], effective: 'NOW'|'RENEWAL', couponCode? }`
  → now: proration invoice for upgrades; downgrades always at renewal (`pendingPlanId`).
- `PUT /platform/tenants/:id/overrides` `{ features: [{ featureKey, enabled, until?, reason }], limits: [{ key, value, reason }] }`.
- `PUT /platform/tenants/:id/flags` `{ flags: [{ flagKey, enabled|null }], beta: boolean }`.
- `POST /platform/tenants/:id/suspend` `{ reason }` / `reactivate` (manual status, audited).
- `GET /platform/plan-requests?status=PENDING` and `POST /platform/plan-requests/:id/decide` `{ approve, note }`
  → applies like the subscription PATCH (upgrade now with proration; downgrade at renewal).

**Plans & features:**
- `GET /platform/catalog` → `{ features, plans: [latest version of each key with features, limits, prices], addons }`.
- `PUT /platform/plans/:key/draft` `{ name, priceMonthly, priceYearly, features: [{ key, mode }], limits: [{ key, value }], notes }`
  → saves the draft (an unpublished row, `publishedAt` null).
- `POST /platform/plans/:key/publish` → publishedAt; a new `version`. Existing subscriptions on older versions get
  `pendingPlanId` = new version (applied at renewal), and every affected tenant gets a notification (30-day notice
  text).
- `GET /platform/plans/:key/versions`.
- Add-ons: `PUT /platform/addons/:key`. Coupons: `GET/POST /platform/coupons`.

**Flags:**
- `GET /platform/flags` → `[{ key, description, stage, killed, errorThresholdPct, beta: { errorPct, normalPct, events24h } }]`.
- `POST /platform/flags/:key/stage` `{ stage }`; `POST /platform/flags/:key/kill` `{ reason }` (required) /
  `unkill`.
- **Auto-rollback job** (every 5 min): for flags at BETA or PERCENT_25, if the error % of requests/client events
  tagged with the flag in the last hour > `errorThresholdPct` (min 50 events) → stage = `previousStage` (or
  INTERNAL) + a `FLAG_ROLLBACK` alert.

**Billing:**
- `GET /platform/invoices?status=&tenantId=`; `GET /platform/invoices/:id/pdf`;
  `POST /platform/invoices/:id/payment` `{ paidAt, method: 'BANK'|'UPI'|'CHEQUE'|'OTHER', reference }` → PAID; the
  subscription recomputes → ACTIVE.
- `POST /platform/invoices/:id/void` `{ reason }`.
- **Billing job** (hourly, clock-injectable):
  - renewals at `currentPeriodEnd + 1` (apply pending plan, coupon cycles) → issue the invoice (number
    `SAAS/<FY>/<seq 4>`, due in 7 days; Enterprise with customPrice 0 issues nothing);
  - trial end → READ_ONLY unless a paid plan was set;
  - `dunningStatus` each tenant → status + notifications/banners + a `DUNNING` alert at READ_ONLY and SUSPENDED.
- Platform identity from env:
  - `PLATFORM_LEGAL_NAME`
  - `PLATFORM_GSTIN`
  - `PLATFORM_STATE_CODE` (default 33)
  - `PLATFORM_ADDRESS`

**Revenue:** `GET /platform/metrics/revenue?months=12` →
`{ mrr, mrrChangePct, paying, payingDelta, trials, trialConversionPct, churnPct, churnedThisMonth, outletsLive, outletsPerTenant, mrrByMonth: [{ month, mrr }], featureUse: [{ key, name, sharePct }], passThrough: [{ service: 'WHATSAPP'|'AI'|'SMS', volume, cost, billed, margin }] }`.
Pass-through costs come from env unit costs (`COST_PER_WHATSAPP`, `COST_PER_AI_CREDIT`) and add-on revenue.

### 2.5 Entitlements in the tenant app (S-C) — `modules/entitlements/**`, `modules/subscription/**`

- **`FEATURE_ROUTES`** (one file, `entitlements/feature-routes.ts`): an ordered list of `{ prefix, feature }`
  covering every controller path that belongs to a non-core feature.
  - S-C must read every controller in `backend/src/modules` and list each of its route prefixes, or list it in
    `CORE_ROUTES`.
  - A spec asserts both lists cover every `@Controller('…')` path string in the codebase. Read them with `fs`
    in the spec, by regex over `src/modules/**/*.controller.ts`.
- **`EntitlementGuard`** (global `APP_GUARD`, after auth):
  - skips `@Public()`, platform routes, auth, subscription, support/monitoring, health and metrics;
  - resolves the route's feature: not allowed → 403 `FEATURE_NOT_IN_PLAN` `{ feature }` or
    `FEATURE_OFF_AT_OUTLET`;
  - then the **mode**: READ_ONLY refuses non-GET with 402 `SUBSCRIPTION_READ_ONLY`, except
    `READ_ONLY_ALLOWED` (payments on existing orders, order close, day close, exports, logout, subscription,
    support);
  - SUSPENDED refuses everything but `SUSPENDED_ALLOWED` (auth, subscription, invoices, exports) with 402
    `SUBSCRIPTION_SUSPENDED`.
  - Public endpoints of a feature (`/public/order/**`, `/public/reservations/**`, guest QR) refuse with 404 when
    the feature is off. That's a separate check in the same guard by prefix.
- **`EntitlementService`:** `forTenant(tenantId)` cached 60 s in memory, `invalidate(tenantId)` (called by platform
  changes and outlet toggles), `check(tenantId, outletId, featureKey)`, `limit(tenantId, key)`.
- **`LimitService.assertCanAdd(tenantId, key)`:** users (active users), screens (active devices of display/kiosk
  types), outlets (active) → 403 `LIMIT_REACHED` `{ key, limit, used }`.
  - Called from users create, devices pair/create, and outlets create (S-C adds one line in each service).
- **`meter(tenantId, key, n)`:**
  - `whatsapp_messages` — called when a queue message is sent: S-C adds a line in the queue-messaging sender;
    over the limit → the message fails with `LIMIT_REACHED`.
  - `ai_credits` — called by S-E.
- **`GET /entitlements`** (any signed-in user) →
  `{ status, mode, banner: { kind, text, dueAt }|null, features: { [key]: { allowed, reason: null|'NOT_IN_PLAN'|'OFF_AT_OUTLET', inPlan: 'INCLUDED'|'ADDON'|'NONE', upgradeTo: 'growth'|'pro'|'enterprise'|null } }, limits: { [key]: { limit, used } }, flags: { [flagKey]: boolean } }`
  for the current outlet.
- **Subscription** (`subscription.view` VIEW / EDIT, admin persona):
  - `GET /subscription` → `{ plan: { key, name, version, cycle, price, renewsOn, status, trialEndsAt }, plans: [public plans with prices and limits], features: [{ key, name, includedIn, needs: string[], status: 'INCLUDED'|'ADDON_ACTIVE'|'NOT_IN_PLAN'|'OVERRIDE', outletEnabled }], usage: [{ key, used, limit }], addons: [{ key, name, active, quantity, price }], pendingRequests }`;
  - `PUT /subscription/outlet-features` `{ outletId, featureKey, enabled }` (only features in plan; dependency check
    `FEATURE_DEPENDENCY` with dependents);
  - `POST /subscription/requests` `{ kind, planKey?, addonKey?, cycle?, note? }` → PlanChangeRequest + a platform
    alert;
  - `GET /subscription/invoices`; `GET /subscription/invoices/:id/pdf`;
  - `GET /subscription/export` (async: a zip of CSVs of the main tables; allowed even when suspended).

### 2.6 Monitoring & support backend (S-D) — `common/logging/**`, `modules/diagnostics/**`, `modules/support/**`, `/metrics`

- **`JsonLogger`** implements Nest `LoggerService`; `main.ts` uses it (`app.useLogger`).
  - A request middleware adds `requestId` (header `X-Request-Id` or new), times the request, and logs one line per
    request: `{ level, time, msg, requestId, tenantId, outletId, userHash, method, route, status, durationMs, feature }`,
    with `redactObject` applied.
- **`DiagnosticsService.record(event)`:** checks `consentAllows`, masks, fingerprints, and **upserts by
  `(tenantId, fingerprint)` within 1 h** (count++).
  - Sources wired with one line each:
    - an exception filter (5xx → ERROR API);
    - the print job failure path (PRINT);
    - payment failures (PAYMENT);
    - WhatsApp send failures (WHATSAPP);
    - channel sync FAILED (CHANNEL);
    - health check failures (CHECK).
- **Client events:** `POST /diagnostics/client-events` `{ deviceId?, appVersion, mode, events: [{ severity, code, message, context, at, flagKeys }] }`
  (max 50 per call, rate-limited) → records under consent. A heartbeat updates `Device.lastSeenAt/appVersion/mode`.
- **Consent:**
  - `GET /diagnostics/consent` → `{ level, fullUntil, liveSessionsAllowed: true }`;
  - `PUT /diagnostics/consent` `{ level }` (`support.manage` EDIT; FULL sets `fullUntil` = now + 24 h, and a job
    resets it to STANDARD) → audited;
  - `POST /diagnostics/consent/end-all-access` → ends active sessions and sets ERRORS_ONLY.
- **Health:**
  - `GET /diagnostics/health?outletId=` → `{ overall: 'OK'|'WARN'|'DOWN', tiles: [{ key: 'pos_sync'|'printers'|'payments'|'whatsapp'|'screens'|'offline_queue'|'online_channels', status, text }], appVersion }`;
  - `GET /diagnostics/issues?outletId=&deviceId=` → recent events grouped by fingerprint
    `{ data: [{ id, time, device, issue, count, status, actions: ('RESTART_DEVICE'|'RETRY')[] }] }`;
  - `GET /diagnostics/checks` → the latest run per check with history (24 h).
- **Health check job** (every 10 min, per tenant/outlet):
  - DB ping;
  - workers alive (each worker writes a heartbeat timestamp; >2 intervals stale = fail);
  - print agent reachable (last poll < 2 min);
  - WhatsApp provider configured and the last send OK;
  - outbox backlog (queue messages pending > 5 min);
  - channel sync backlog;
  - device heartbeats (> 10 min = fail).
  Results go to `HealthCheckRun`; failures create DiagEvents (CHECK) and PlatformAlerts.
- **Tickets (tenant):**
  - `POST /support/tickets` `{ subject, description, outletId?, deviceId? }` → attaches the snapshot (last 1 h of
    events, health, device versions) and P3 → number;
  - `GET /support/tickets`, `GET /support/tickets/:id` (with notes), `POST /support/tickets/:id/notes`.
- **Sessions (tenant):**
  - `GET /support/sessions?status=` and `POST /support/sessions/:id/decide` `{ approve, minutes?: 15|30|60 }`
    (`support.manage` EDIT);
  - `POST /support/sessions/:id/end`;
  - `GET /support/access-log` → consent changes, sessions, actions and platform views of the tenant (merged,
    newest first).
- **Platform side** (under `/platform/support/**`, PlatformAuthGuard):
  - `GET /platform/support/overview` → tenant health list with open tickets and incidents;
  - `GET /platform/support/tenants/:id` → panel: plan, app versions, access level, error rate 1 h, failed payments
    1 h, devices online/total, sync backlog;
  - `GET /platform/support/tenants/:id/logs?after=&severity=&deviceId=` → masked events (allowed only when
    consent ≥ STANDARD or an ACTIVE session with LOGS) else 403 `CONSENT_REQUIRED`;
  - tickets list/detail/note/assign/priority/status/close
    (`POST /platform/support/tickets/:id/close` `{ resolution, customerMessage }` → tenant notification);
  - `POST /platform/support/sessions` `{ tenantId, ticketId?, deviceId?, reason, scope, minutes }` → REQUESTED
    (+ a tenant notification to `support.manage` holders);
  - `POST /platform/support/sessions/:id/actions` `{ action, target? }` (ACTIVE only, scope ACTIONS) → emits
    realtime `support.command` `{ sessionId, action, deviceId, target }` to the outlet. `ROLLBACK_FLAG` sets
    `TenantFlag(enabled false)`; `VERBOSE_LOGS` sets a 1 h tenant FULL window. Each is recorded as a
    `SupportAction`;
  - `POST /platform/support/sessions/:id/view-as` (scope VIEW_AS) → a tenant access token with a read-only
    impersonation claim (`imp: platformUserId`, all permissions at VIEW, 30 min or until the session ends). The
    tenant guard refuses non-GET for `imp` tokens except nothing; it's audited.
- **Incidents:** a job every minute evaluates `incidentFor` per tenant over 15 min → an auto P1 ticket (one open
  at a time) + an alert.
- **Alert dispatch:** POST to `ALERT_WEBHOOK_URL` `{ text }` when set (logged otherwise), with retries 3×.
- **`/metrics`:** `GET /metrics` with `Authorization: Bearer <METRICS_TOKEN>`, Prometheus text:
  - `http_requests_total{route,status}`
  - `http_request_duration_ms_bucket`
  - `diag_events_total{severity}`
  - `queue_outbox_pending`
  - `channel_sync_pending`
  - `ai_calls_total`
  - `whatsapp_sent_total`
- **Retention job** daily: diag events older than 30 days, check runs older than 14 days, AI files older than 7 days
  (with their stored files).

### 2.7 AI backend (S-E) — `modules/ai/**`

- **Provider:** `AiProvider { complete(req: { system, messages, tools?, maxTokens }): Promise<{ content, toolCalls, usage: { input, output } }> }`.
  - `AnthropicProvider`: fetch, model `AI_MODEL` (default `claude-sonnet-5-5`), key `ANTHROPIC_API_KEY`, timeout
    60 s, 1 retry on 429/5xx.
  - `MockAiProvider` (when there's no key, or `AI_PROVIDER=mock`): deterministic column mapping by header
    synonyms, template summaries, and NL rules by regex for the happy-hour pattern.
  - No key and not mock → 503 `AI_NOT_CONFIGURED`.
- **Credits:** every provider call meters `ai_credits` with `creditsFor(usage)`; before each call
  `remaining ≥ 1` → else 402 `AI_CREDITS_EXHAUSTED`. The mock costs 1 credit per call.
- **Sessions:**
  - `GET /ai/sessions`, `POST /ai/sessions`, `GET /ai/sessions/:id` (messages);
  - `POST /ai/sessions/:id/messages` `{ text, fileIds? }` → `{ messages: [new user msg, assistant msg], changeSets: ChangeSetSummary[] }`.
  - The assistant uses tools that map to proposals: `propose_menu_import(fileId, sheet, mapping)`,
    `propose_staff_import(...)`, `propose_inventory_items(...)`, `propose_vendors(...)`,
    `propose_price_rule({ name, percentOff, categoryNames|productNames, days, from, to, outletScope })`,
    `propose_translations(locale, keys)`.
  - The system prompt states the tenant's plan limits and the user's permissions. Output is validated against the
    DTOs; the model never writes.
- **Files:** `POST /ai/files` (multipart, ≤ 10 MB; xlsx/csv/pdf/png/jpg/webp) → parse xlsx/csv into `sheets`
  (headers + first 50 rows + rowCount); PDFs/images are stored for the model → `{ id, name, kind, sheets }`.
  Storage uses the existing uploads storage.
- **Mapping:**
  - `POST /ai/mappings/suggest` `{ fileId, sheet, kind }` →
    `{ columns: [{ header, target: string|null, confidence: 'HIGH'|'CHECK'|'LOW', sample }], profileId: string|null }`.
    A saved profile with the same header signature wins (all HIGH).
  - `POST /ai/mappings/profiles` `{ kind, name, headers, mapping }`.
  - Targets for MENU:
    - `item_name`
    - `category`
    - `price`
    - `variant_price:<label>` (`30 ml` | `60 ml` | `bottle` | `pitcher` | free label)
    - `tax_class`
    - `food_type`
    - `description`
    - `sku`
    - `ignore`
  - STAFF: `name`, `username`, `phone`, `email`, `persona`, `outlet`, `ignore`.
  - Similar target lists for inventory items and vendors.
- **Change sets:**
  - `POST /ai/change-sets/build` `{ kind, fileId, sheet, mapping }` → builds items with `action` (CREATE vs
    UPDATE by name/sku match), `issues` (`PRICE_MISSING`, `DUPLICATE`, `UNKNOWN_CATEGORY` (a category is created
    only if the admin ticks "create missing categories" → the issue clears), `NOT_A_NUMBER`, `UNKNOWN_TAX_CLASS`,
    `UNKNOWN_PERSONA`, `OVER_LIMIT`), and `state` READY / NEEDS_INPUT → the ChangeSet.
  - `GET /ai/change-sets?kind=` (history); `GET /ai/change-sets/:id?filter=needs_input|all&page=` →
    `{ summary: { new, update, needsInput }, items }`.
  - `PATCH /ai/change-sets/:id/items/:itemId` `{ data?, action? }` → revalidates.
  - `POST /ai/change-sets/:id/apply` `{ skipIssues: boolean }`:
    - applies READY items through the **existing services** (products/categories/variants/tax, users
      (`inviteOnly`: random password + invite link), stock items, vendors, price rules), as the user, in batches of
      50 per transaction;
    - records `before` and `createdId`; `APPLIED` or `PARTIALLY_APPLIED`; audits "via AI by {user}";
    - `OVER_LIMIT` items never apply;
    - returns the summary + invite links for staff.
  - `POST /ai/change-sets/:id/undo` (within 30 days, only if nothing it created was changed since: products with
    orders are deactivated instead of deleted) → UNDONE.
- **Checklist:** `GET /ai/checklist` → 7 steps (menu, taxes, staff, floor plan, printers, payment methods,
  theme/branding) with done flags computed from data.
- **Insights:**
  - `GET /ai/insights/daily?outletId=&date=` → `{ date, text, facts, byAi }`, generated on first request per day
    and cached in `AiInsight`; template text when AI is off or out of credits.
  - `GET /ai/insights/forecast?outletId=&days=7` → `{ days: [{ date, net, covers }], topItems: [{ productId, name, qty }] }`
    (statistical, `forecast()`, no credits).

### 2.8 Frontend

**S-F — Platform console** (routes `/platform/**`, outside the tenant shell, its own session in secure storage and
its own Dio with platform tokens, its own shell with tabs Tenants · Plans & features · Usage & revenue · Support):
- `/platform/signin` (2 steps; enrolment shows the QR of `otpauthUrl` + secret; trust checkbox);
- `/platform/tenants` (table ≥ 1000 px / cards; filters; New tenant dialog; detail drawer with plan/cycle/add-ons,
  overrides, limit overrides, flags & beta, consent level (read-only), Suspend / Reactivate, "Ask to view as
  tenant" → creates a VIEW_AS session request; plan requests inbox);
- `/platform/plans` (matrix editor, prices, limits, add-ons, publish with confirm, version history; Feature rollout
  card per flag with stage chips, error rates, threshold, kill switch with reason);
- `/platform/revenue` (KPI tiles, MRR bar chart via the kit chart or bars, feature use bars, pass-through table;
  invoices list with Record payment and PDF);
- `/platform/support` (tenant health list, ticket queue, tenant panel, live logs tail polling every 5 s with a
  severity filter, Request live session) and `/platform/support/sessions/:id` (countdown, actions with confirm,
  timeline, resolution + message, end, close ticket).

**S-G — Tenant SaaS & monitoring** (tenant app):
- **Entitlements:**
  - an `entitlementsProvider` (GET `/entitlements` at login, on outlet switch, every 60 s, and on a 402/403 feature
    error);
  - `nav_registry` items get a `feature` key (one map in S-G's file `core/entitlements/feature_nav.dart`, applied
    in the nav filter);
  - hidden for non-admins; **locked with an "Upgrade" chip** for admins (opens Subscription);
  - the router redirects locked routes to a `LockedFeatureScreen`;
  - the **subscription banner** at the top of the shell (past due / grace / read-only / suspended, with "Pay /
    contact" text and due date);
  - in READ_ONLY, the POS "New order" buttons are disabled with a tooltip (through a single
    `canWrite`/`modeProvider` the POS reads).
- **`/settings/subscription`:** plan cards (monthly/yearly toggle, current, upgrade/downgrade/contact →
  requests), features table with the outlet selector and toggles (dependencies), usage bars with limit banners and
  "Buy add-on" (request), invoices list with PDF, data export.
- **`/settings/monitoring`:** consent level radio cards with explanations; masking note; health tiles; recent
  issues with actions; automatic checks; app version; support access log; End all support access; Download my
  logs; Raise a ticket (dialog) and the tickets list/detail with notes; **pending live-session approval** dialog
  (also as a global notification banner for `support.manage` holders) with minutes choice and approve/decline; an
  active session countdown chip in the shell.
- **Client error reporter** (`core/diagnostics/**`):
  - `FlutterError.onError` + `PlatformDispatcher.instance.onError` + a Dio interceptor (5xx/timeouts) + slow frame
    detector (`SchedulerBinding.addTimingsCallback`, > 700 ms);
  - queued in memory (and Hive when available), flushed every 30 s or at 20 events to
    `/diagnostics/client-events`, respecting the level from `/diagnostics/consent` (OFF → drop);
  - heartbeats every 60 s;
  - masks phones/emails client-side too;
  - a `support.command` listener: REFRESH_CONFIG → invalidate config providers; RESTART_APP → save state and
    reload (web: `html.window.location.reload` via the existing platform abstraction or url_launcher fallback;
    mobile: navigate to splash); CLEAR_PRINT_QUEUE → call the existing print-queue clear API if any, else report
    unsupported.

**S-H — AI Assistant & insights** (tenant app):
- **`/ai`** (and a side panel opened from a header button on admin screens, `ai.use`):
  - chat thread; file drop/attach (`file_picker`); quick actions (Create floor plan → links to the floor editor,
    Theme from logo (a "coming soon" chip), Translate menu to Tamil, Set up queue display (a link));
  - credits chip; setup checklist drawer; change history list with Undo;
  - **mapping table** (header → target dropdown, confidence chip, sample; Save mapping);
  - **preview table** (tabs New · Update · Needs input · All; per-row issues; inline edit for needs-input rows;
    "create missing categories" checkbox; Skip rows with issues; Apply N changes);
  - result summary (with invite links to copy/share for staff).
- **Dashboard:** a "Yesterday at a glance" card and a "Next 7 days" forecast card with top items to prep (in
  `features/reports/presentation/dashboard_screen.dart`, as cards only).

---

## 3. Workstreams

### S-A — Data model, catalog seed, permissions, math, TOTP, redaction (backend; wave 1)
Owns:
- `prisma/schema.prisma` + the migration;
- `common/permissions/catalog.ts`;
- `modules/saas/saas-math.ts`, `common/crypto/totp.ts`, `common/logging/redact.ts` (+ specs);
- `prisma/seed.ts`;
- frontend `permission_keys.dart`.

New tenant permissions (catalog + SQL grants):

| Key | Levels | Grants |
|---|---|---|
| `subscription.view` | VIEW / EDIT | admin EDIT; outletadmin VIEW |
| `support.manage` | VIEW / EDIT | admin EDIT; manager, outletadmin VIEW |
| `ai.use` | EDIT | admin, outletadmin; manager |

Seed:
- the catalog + plans v1 + add-ons;
- platform users `superadmin@platform.local` / `Platform@123` (SUPER_ADMIN) and `support@platform.local` /
  `Support@123` (SUPPORT), TOTP not enrolled;
- the demo tenant on Enterprise (customPrice 0, ACTIVE);
- a second demo tenant **"Hop House"** (slug `hop-house`, outlet `HOP`, admin `hop` / `Hop@12345`) on Growth trial
  9 days left;
- three more platform-demo tenants with minimal data (no orders) on Pro, Growth past due 3 days, and Enterprise;
- the flags `qr_ordering.v2` (BETA) and `printing.retry_v2` (ALL);
- consent STANDARD for the demo tenant;
- a few diag events and check runs for the demo;
- the AI fixture file `backend/test/fixtures/ai/menu-2026.xlsx` generated by a small script with exceljs in the seed
  folder (or committed as a JS generator that the AI spec builds in memory). It must reproduce the
  exit-test counts: 186 rows, of which 10 are updates of seeded products and 4 have issues.

### S-B — Platform backend
Owns:
- `modules/platform/**` (auth, tenants, catalog/plans/addons/coupons, flags + auto-rollback job, invoices + billing
  job + SaaS invoice PDF, revenue metrics, plan requests);
- the tenant JWT guard edit to reject `aud: platform`.

### S-C — Entitlements & subscription (backend)
Owns:
- `modules/entitlements/**`, `modules/subscription/**`;
- the one-line limit calls in users/devices/outlets services;
- the `meter` call in the WhatsApp sender;
- `app.module.ts` guard registration.

### S-D — Logging, diagnostics, health, support (backend)
Owns:
- `common/logging/**` except `redact.ts`;
- `modules/diagnostics/**`, `modules/support/**` (tenant + `/platform/support/**` controllers, using S-B's
  `PlatformAuthGuard`, imported by path);
- `/metrics`;
- the one-line diagnostics calls in print, payments, WhatsApp and channel sync failure paths;
- the exception filter;
- `main.ts` logger wiring;
- the `imp` read-only check in the tenant guard (coordinate: S-B edits the same guard file for `aud`; keep the edits
  in separate functions).

### S-E — AI (backend)
Owns `modules/ai/**` (provider, files, mapping, change sets, apply/undo through existing services, checklist,
insights, credits through S-C's `meter`).

### S-F — Platform console (frontend)
Owns `features/platform/**` (new), the router block `// phase 11 S-F`, ARB `plt_*`, and tests.

### S-G — Tenant subscription, entitlements, monitoring, client diagnostics (frontend)
Owns:
- `core/entitlements/**`, `core/diagnostics/**`, `features/subscription/**`, `features/monitoring/**`;
- the nav filter and shell banner insertions;
- the POS write-mode hook (one provider read in the new-order buttons);
- the router block `// phase 11 S-G`; ARB `sub_*`; tests.

### S-H — AI assistant & insights (frontend)
Owns:
- `features/ai/**` (new);
- the dashboard cards;
- the header AI button;
- the router block `// phase 11 S-H`; ARB `ai_*`; tests.

### Planner
- Merges the branches, fixes seams and runs CI to green.
- Writes `docs/phase-11/INTEGRATION.md`.
- Opens the PR.

## 4. Build order
1. **Wave 1:** S-A.
2. **Wave 2:** S-B, S-C, S-D, S-E, S-F, S-G and S-H in parallel.
3. **Integration:** the planner merges, fixes seams and runs CI. Fix rounds go back to the same agent.

## 5. Non-functional requirements
- Entitlement checks are cached (60 s; invalidated on change) and add < 2 ms per request.
- Kill switch and plan changes take effect within 1 minute.
- Logs and diag events never contain unmasked phones, emails, names, card data, PINs, passwords or tokens. A spec
  feeds known samples through every sink.
- Platform routes and tenant routes can't share tokens.
- AI: no tenant data in prompts beyond what the task needs; files deleted after 7 days; every apply audited.
- Jobs are idempotent and clock-injectable.

## 6. Decisions (taken by the planner)

- **D-1 Platform console lives in the same Flutter app** (`/platform/**`) with separate auth (`aud: platform`) and
  TOTP. No SSO yet.
- **D-2 Feature enforcement by route prefix map** (one file, spec-checked against every controller) instead of
  decorators on every controller: one owner, no edits across 40 modules.
- **D-3 Existing tenants move to Enterprise at price 0**, so nothing they use today gets locked. The platform sets
  real plans afterwards.
- **D-4 No payment gateway for SaaS billing yet:**
  - invoices are issued, payments are recorded by Super Admin, and dunning runs on due dates;
  - Razorpay subscriptions come with the payments phase;
  - upgrades are prorated by days; downgrades and new plan versions apply at renewal.
- **D-5 Read-only never blocks finishing service:** open orders can be settled and closed, the day closed and data
  exported. Suspended keeps sign-in, subscription, invoices and export. **Data is never deleted.**
- **D-6 Diagnostics are stored in our database** (`diag_events`, 30 days) with consent enforced at write time, and
  logs go to stdout as JSON lines for Loki/Promtail. No new dependencies (no pino/OTel/Sentry packages in this
  phase; the logger is a drop-in to swap later).
- **D-7 Live session = logs + actions + read-only "view as" with explicit approval each time.** No live screen
  streaming in this phase.
- **D-8 AI uses Claude through plain fetch, with a deterministic Mock provider** so pilots, demos and CI run
  without a key. AI only proposes change sets; humans apply; undo is available for 30 days.
- **D-9 The forecast is statistical** (no AI credits); the daily summary uses AI when available, else a template.
- **D-10 Out of scope:**
  - online SaaS payments;
  - self-serve sign-up;
  - SSO;
  - live screen view;
  - OTel/Sentry SDKs;
  - AI theming (only the chip);
  - AI floor-plan generation;
  - per-tenant data residency.
