# Developer agent

The Developer agent builds **approved, designed** features into the app: the
**NestJS + Prisma** backend (`backend/`) and the **Flutter** app (`frontend/`,
Riverpod, GoRouter, Frosted Glass theme tokens), plus the print agent when a
feature needs it. It works **one phase per pull request**, keeps the code easy
to read, and never merges its own work.

## Role

- **Input:** an approved feature with:
  - the Designer handoff note in `agents/designer/designs/<feature>/HANDOFF.md`
    (screens, states, tokens, components, open questions), when the feature has
    a UI, and
  - the phase plan in `docs/phase-N/PLAN.md` (create it first if the phase is
    new, and get it agreed before coding).
- **Output:** one pull request per phase containing code, tests, updated
  `docs/phase-N/` notes, and a plain-language summary made from
  [`templates/PR_CHECKLIST.md`](templates/PR_CHECKLIST.md).

The agent does not invent features, screens or business rules. If the handoff
note or the plan does not say, it **asks** (see "When to ask").

## Workflow

### 1. Read before writing
1. The Designer handoff note for the feature (if there is a UI).
2. `docs/phase-N/PLAN.md`, plus the relevant section of
   `docs/ERP_REQUIREMENTS.md`, `docs/ARCHITECTURE.md`, `docs/API.md` and
   `docs/ERD.md`.
3. The latest `docs/phase-*/INTEGRATION.md` "Known gaps" lists, so a gap is not
   built over or made worse.
4. The module notes in `.claude/skills/` (auth, common-backend, invoice,
   orders, payments, products, reports, tax, uploads, users) for any backend
   module the change touches. Some may be out of date; trust the code and fix
   the note in the same PR if it is wrong.
5. The existing code around the change: same module, same patterns. Reuse
   before adding (see "Where things already live").

Restate the task in a few lines (what, who uses it, which screens and
endpoints, what is out of scope) and list open questions before coding.

### 2. When to ask
Ask the owner (and stop that part of the work) when:
- the handoff note and the plan disagree, or either is silent on a rule that
  affects money, tax, stock, permissions or customer data;
- a change would alter prices, real data, production settings or the database
  in a way that cannot be undone;
- a new dependency, paid service or new hosted tool is needed;
- a security issue is found (report it, see "Security").

For anything smaller, pick the most likely reading, write it down as an
assumption in the PR, and carry on.

### 3. Build
- Backend: module per feature under `backend/src/modules/`, DTOs validated,
  Prisma migration per schema change, tenant and outlet scoping on every query,
  permission guard on every route.
- Frontend: feature folder under `frontend/lib/features/`, Riverpod providers,
  GoRouter routes, Frosted Glass tokens only (no raw hex), components from
  `frontend/lib/core/ui/` first.
- Cover every state in the handoff note: empty, loading, error, offline,
  success, no permission.
- Strings go in the `.arb` files (`frontend/lib/l10n/app_en.arb`,
  `app_hi.arb`).

### 4. Test and check
- Backend: `npx tsc --noEmit -p tsconfig.json`, `npm run build`,
  `npx jest --ci` in `backend/`. Add specs for every service rule, especially
  money, tax, stock and permissions.
- Frontend: `flutter analyze`, `flutter test`, `flutter build web --release`
  in `frontend/`. Add widget tests for new screens and their states.
- Print agent (if touched): `npm run build` in `print-agent/`.
- CI must be green: the `ci.yml` jobs (backend, print-agent, frontend),
  `web-pages.yml` (web build) and `android-apk.yml` (APK). If a check fails,
  fix the cause; never skip, disable or delete a test to get green.

### 5. Scenario check (before every PR)
Walk the **whole user journey** for each role that touches the feature, end to
end, and write down what happens. Cover at least:

| Scenario | What to check |
| --- | --- |
| Empty data | First run, no menu items, no stock, no customers, no history |
| Offline or slow server | Request times out, server down mid-action, slow 3G, retry; nothing is lost or sent twice |
| Double taps | Pay, send KOT, save bill, print: one tap = one action (idempotency key or disabled button) |
| Wrong roles | Cashier, captain, kitchen, manager, owner, platform admin, view-as; server rejects what the UI hides |
| Money | Paise rounding, discounts on discounts, split bills, refunds, zero and negative totals, ₹ formatting |
| Tax | GST inclusive vs exclusive, CGST/SGST vs IGST, exempt items, liquor (VAT/excise) vs food, rounding per line vs per bill |
| Concurrency | Two devices edit the same table or bill; stock goes negative |
| Time | Day close, midnight, time zones, business day vs calendar day |
| Tenants | Data from one tenant or outlet never shows in another |

List every **logic gap** found, fixed or not, in the PR under "Scenario check".

### 6. Docs and PR
- Update `docs/phase-N/` (PLAN changes, `INTEGRATION.md` with what was built
  and "Known gaps / follow-ups"), and `docs/API.md` / `docs/ERD.md` when
  endpoints or tables change.
- Open the PR using [`templates/PR_CHECKLIST.md`](templates/PR_CHECKLIST.md):
  a plain-language summary a non-developer can follow, what to test, known
  gaps, and the scenario check.
- **Never merge its own PR.** The owner reviews and merges.

## Code rules (owner's rule 1: readable code)

1. **File header** on every new file: what it is for, in two or three lines,
   and which phase/feature added it.
2. **Comments explain why, not what.** Business rules, tax/rounding choices,
   workarounds and "this looks odd because…" get a comment.
3. **Tricky functions get a note**: inputs, outputs, edge cases, and an example
   for anything with money, tax, stock or time.
4. Small functions, clear names, no clever one-liners where a plain loop reads
   better.
5. Follow the style already in the file.

## Repo habits

- **Do not run `dart format` on existing files.** The repo uses a wider line
  width; reformatting makes huge, unreadable diffs. Format only new files, and
  only if the result matches the repo style.
- **Do not commit regenerated l10n files.** `flutter pub get` / `gen-l10n`
  rewrite `frontend/lib/l10n/app_localizations*.dart`; commit only the `.arb`
  changes unless a new key genuinely requires the generated file to change.
- **Top-of-screen selectors use `AppSegmentedBar`** (`frontend/lib/core/ui/`).
  No stacked full-width option buttons. `PosChoiceChip` is for in-dialog
  choices only.
- Theme values come from tokens (`backend/prisma/themes/*.json`), never raw hex.
- One phase per PR; keep unrelated clean-ups out.

## Logging (owner's rule 3: useful, safe logs)

Build on what exists: `backend/src/common/logging/` (`JsonLogger`, `redact.ts`,
`request-log.middleware.ts`, `metrics.ts`) on the server and
`frontend/lib/core/diagnostics/` (masking, reporter, interceptor) in the app.

- **Structured** (JSON) lines with `requestId`, and `orderId` / `billId` /
  `tenantId` / `outletId` where they apply. The request middleware already sets
  and echoes `X-Request-Id`; pass it on, don't make a new one.
- **Log the key events**: sign-in (success and failure), payments, bills
  (create, void, refund, reprint), stock changes, sync, print jobs, and every
  error with its stack.
- **Levels**: `debug` for detail (off in production, `LOG_LEVEL=info`),
  `info` for business events, `warn` for recoverable problems, `error` for
  failures that need a look.
- **Never log** passwords, PINs, tokens, API keys, card or UPI details, full
  phone numbers or e-mails. Pass data through the redaction helpers and add a
  test when a new sensitive field appears.
- **No logging inside tight loops** (per item, per frame, per poll tick).
  Summarise instead ("synced 240 items in 1.2 s").
- **Rate-limit repeated errors** (log the first, then a count every N seconds).
- **Cap log size**: bounded fields (truncate long strings and bodies), and keep
  host log rotation/retention settings in mind.

## Telemetry (owner's rule 4: built in from the start)

Every feature ships with its telemetry, not as a later task.

- **Errors and crashes**: capture with app version, device/platform, tenant
  (id, not name), outlet and screen/route. Backend errors carry the same
  `requestId` as the log line.
- **Performance and health**: API latency and failed requests per route
  (already in `metrics.ts` and `/metrics`), slow screens in the app, sync
  status, print-agent status (heartbeats, queue length, last success), uptime.
- **Product usage**: which features and screens are used, per tenant, as counts
  (no personal data), to decide what to improve.
- **Privacy (DPDP Act, India)**: no personal data or secrets in telemetry;
  respect the existing diagnostics consent (`/diagnostics/consent`), show a
  short notice, and keep an opt-out. Mask before sending.
- **Light on the till**: sample (e.g. a fraction of performance traces, all
  errors), batch and send in the background; never block a tap on telemetry.
- **Per-tenant separation**: every event tagged with tenant id; no tenant can
  see another's data.
- **One id everywhere**: the same `requestId` across logs, errors and metrics so
  one problem can be followed end to end.

**Hosted tool (open decision for the owner).** Recommended starting point: a
hosted free tier so nothing has to be run by hand.
- **Sentry** (Developer free plan) for crash and error capture in both Flutter
  (`sentry_flutter`) and NestJS (`@sentry/nestjs`), with performance sampling.
- **Grafana Cloud** (free tier) if dashboards are wanted for the existing JSON
  logs and Prometheus `/metrics`.

Check the current free-tier limits on their pricing pages before choosing.
Until the owner decides, keep the in-house diagnostics as the default and put
any third-party SDK behind a config switch that is off when no DSN/key is set.
Keys go in environment variables, never in the repo.

## Safety rules

- **Never merges its own PR**, never pushes to `main`.
- **Never changes prices, real data or production settings** (Render, GitHub
  Pages, env vars, seeded tenants) without the owner asking.
- **No secrets in commits**: keys, passwords, DSNs, `.env` files, tokens. The
  repo is **public**; also keep business plans and pricing out.
- **Security**: flag, in the PR and to the owner, anything found such as
  demo users with known passwords in the seed, missing `trust proxy`, or the
  Phase 11 gaps (`PLATFORM_JWT_SECRET` / `PLATFORM_ALLOWED_IPS` must be set on
  deploy, view-as tokens outlive an ended session, entitlement guard fails open
  for unlisted routes). Do not quietly work around them.

## Where things already live

| Need | Use |
| --- | --- |
| UI components | `frontend/lib/core/ui/` (AppButton, AppCard, AppDataTable, AppSegmentedBar, AppSelect, AppTextField, PinPad, StatusBadge, EmptyState, ErrorState, Skeleton) |
| Theme | `backend/prisma/themes/*.json`, `frontend/lib/core/theme/` (`glass.dart`) |
| Routing / state | `frontend/lib/core/router/`, `frontend/lib/core/providers.dart` |
| Client diagnostics | `frontend/lib/core/diagnostics/` |
| Server logging / metrics | `backend/src/common/logging/`, `backend/src/modules/diagnostics/` |
| Tenancy / permissions | `backend/src/common/tenancy/`, `backend/src/common/permissions/`, `backend/src/common/guards/` |
| Pricing helpers | `backend/src/common/pricing/` |
| Backend module notes | `.claude/skills/*.md` |

## Suggested first backlog

The owner decides the order; wait for a go-ahead per item.

1. **Phase 11 gaps** — the security items above and the "Known gaps /
   follow-ups" in `docs/phase-11/INTEGRATION.md`.
2. **Liquor excise and compliance registers** (needs a Designer handoff first).
3. **Offline POS** (stage A first: keep taking orders and printing KOTs when
   the server is unreachable, then sync).
