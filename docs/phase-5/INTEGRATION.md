# Phase 5 — integration notes and pilot test script

Plan: `docs/phase-5/PLAN.md`. Workstream reports: `docs/phase-5/reports/Q-A..E.md`.
Built by five agents (Q-A…Q-E) and integrated by the planner. **CI is the build:** every push runs these
checks:
- migrations on Postgres 16;
- a schema ↔ migration drift check;
- type-check, build, seed and Jest;
- Flutter analyze, tests and web build.

Final CI on PR #10: backend 60 suites / 667 tests, Flutter 306 tests, web build OK.
The app has **not** been run end to end against a device or a real WhatsApp number yet. The pilot script below
is that run.

## What landed

| Area | Backend | Frontend |
|---|---|---|
| Data model | `QueueEntry`, `QueueMessage`, `QueueConfig` + 5 enums, migration `20261130120000_walkin_queue`, tenant-scoped | — |
| Config | `modules/queue-config`: `GET/PUT /queue/config`, `POST /queue/pause`, defaults merge | `/settings/queue` |
| Queue logic | `queue-math.ts` (token, groups, short name, phone, ETA, table match, reply keywords), 100 % spec | `domain/queue_rules.dart` (actions per status, form rules) |
| Host API | `modules/queue`: list, stats, create (token + retry), edit, call/re-call, hold/resume, seat (claims table or moves the linked tab), no-show, cancel, link tab, paper token print, messages, suggestions | `/queue` host desk (wide + phone), seat dialog, link-tab picker, messages sheet, nav entry with active count |
| Jobs and hooks | 30 s job: grace-over alert, auto no-show, 90-day phone blanking; `QueueHooks` on floor/orders/tabs → `queue.suggestion` when a table frees up | live refresh on `queue.updated` / `queue.suggestion` / `queue.reply`, 5 s poll while offline |
| Monitor | `GET /queue/monitor` (TV/KIOSK device key or staff JWT) | `/queue/monitor` TV screen: Now calling, Waiting, Up next, promo, QR to self-join, language rotation every 15 s, 3 s poll |
| Public | `/public/queue/:outletCode` (+ join), `/public/queue/entry/:publicToken` (+ cancel), rate limits | `/q/:outletCode` join, `/q/s/:publicToken` status |
| Messaging | `modules/queue-messaging`: log + Meta WhatsApp drivers, SMS log driver, DB outbox + 5 s sender with backoff, webhook with signature check, STATUS / CANCEL / 5 MIN replies, en/ta/hi templates | — |

## Integration fixes made by the planner

- Registered the inbound reply handler under the token the dev endpoint injects (`QUEUE_INBOUND_HANDLER`), so
  `POST /queue/dev/inbound` works instead of returning 501.
- **Lost-message recovery.** If the process stopped between claiming an outbox row and sending it, the row stayed
  SENT forever with no provider id. Each sender pass now moves such rows (older than 2 min) back to QUEUED.
  Delivery is at-least-once: a crash right after the provider accepted the message can send it twice.
- **Legal age on the monitor.** The footer showed a fixed "21+", but the guest QR app enforces the guest-ordering
  setting (default 25). The monitor view now carries `minAge` from that setting, and the footer uses it.
- Type fixes from the first CI run:
  - `statusOf` can return null; callers now handle it;
  - typed id → row maps;
  - the controller spec's literal type.
- The entry view returns exact `table` / `tab` shapes (`{id, name}` / `{id, number}`). It used to leak the whole
  tab row after link-tab.
- Host-desk test fixes (Q-D): the confirm-vs-cancel button finder, a const mock list mutated on seat, 0.4 px
  button overflow in the form (card padding), the error-summary count, and a test that tapped Create before it
  was enabled.
- `StatusBadge` (UI kit) wraps long labels instead of overflowing narrow parents. The guest "on hold" sentence
  was overflowing on phones.
- Merged the three ARB files as JSON (Q-D's `queue_*` and Q-E's `queuePublic*` / `queueMonitor*` keys, no
  clashes). CI regenerates `app_localizations*.dart` with `flutter gen-l10n`.
- CI:
  - fails when `schema.prisma` and the migrations drift apart;
  - the failure comment lists each failing test with its assertion.

## Decisions taken during the build (on top of PLAN section 6)

- `waiting` in stats counts WAITING + ON_HOLD (not CALLED).
- Error statuses the plan didn't fix: `QUEUE_DISABLED` 403, `QUEUE_ENTRY_NOT_FOUND` 404, `QUEUE_BAD_STATUS` 409
  for every refused transition.
- Host-initiated cancel and the guest's Leave queue send CANCELLED. A guest's "CANCEL" reply sends it once,
  through the inbound handler.
- The paper token is printed as a `REPORT` print job (there is no queue job kind).
- Public rate limits:
  - join and cancel: 10/min per IP plus 3 joins/hour per phone;
  - status GETs: 120/min per IP, because the page polls every 5 s.
  The limiter is in memory, per instance.
- The new-token form:
  - consent starts ticked;
  - a phone without consent is an error;
  - no phone and no consent is a valid paper token.
- Edit can't prefill the phone (the API returns it masked); leaving it empty keeps the old number.
- A reply from an unknown number gets HELP only on a single-tenant deployment (the tenant can't be resolved
  otherwise), and is only logged on multi-tenant.

## Before running

```bash
cd backend
npm ci && npx prisma migrate deploy && npx prisma generate && npm run seed   # prints the "Waiting area TV" device key once
npm run start:dev
cd ../frontend && flutter pub get && flutter run -d chrome                     # adds qr_flutter
```
New env (see `backend/.env.example`): `WHATSAPP_DRIVER` (default `log`), `WHATSAPP_TOKEN`,
`WHATSAPP_PHONE_NUMBER_ID`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN`, `WHATSAPP_TPL_TOKEN_CREATED`,
`WHATSAPP_TPL_CALLED`, `WHATSAPP_TPL_NO_SHOW`, `SMS_DRIVER`, `GUEST_APP_BASE_URL`.

**WhatsApp templates (for `WHATSAPP_DRIVER=meta`).** Create and get approval for three templates whose body
variables are in this order:
- token created: `{{1}}` name, `{{2}}` token, `{{3}}` position, `{{4}}` minutes, `{{5}}` outlet;
- table ready: name, token, outlet, grace minutes;
- no-show: token, outlet.
Point the Meta webhook at `https://<host>/api/v1/webhooks/whatsapp` with `WHATSAPP_VERIFY_TOKEN`.

## Pilot test script

This is the exit test from PLAN.md, with the driver on `log`. The host screen's message log shows each message,
and replies go to `POST /api/v1/queue/dev/inbound {phone, text}`.

1. Host (captain or cashier) → Walk-in queue → New token: Priya, 98xxxxxx10, party 2, Rooftop, consent ticked
   → W-005 (the seed has W-001…W-004) with a position and "about N min". The message log shows TOKEN_CREATED.
   - Empty name, 8 digits and consent unticked → the three errors, and Create is disabled.
   - Consent off and no phone → Print paper token prints on the receipt printer.
2. Add Rahul (4, Indoor) and Sana (6, Any). Open a counter bar tab for Sana in Bar tabs, then on her row → Link
   tab → T-xx shows on the row. Pair a TV (device "Waiting area TV", key from the seed) and open `/queue/monitor`:
   the tokens appear with short names within 3 s.
3. Scan the monitor QR on a phone → join as Deepa · 2 → status page with position and ETA → Leave queue → the
   host sees Cancelled.
4. Floor plan → set a free 2-seat Rooftop table to Free → within 2 s the banner suggests Priya → Call → the
   monitor shows her under Now calling, and a CALLED message is logged.
5. Dev inbound `{phone: Priya, text: "5 MIN"}` → the row shows Replied "5 MIN" and the grace period grows by
   5 min. A second "5 MIN" gets the refusal message. Seat at that table → OCCUPIED, entry Seated.
6. Call Rahul and wait: at 10 min the host gets "grace over", and at 20 min he's auto-marked No-show with a
   NO_SHOW message logged.
7. Call and seat Sana at a 6-seat table → her tab moves to that table, and the POS opens the tab's order there.
8. "STATUS" from an unknown number → HELP. "CANCEL" from Rahul (closed) → HELP, nothing cancelled.
9. The stats strip matches the rows.
10. Pause queue → the public join page says the queue is paused, and the host can still add tokens.

## Known gaps

- **No real WhatsApp send yet.** The Meta driver was brought up to date in Dec 2026 but is still tested only against
  a stand-in for Meta. To go live follow `docs/WHATSAPP_SETUP.md`. SMS fallback is log-only.
- Seating a party with a linked tab isn't atomic: the tab move commits in its own transaction before the entry is
  marked Seated.
- Seating without a tab only marks the table OCCUPIED. Covers are set when the POS opens the order.
- The rate limiter is in memory, so it applies per instance.
- The monitor polls (3 s); a device socket comes with the Display Control Center.
- Tamil and Hindi message templates and screen strings are English copies marked untranslated.
- The bar-tab dialog still says "21+" while guest ordering defaults to 25. Align it to the guest-ordering
  setting in a follow-up.
- Earlier gaps still open: Phase 1b tenant scoping for older models, `@Roles` on routes without `@Can`.
