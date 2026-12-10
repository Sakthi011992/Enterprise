# S-B report: platform backend (`modules/platform/**`)

Branch `phase11/s-b`. No toolchain was available: nothing was compiled or run (CI is the first compile). Specs were written against fakes that mirror the repository filters. The module imports two classes from other workstreams (see Uncertain), so it only compiles once S-C and S-D are merged.

## Built
- `PlatformModule` (`@Global`, one import line in `app.module.ts`). Exports `PlatformAuthGuard`, `PlatformAuditService`, `PlatformAuthRepository`, `PlatformTokenService`, `PlatformConfig`, `SaasInvoicePdfService`.
- **Auth** (`auth/`): bcrypt + TOTP (`common/crypto/totp.ts`, secret sealed with `encryptSecret`, needs `CHANNEL_SECRET_KEY`, else 503 `SECRET_KEY_MISSING`). Challenge JWT (aud `platform-challenge`, 5 min). Access (15 m) and refresh (12 h) tokens aud `platform`, each kind with its own key derived from `PLATFORM_JWT_SECRET` (fallback `JWT_ACCESS_SECRET + ':platform'`). Trust token: 32 random bytes, only sha256 stored in `PlatformTrustedDevice`, 12 h, header `X-Platform-Trust`. 5 failures (password or code) lock the e-mail 15 min in memory (429 `TOO_MANY_ATTEMPTS`). IP allowlist `PLATFORM_ALLOWED_IPS` (exact + IPv4 CIDR) at login, verify, refresh and in the guard (403 `IP_NOT_ALLOWED`). Every sign-in, failure, lock, enrol, reset goes to `PlatformAuditLog`.
- **Seam files**: `auth/platform-auth.guard.ts` (`PlatformAuthGuard`, sets `req.platformUser = { id, email, role }`, live role wins over the claim), `auth/platform.decorators.ts` (`PlatformRoles(...)`, `CurrentPlatformUser()`), `saas-invoice-pdf.service.ts` (`SaasInvoicePdfService.render(invoiceId): Promise<Buffer>` as the planner asked, plus `forInvoice(invoiceId, tenantId?)` returning `{ buffer, contentType, filename, contentHash }`). `PlatformAuditService.log({ platformUserId?, tenantId?, action, entity?, entityId?, reason?, metadata?, ip? })` never throws.
- **Tenant JWT edit** (`modules/auth/jwt.strategy.ts`): exported `assertNotPlatformToken(payload)` at the end of the file plus one call as the first line of `validate`. Rejects aud `platform` / `platform-challenge`.
- **Tenants** (`tenants/`), **catalog/plans/add-ons/coupons** (`catalog/`), **flags + auto-rollback** (`flags/`), **invoices + billing job + PDF** (`billing/`), **revenue** (`revenue/`), **plan requests** (in `tenants/`).
- `platform-hooks.ts`: the single file that imports S-C `EntitlementService` and S-D `AlertService` (both `@Optional()`, no-ops when absent). `platform-math.ts`: pure helpers (prices, numbering, rollback rules, MRR history).
- Env additions in `backend/.env.example` (`PLATFORM_*`, `COST_PER_*`).

## Endpoints (all under `/api/v1`, `@Public()` + `@UseGuards(PlatformAuthGuard)`; (SA) = SUPER_ADMIN only, else any platform user)
Money is sent as strings with 2 dp (`"2999.00"`); percentages and counts as numbers.
- `POST /platform/auth/login` `{email,password}` -> `{step:'TOTP_REQUIRED'|'TOTP_ENROL'|'DONE', challenge?, enrol?:{secret,otpauthUrl}}` (DONE also has `accessToken, refreshToken, user`).
- `POST /platform/auth/verify` `{challenge,code,trustBrowser?}` -> `{accessToken,refreshToken,user,trustToken?}`; `POST /platform/auth/refresh` `{refreshToken}` -> `{accessToken,user}`; `POST /platform/auth/logout`; `GET /platform/me`; `GET /platform/users`; (SA) `POST /platform/users` `{email,name,password,role}`; (SA) `POST /platform/users/:id/reset-2fa`.
- `GET /platform/tenants?plan=&status=&q=` -> `{data:[{id,name,slug,city,plan:{key,name,version}|null,addons,outlets,mrr,health,healthText,status,trialDaysLeft,lastActiveAt}],totals:{count}}`; `GET /platform/tenants/:id` (summary + `subscription`, `overrides:{features,limits}`, `flags`, `beta`, `consent`, `invoices` (12), `usage:[{key,used,limit}]`, `profile`, `pendingPlan`).
- (SA) `POST /platform/tenants` per contract -> `{tenantId, outletId, slug, inviteUrl, inviteExpiresAt, invoiceNumber}`. `inviteUrl` = `${APP_BASE_URL}/reset-password?token=<raw>` (same as `forgotPassword`), `PasswordResetToken` 72 h, admin user has no password.
- (SA) `PATCH /platform/tenants/:id/subscription`, `PUT .../overrides`, `PUT .../flags`, `POST .../suspend|reactivate` `{reason}`.
- `GET /platform/plan-requests?status=`, (SA) `POST /platform/plan-requests/:id/decide` `{approve,note}`.
- `GET /platform/catalog` (latest version per key, `isDraft`, `publishedVersion`, `subscribers`), (SA) `PUT /platform/plans/:key/draft`, (SA) `POST /platform/plans/:key/publish` -> `{plan,version,affectedSubscriptions}`, `GET /platform/plans/:key/versions`, (SA) `PUT /platform/addons/:key`, `GET /platform/coupons`, (SA) `POST /platform/coupons`.
- `GET /platform/flags`, (SA) `POST /platform/flags/:key/stage|kill|unkill`.
- `GET /platform/invoices?status=&tenantId=`, `GET /platform/invoices/:id`, `GET /platform/invoices/:id/pdf`, (SA) `POST .../payment` `{paidAt,method,reference}`, (SA) `POST .../void` `{reason}`.
- `GET /platform/metrics/revenue?months=12` per contract.

## Jobs (setInterval, off when `NODE_ENV==='test'`, public `runOnce(now)`, injectable `clock`)
- `FlagsService.runOnce` every 5 min; `BillingJob.runOnce` hourly (renewal, trial expiry, dunning).

## Decisions and deviations
- **Trial conversion**: `PATCH subscription` on a TRIAL with `effective:'NOW'` **and a `cycle`** converts to paid from today (ACTIVE, `trialEndsAt` cleared, period from today, first invoice with plan + add-ons + coupon). Without `cycle` a plan change in trial just switches the plan. S-F must send `cycle` to convert (the plan has no explicit endpoint).
- Upgrades (and add-on additions) now with a proration invoice (lines `PRORATION_CREDIT` then `PRORATION_CHARGE`, e.g. "21 of 31 days"); downgrades, cycle changes and `effective:'RENEWAL'` set `pendingPlanId`/`pendingCycle`. A plan switch now clears `customPrice` unless one is sent.
- **Add-ons always change immediately** (nowhere to store a pending add-on): removals without refund, `effective:'RENEWAL'` only defers the charge. Quantity 0 removes.
- **Dunning**: `READ_ONLY` (expired trial) and `SUSPENDED` (manual) with nothing unpaid are not revived by the job; only a payment/void, a conversion or `reactivate` leaves them. The job renews only subscriptions with `trialEndsAt === null`, so an unconverted trial never gets invoiced. `SUSPENDED`/`CANCELLED` are not renewed.
- **Churn/conversion metrics**: conversion % = `TRIAL_CONVERTED` / (`TRIAL_CONVERTED` + `TRIAL_EXPIRED`) audit rows; churn from `cancelledAt` this month (no cancel endpoint exists, so it is 0 until one is added). MRR by month is recognised from invoices (yearly invoice = 1/12 per month); the current month is the live MRR. `featureUse.sharePct` is the share of live tenants entitled to the feature (not usage events). Pass-through `billed` = monthly-equivalent revenue of the `whatsapp_pack` / `ai_assistant` add-ons; SMS volume is 0 (no meter). `volume` = this month's `UsageMeter` sums.
- Health in the tenants list: INCIDENT = open P1 ticket, ISSUES = ERROR diag events in the last hour, else OK.
- Flag error % uses the sum of `DiagEvent.count` of rows tagged with the flag (`lastSeenAt` in the window), not the row count.
- Tenant notifications are `Notification` rows (tenant-wide, `permissionKey: 'subscription.view'`, type `subscription`).
- `EntitlementService.invalidate(tenantId)` after create/subscription change/overrides/flags/suspend/reactivate/payment/void/dunning/plan-request approval; `invalidate()` after publish, add-on edit, flag stage/kill and auto-rollback.
- Invoice numbering takes the highest numeric tail per financial year (ignores `DEMO-PAST-DUE`); a race is guarded only by the unique index.
- Client IP is `req.ip` (set `trust proxy` in `main.ts` behind a proxy, else the allowlist sees the proxy).
- No TOTP replay protection (a code can be reused within its window).
- Not built (not in the contract): create flag, cancel subscription, coupon deactivate.

## Specs
`auth/platform-auth.spec.ts` (enrol, wrong code, lockout, trust token, aud separation both ways, SUPPORT 403 `PLATFORM_FORBIDDEN`, IP allowlist, reset-2fa), `billing/billing.job.spec.ts` (renewal + numbering `SAAS/2026-27/0001`, pending plan, coupon, Enterprise 0, trial expiry, dunning progression with a test clock, payment, upgrade proration, downgrade, trial conversion), `catalog/catalog.service.spec.ts` (draft, publish versioning with `pendingPlanId`, coupons), `flags/flags.service.spec.ts` (auto-rollback, kill switch), `platform-math.spec.ts` (revenue math, numbering, limits). Shared fakes: `platform-test-kit.ts`.

## Uncertain spots CI may flag
- `platform-hooks.ts` imports `../entitlements/entitlement.service` (S-C) and `../support/alert.service` (S-D); specs that load services importing `PlatformHooks` need those files merged.
- Prisma typings of `Prisma.SubscriptionUncheckedUpdateInput` assignments and `satisfies` includes were not compiled; the dummy-bcrypt and TOTP flows rely on `CHANNEL_SECRET_KEY` (specs set it).
- `HttpException.status` is read in two `rejects.toMatchObject({status})` assertions.
- Guard on `@UseGuards(PlatformAuthGuard)` in other modules needs `PlatformTokenService`, `PlatformAuthRepository`, `PlatformConfig` (exported, global).

## Requests
- **S-F**: money is a 2 dp string; convert a trial with `PATCH` `{cycle, effective:'NOW'}`; sign-in is two steps with `X-Platform-Trust`.
- **S-C**: reuse `SaasInvoicePdfService.render(invoiceId)` (or `forInvoice`); tenant scope already restricts the invoice inside a tenant request.
- **S-D**: use `PlatformAuthGuard` + `@Public()` on `/platform/support/**`; `PlatformAuditService.log` is global.
- **Planner**: set `trust proxy` if the allowlist is used behind a proxy; consider a cancel endpoint for churn.
