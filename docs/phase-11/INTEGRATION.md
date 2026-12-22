# Phase 11 — integration notes

Workstreams S-A … S-H were merged into `phase-11-saas-monitoring-ai`. Details are in `docs/phase-11/reports/S-*.md`; this file covers what the planner changed at integration and what to know before the pilot.

## Seams fixed by the planner
- **Enum name:** the support ticket status enum clashed with the KDS `TicketStatus`, so it is now `SupportTicketStatus`.
- **Spec typing:** the exceljs `xlsx.load` calls take `buffer as unknown as ArrayBuffer`.
- **Merge conflicts:** `app.module.ts`, `.env.example`, the queue sender (WhatsApp meter, diagnostics and metrics hooks), the router (S-F, S-G and S-H blocks) and the ARB files (merged as JSON). Both sides were kept in every case.
- **Endpoints the frontend needed:**
  - `POST /diagnostics/issues/:id/action` with `{ action: RESTART_DEVICE | RETRY }`. RESTART_DEVICE emits `support.command` RESTART_APP to the outlet.
  - `GET /subscription?outletId=` for per-outlet toggles.
  - `ai_calls_total` is counted in `AiCreditsService`.
- **Missing and incorrect code:**
  - `platform/billing/dto/billing.dto.ts` was written by the planner (the file had been left empty).
  - The flags list now has an explicit type.
  - The payments export is now scoped through the order, because `Payment` has no `tenantId`.
- **Data exports (D-5):** a `GET` on an export route skips the plan check, so a tenant can always take its data out, including features it no longer pays for.

## Auth layering
- **Tenant JWT:** `jwt.strategy.ts` → `assertNotPlatformToken` rejects `aud: platform`.
- **Platform routes:** marked `@Public()` + `PlatformAuthGuard`.
- **View-as tokens:** `ImpersonationReadOnlyGuard` (an APP_GUARD from DiagnosticsModule) refuses non-GET requests for `imp` tokens with 403 `READ_ONLY_SESSION`. Since Dec 2026 the token also carries the support session id (`sid`), and the staff JWT strategy refuses it with 401 `SUPPORT_SESSION_ENDED` once that session is no longer ACTIVE (checked at most 30 s late).
- **Guard order** (app.module): Jwt → Permission → FranchiseScope → Roles → EntitlementGuard.

## Behaviour worth knowing
- **Modes:** `GET /entitlements` returns mode `BANNER` for PAST_DUE and GRACE.
  - A trial past its end date counts as READ_ONLY immediately.
  - A tenant without a subscription row is unrestricted; the migration creates a row for every existing tenant.
- **Session approval:** approving a live session makes it ACTIVE straight away. Ticket numbers start at #4821.
- **Trial conversion:** done with `PATCH /platform/tenants/:id/subscription` with `effective: NOW` and a `cycle`. Add-on changes are immediate.
- **AI provider:**
  - No `ANTHROPIC_API_KEY` → Mock provider.
  - `AI_PROVIDER=anthropic` without a key → 503 `AI_NOT_CONFIGURED`.
  - Skipping rows makes the change set `PARTIALLY_APPLIED`.
  - Staff imports send invite links; the PIN is set later.
- **Clear print queue:** marks the outlet's queued/sent print jobs as FAILED. The Flutter client reports CLEAR_PRINT_QUEUE as unsupported.
- **Behind a proxy:** set Express `trust proxy` so `PLATFORM_ALLOWED_IPS` sees client addresses.

## New env (see `backend/.env.example`)
| Area | Variables |
|---|---|
| Platform | `PLATFORM_JWT_SECRET` (required in production since Dec 2026), `TRUST_PROXY`, `PLATFORM_ALLOWED_IPS`, `PLATFORM_LEGAL_NAME`, `PLATFORM_GSTIN`, `PLATFORM_STATE_CODE`, `PLATFORM_ADDRESS`, `PLATFORM_INTERNAL_TENANTS` |
| Pass-through costs | `COST_PER_WHATSAPP`, `COST_PER_AI_CREDIT` |
| Monitoring | `ALERT_WEBHOOK_URL`, `METRICS_TOKEN`, `LOG_LEVEL` |
| AI | `ANTHROPIC_API_KEY`, `AI_MODEL`, `AI_PROVIDER` |
| Shared | `CHANNEL_SECRET_KEY` (also encrypts TOTP secrets) |

## Seed logins
- **Platform:** `superadmin@platform.local` / `Platform@123` and `support@platform.local` / `Support@123`. The TOTP is enrolled at first sign-in.
- **Tenants:**

| Tenant | Plan | Login |
|---|---|---|
| Hop House (`hop-house`) | Growth trial | `hop` / `Hop@12345` |
| Tap Room | Pro | `taproom` / `Demo@12345` |
| Dosa Corner | Growth past due | `dosacorner` / `Demo@12345` |
| Skyline | Enterprise | `skyline` / `Demo@12345` |

## Known gaps / follow-ups
- AI translations (`propose_translations`) are not built.
- Price-rule date ranges from AI are ignored (PriceRule has days/times only).
- There is no cancel-subscription endpoint, so churn stays 0. There are also no create-flag or deactivate-coupon endpoints.
- Data export is synchronous, capped at 100k rows per table.
- The header AI button is not added (the shell has no actions slot). `/ai` is reached from the nav.
- The floor-plan "Start order" button is not gated by read-only mode; the POS grid, Start order and Open tab are.
