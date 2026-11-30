# Phase 5 — Walk-in queue & tokens: implementation plan

Branch: `phase-5-walkin-queue` (from `main` after PR #9). Builds on Phases 1–4 (`docs/phase-{1,2,3,4}/PLAN.md`).
ERP spec: `docs/ERP_REQUIREMENTS.md` §1.15 (`walkin_queue`, `walkin_queue.whatsapp`).

**UI source of truth:** `docs/ui-design/project/QueueHost.dc.html` (host desk, desktop), `MobileQueue.dc.html`
(new token on a phone, with validation), `QueueMonitor.dc.html` (waiting-area TV). Copy, layout and states follow
these boards; colours come from the outlet's theme tokens.

**Status: READY TO BUILD.** Every decision is in section 6. The only open item is real WhatsApp credentials
(Q-1). It doesn't block the build: the `log` driver records every message, and a dev endpoint simulates replies.

---

## What we are building

When the house is full, the host gives each walk-in party a **token** (`W-014`). The token goes to the guest on
**WhatsApp** with their position and an estimated wait. The waiting area's **TV monitor** shows "Now calling" and
the waiting list. When a table frees up, the system **suggests the best-matching party**. The host taps **Call**:
the guest gets "Your table is ready" on WhatsApp and the monitor highlights the token. The guest has a grace
period to come to the desk, and can reply **5 MIN** once to get more time. The host then **seats** the party at
the table. If the party had a **bar tab** open while waiting, the tab moves to the table. Parties who don't come
are marked **no-show**. Guests can also **join the queue from their phone** by scanning the QR on the monitor,
if the outlet allows it.

**Exit test (pilot gate):**
1. Pegs & Bottles, Saturday 21:00, all tables occupied. Host Kavya opens **Walk-in queue** and creates a token:
   Priya, 98xxxxxx10, party 2, prefers Rooftop, consent ticked. She gets "Token W-001 · position 1 · about 10 min".
   The message log shows a TOKEN_CREATED WhatsApp (log driver). Leaving the name empty, typing 8 digits and
   unticking consent shows the three errors from `MobileQueue` and "Create token" stays disabled. With consent
   unticked, **Print paper token** prints on the receipt printer.
2. Rahul, party 4, Indoor, and Sana, party 6, Any, join. Sana opens a bar tab at the counter, and the host links
   it to W-003 ("Tab T-08" shows on the row). The TV monitor (`/queue/monitor`, TV device key) lists the three
   tokens with short names ("Rahul S.") and ETAs within 3 s of each change.
3. A guest scans the monitor QR, joins as Deepa · 2 from their phone, and sees their position and ETA on the
   status page. They tap **Leave queue** and the entry shows Cancelled on the host screen.
4. Table R5 (2 seats, Rooftop) is set to Free. Within 2 s the host sees the banner "Table R5 (2 seats, Rooftop) is
   free · Best match: W-001 · Priya · 2 guests · prefers rooftop · waited 22 min". Kavya taps **Call W-001**.
   The monitor shows W-001 under "Now calling", and a CALLED WhatsApp is logged.
5. Dev endpoint: Priya replies "5 MIN". The row shows `Replied "5 MIN"` and the grace period grows by 5 min.
   A second "5 MIN" gets "We can only hold your table a little longer, please come to the desk" and no extension.
   Kavya taps **Seat** and picks R5: the table goes OCCUPIED with 2 covers, and W-001 is Seated.
6. Rahul is called and doesn't come. After the grace period, the host gets "W-002 · grace over". After twice the
   grace period it is auto-marked **No-show** and a NO_SHOW message is logged.
7. Sana is called and seated at B2. Tab T-08 moves to B2, the floor plan shows it on the table, and the POS
   opens the tab's order on B2.
8. "STATUS" from an unknown number gets the help text. "CANCEL" from Rahul's number cancels nothing, since his
   entry is already closed.
9. Stats strip: Waiting, Avg wait, Longest wait, Seated today, No-shows all match the rows.
10. **Pause queue**: the public join page says "The queue is paused, please ask the host". The host can still
    add tokens.

---

## 0. Ground rules (same as Phases 1–4)

1. Edit only the files your workstream owns (section 3). Anything you need from another workstream goes in your
   report under "Requests". Don't edit their files.
2. Contracts in section 2 are exact: names, paths, JSON keys, HTTP methods, error codes. Do not rename.
3. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can(key, min)`,
   `@CurrentUser()`, `apiError(status, code, message, details?)`, `PermissionsService`, `TenantContext`.
   Mutations run in `repo.transaction`. Realtime events go out **after commit**: collect them and publish when
   the transaction returns, like `OrdersService.mutateWithOutbox`.
4. **Reuse, don't fork:** table claim `OrdersRepository.claimTable`, tab move `TabsService.moveToTable`,
   business date `businessDateFor(now, tz, '05:00')`, notifications `Notification` rows like
   `GuestNotificationsService`, background jobs with `setInterval` (off when `NODE_ENV=test`) and
   `TenantContext.runAsSystem` like `guest-lifecycle.service.ts`, device auth `DeviceAuthService.authenticate`,
   print jobs through `PrintService`.
5. Frontend: kit from `core/ui/ui.dart`, colours from `context.tokens` / `context.ext` (no `Color(0x…)`), Riverpod
   repositories like `features/guest_requests/data/guest_requests_repository.dart` (abstract interface + Http
   implementation + mock). **Every new user-facing string goes through the app's localisation layer** (follow
   how existing localised screens resolve strings; add keys for en, ta, hi; ta/hi may repeat the English text and
   be marked untranslated). No inline English. Phase 4 deviated here; Phase 5 must not.
6. **Git:** each agent works only in its own worktree folder on its own branch `phase5/q-<letter>`, which the
   planner creates from `phase-5-walkin-queue`. Commit as you go. Never push, and never touch other branches or
   worktrees. The planner merges in the order of section 4. At the end, write
   `docs/phase-5/reports/Q-<letter>.md`: files changed, decisions, deviations, requests, what's untested.
7. **No toolchain in the agent sandbox:** npm, tsc, prisma, jest and flutter can't run there. CI on the PR is the
   compiler. Read the types you use and check that every import and every Prisma field exists. Write the
   specs/tests anyway: CI runs them.

---

## 1. Reuse map

| Need | Reuse (exists today) | New |
|---|---|---|
| Permission | `guests.queue` (catalog + Phase 1 migration: admin/manager/cashier/captain EDIT, waiter/bartender VIEW) | — |
| Areas as seating preference | `Area` (Rooftop, Indoor, Bar…), `DiningTable.seats/status/areaId` | `QueueEntry.areaId` (null = Any) |
| Seat a party | `OrdersRepository.claimTable(tx, tableId, outletId, ['FREE','RESERVED'], 'OCCUPIED')` | — |
| Bar while waiting | `TabsService.open` (BAR_COUNTER) + `TabsService.moveToTable` | `QueueEntry.tabId` link |
| Table becomes free | `FloorService.setStatus`, payments → CLEANING → FREE | Hook → match suggestion (2.6) |
| TV device | `Device` type `TV`, `X-Device-Key`, `DeviceAuthService` | `GET /queue/monitor` |
| Alerts to staff | `Notification` + `userEvent` | grace-over alert |
| Paper token | `PrintService` + receipt printer + print agent (ASCII) | `queueQueueToken` render |
| Unique daily numbers | Phase 5 tab fix: max+1 + unique index + retry on P2002 | same for tokens |
| Phone privacy | Phase 4 guest phone blanking job after 90 days | same for queue phones |

**Decision (architecture):** no Redis/BullMQ yet. Outgoing messages use a **DB outbox** (`queue_messages`),
drained by a 5 s interval job, which is the same pattern as the KDS and guest jobs. The outbox survives restarts,
retries, and becomes a BullMQ queue later without changing callers.

---

## 2. Shared contracts

### 2.1 Data model (owned by Q-A) — add to `schema.prisma`, one migration `20261130120000_walkin_queue`

```prisma
enum QueueStatus { WAITING ON_HOLD CALLED SEATED CANCELLED NO_SHOW }
enum QueueSource { HOST SELF }
enum QueueMessageKind { TOKEN_CREATED CALLED GRACE_EXTENDED GRACE_REFUSED NO_SHOW CANCELLED STATUS HELP }
enum QueueMessageChannel { WHATSAPP SMS }
enum QueueMessageStatus { QUEUED SENT DELIVERED READ FAILED }

model QueueEntry {
  id              String       @id @default(uuid())
  tenantId        String
  outletId        String
  businessDate    DateTime     @db.Date
  token           String       // "W-014": per outlet per business day, 3 digits min
  publicToken     String       @unique // 32-char random, for the guest status page
  guestName       String
  phoneE164       String?      // "+919876543210"; null when no consent or after retention
  phoneHash       String?      // sha256(phoneE164), for inbound reply lookup
  partySize       Int
  areaId          String?      // preferred area; null = Any
  notes           String?      // max 120
  whatsappConsent Boolean      @default(false)
  source          QueueSource  @default(HOST)
  status          QueueStatus  @default(WAITING)
  quotedMinutes   Int          // ETA quoted at creation
  callCount       Int          @default(0)
  calledAt        DateTime?
  graceUntil      DateTime?    // set on call; extended once by a "5 MIN" reply
  graceExtended   Boolean      @default(false)
  graceAlertedAt  DateTime?    // host alert sent once
  lastReply       String?      // last inbound keyword, e.g. "5 MIN"
  tableId         String?      // set when seated
  tabId           String?      // bar tab opened while waiting
  closedReason    String?
  seatedAt        DateTime?
  closedAt        DateTime?    // seated, cancelled or no-show
  createdById     String?
  createdAt       DateTime     @default(now())
  updatedAt       DateTime     @updatedAt
  messages        QueueMessage[]

  @@unique([outletId, businessDate, token])
  @@index([outletId, status])
  @@index([phoneHash])
  @@index([tenantId])
  @@map("queue_entries")
}

model QueueMessage {
  id           String              @id @default(uuid())
  tenantId     String
  entryId      String?
  entry        QueueEntry?         @relation(fields: [entryId], references: [id], onDelete: SetNull)
  direction    String              // "OUT" | "IN"
  channel      QueueMessageChannel @default(WHATSAPP)
  kind         QueueMessageKind?   // OUT only
  toE164       String?             // OUT; blanked with the entry phone
  body         String              // rendered text (IN: the guest's text)
  locale       String              @default("en")
  status       QueueMessageStatus  @default(QUEUED)
  providerId   String?             // provider message id (status webhooks match on it)
  attempts     Int                 @default(0)
  error        String?
  nextAttemptAt DateTime           @default(now())
  createdAt    DateTime            @default(now())
  updatedAt    DateTime            @updatedAt

  @@index([status, nextAttemptAt])
  @@index([providerId])
  @@index([tenantId, entryId])
  @@map("queue_messages")
}

model QueueConfig {
  outletId    String   @id
  tenantId    String
  config      Json     // QueueConfigValue (2.2)
  updatedById String?
  updatedAt   DateTime @updatedAt
  @@map("queue_configs")
}
```
Add relations on `Outlet`/`Area`/`DiningTable`/`BarTab` only where needed for the includes below. Add
`QueueEntry`, `QueueMessage` and `QueueConfig` to the tenant-scoped model list (the tenancy middleware), like the
Phase 4 guest models.

### 2.2 Config (Q-A) — `modules/queue-config`, `queue-config.types.ts`

```ts
export interface QueueConfigValue {
  enabled: boolean;               // default true
  paused: boolean;                // default false; blocks SELF joins only
  selfJoin: boolean;              // default false
  graceMinutes: number;           // default 10 (1–60)
  autoNoShowAfterMinutes: number; // default 20 (0 = off; else ≥ graceMinutes)
  defaultMinutesPerParty: number; // default 8 (1–60), ETA fallback
  minFillRatio: number;           // default 0.5: party ≥ ceil(seats × ratio) to match a table
  whatsapp: { enabled: boolean };     // default true; the driver is chosen by env (2.5)
  smsFallback: { enabled: boolean };  // default false
  defaultLocale: 'en' | 'ta' | 'hi';  // message language, default 'en'
  monitor: { languages: string[]; promo: string[] }; // default ['en','ta','hi'], 2 promo lines from the board
}
export const DEFAULT_QUEUE_CONFIG: QueueConfigValue;
```
- `GET /queue/config` (`guests.queue` VIEW) → `QueueConfigValue`, merged with the defaults when there's no row.
- `PUT /queue/config` (`admin.settings` EDIT) → validated full object (class-validator DTO), returns the saved value.
- `POST /queue/pause` `{paused:boolean}` (`guests.queue` EDIT) → `QueueConfigValue`.
- `QueueConfigService.get(outletId)` is used by every other queue service.

### 2.3 Pure logic (Q-A) — `modules/queue/queue-math.ts`, 100 % spec coverage

- `queueToken(seq) → "W-001"` (3 digits min); `nextSeqFrom(tokens: string[]) → max+1`.
- `partyGroup(size) → 'A' | 'B' | 'C'` (1–2, 3–4, 5+).
- `shortName("Rahul Sharma") → "Rahul S."`; one word stays as is; trimmed, max 14 chars.
- `normalisePhone(input, defaultCountry='91') → "+91XXXXXXXXXX" | null`: strip spaces/dashes; 10 digits → +91;
  `+` and 11–15 digits accepted; anything else → null.
- `estimateWait({ aheadInGroup, recentSeatings: Date[] /* same group, last 2 h */, now, defaultMinutesPerParty })`:
  - With ≥ 3 recent seatings: `rate` = minutes between the first and last seating ÷ (count − 1).
  - Otherwise: `rate` = `defaultMinutesPerParty`.
  - Result = `(aheadInGroup + 1) × rate`, rounded **up** to 5, clamped to 5–120.
- `matchTable(table: {seats, areaId}, candidates: {id, partySize, areaId, createdAt, status}[], minFillRatio)`
  → best candidate id or null.
  - Eligible: status WAITING (not ON_HOLD/CALLED); `partySize ≤ seats`; `partySize ≥ ceil(seats × minFillRatio)`;
    `areaId` null or equal to the table's.
  - Order: exact area preference before Any, then longest waited (`createdAt` asc), then larger party.
- `parseReply(text) → 'STATUS' | 'CANCEL' | 'LATE' | 'UNKNOWN'`, case-insensitive and trimmed.
  - LATE: `5 MIN`, `5MIN`, `5 MINS`, `LATE`, `5`.
  - CANCEL: `CANCEL`, `STOP`.
  - STATUS: `STATUS`, `WHERE`, `?`.

### 2.4 Queue API (Q-B) — `modules/queue`, all under JWT

`QueueEntryView`:
```json
{ "id": "…", "token": "W-014", "guestName": "Priya M.", "phoneMasked": "98•••••10", "partySize": 2,
  "group": "A", "area": {"id":"…","name":"Rooftop"} , "notes": null, "whatsappConsent": true,
  "source": "HOST", "status": "WAITING", "position": 3, "etaMinutes": 15, "quotedMinutes": 15,
  "waitedMinutes": 22, "callCount": 0, "calledAt": null, "graceUntil": null, "graceOver": false,
  "graceExtended": false, "lastReply": null, "lastMessage": {"kind":"TOKEN_CREATED","status":"DELIVERED","channel":"WHATSAPP"},
  "table": null, "tab": {"id":"…","number":"T-08"}, "createdAt": "…", "seatedAt": null, "closedAt": null }
```
- `area: null` means Any.
- `position` counts within the party group, among WAITING + ON_HOLD + CALLED entries, by `createdAt`. It is null
  once the entry is closed.
- `guestName` is the full name for staff. Monitor and public views use `shortName`.
- `lastMessage` is the latest OUT message (`channel` SMS shows "SMS fallback").

| Method & path | Perm | Body / query | Result | Errors |
|---|---|---|---|---|
| `GET /queue` | VIEW | `?status=active\|called\|on_hold\|seated\|closed&group=A\|B\|C` (active = WAITING+ON_HOLD+CALLED) | `{data: QueueEntryView[]}` today's business date, active by created asc, closed by closedAt desc | — |
| `GET /queue/stats` | VIEW | — | `{waiting, avgWaitMinutes, longestWaitMinutes, seatedToday, noShows}` (avg wait = mean createdAt→seatedAt of today's seated; longest = max waited of active) | — |
| `POST /queue` | EDIT | `{guestName, phone?, partySize(1–30), areaId?, notes?(≤120), whatsappConsent}` | `QueueEntryView` (201) | `GUEST_NAME_REQUIRED`, `PHONE_INVALID`, `CONSENT_REQUIRED` (phone given + whatsapp on but no consent → 400; no phone/no consent is allowed = paper token), `AREA_NOT_FOUND`, `QUEUE_DISABLED` |
| `PATCH /queue/:id` | EDIT | any of `guestName, phone, partySize, areaId, notes` | `QueueEntryView` | `QUEUE_ENTRY_CLOSED` (409) |
| `POST /queue/:id/call` | EDIT | — | `QueueEntryView` | from WAITING/ON_HOLD/CALLED (re-call: callCount+1, graceUntil reset, CALLED message again); else `QUEUE_BAD_STATUS` 409 |
| `POST /queue/:id/hold` · `/resume` | EDIT | — | `QueueEntryView` | hold from WAITING/CALLED; resume ON_HOLD → WAITING |
| `POST /queue/:id/seat` | EDIT | `{tableId}` | `QueueEntryView` | from WAITING/ON_HOLD/CALLED. With a linked open tab → `TabsService.moveToTable` (it claims the table); else `claimTable` FREE/RESERVED→OCCUPIED. `TABLE_OCCUPIED` 409, `TABLE_NOT_FOUND` 404 |
| `POST /queue/:id/no-show` | EDIT | — | `QueueEntryView` + NO_SHOW message | active only |
| `POST /queue/:id/cancel` | EDIT | `{reason?}` | `QueueEntryView` + CANCELLED message | active only |
| `POST /queue/:id/link-tab` | EDIT | `{tabId}` | `QueueEntryView` | tab must be OPEN, same outlet, not on a table: `TAB_NOT_LINKABLE` 409 |
| `POST /queue/:id/print` | EDIT | — | `{printJobId}` | `PrintService` receipt printer, ASCII: outlet, token, name, party, position, ETA, time |
| `GET /queue/:id/messages` | VIEW | — | `{data:[{id,direction,channel,kind,body,status,createdAt}]}` | — |
| `GET /queue/suggestions` | VIEW | — | `{data:[{table:{id,name,seats,area:{id,name}}, entry: QueueEntryView}]}`: one per FREE active table with a match | — |
| `GET /queue/monitor` | `X-Device-Key` (device type TV or KIOSK) **or** JWT with VIEW | — | `MonitorView` (2.7) | `DEVICE_INVALID` 401 |
| `POST /queue/dev/inbound` | EDIT, only when `WHATSAPP_DRIVER=log` and `NODE_ENV!=production` (else 404) | `{phone, text}` | `{handled: 'STATUS'\|'CANCEL'\|'LATE'\|'UNKNOWN', entryId\|null}` | — |

**Token numbering:** inside the create transaction, `nextSeqFrom(today's tokens)`, then insert. On P2002 on the
token index, retry the whole transaction (3 attempts), then `QUEUE_TOKEN_CONFLICT` 409. Same as the tab fix.

**Public guest API (Q-B)** — no auth. Rate limit: 10/min per IP plus 3 joins/hour per phone, using the in-memory
limiter pattern from Phase 4 guest auth. `outletCode` = `Outlet.code`.
- `GET /public/queue/:outletCode` → `{outletName, open, selfJoin, areas:[{id,name}], waitByGroup:{A,B,C}}`.
  `open` = enabled && !paused.
- `POST /public/queue/:outletCode/join` `{guestName, phone, partySize, areaId?, whatsappConsent:true}` →
  `{publicToken, token, position, etaMinutes}`.
  - `SELF_JOIN_OFF` 403, `QUEUE_PAUSED` 403, `PHONE_INVALID`, `CONSENT_REQUIRED`.
  - `ALREADY_IN_QUEUE` 409 if that phone has an active entry today; the response details include its
    `publicToken`.
- `GET /public/queue/entry/:publicToken` → `{outletName, token, status, position, etaMinutes, calledAt, graceUntil}`.
- `POST /public/queue/entry/:publicToken/cancel` → same shape.

### 2.5 Messaging (Q-C) — `modules/queue-messaging`

```ts
export interface MessageProvider { readonly channel: 'WHATSAPP' | 'SMS';
  send(to: string, body: string, opts: { kind: QueueMessageKind; locale: string; vars: Record<string,string> }): Promise<{ providerId: string }>; }
// tokens: QUEUE_WHATSAPP_PROVIDER, QUEUE_SMS_PROVIDER
@Injectable() export class QueueMessagingService {
  /** Called by Q-B inside its transaction: writes QUEUED rows only (no network). */
  enqueue(tx: Prisma.TransactionClient, entry: QueueEntry, kind: QueueMessageKind, vars: Record<string,string>): Promise<void>;
}
```
- **Drivers:** chosen by env `WHATSAPP_DRIVER=log|meta` (default `log`) and `SMS_DRIVER=log` (only `log` this
  phase).
  - `log`: logs the message and returns `log-<uuid>`. It then marks the message DELIVERED after 2 s and READ
    after 5 s, so the UI states can be tested.
  - `meta`: WhatsApp Cloud API `POST https://graph.facebook.com/v20.0/{WHATSAPP_PHONE_NUMBER_ID}/messages`,
    bearer `WHATSAPP_TOKEN`.
    - TOKEN_CREATED / CALLED / NO_SHOW use **template** messages. Names come from env
      `WHATSAPP_TPL_TOKEN_CREATED`, `_CALLED`, `_NO_SHOW`, with the language code from the locale.
    - Replies (STATUS, HELP, GRACE_*, CANCELLED) are session text messages (inside the 24 h window).
- **Templates (text):** `queue-templates.ts`, en / ta / hi, with `{token} {name} {position} {eta} {outlet} {grace}
  {statusUrl}` variables. Tamil and Hindi may be English copies marked TODO. `statusUrl` =
  `${GUEST_APP_BASE_URL}/q/s/{publicToken}`.
- **Sender job:** every 5 s, take up to 20 QUEUED rows with `nextAttemptAt ≤ now`, claim each with an update
  where status=QUEUED, and send.
  - On failure: `attempts+1`, backoff 30 s / 2 min / 10 min. After 3 failures the row is FAILED.
  - If SMS fallback is enabled and the channel was WHATSAPP, enqueue an SMS copy.
  - Skip entries with no phone or no consent (they were never enqueued).
- **Webhook:** `GET /webhooks/whatsapp` (Meta verify: `hub.mode=subscribe`, `hub.verify_token ==
  WHATSAPP_VERIFY_TOKEN` → echo `hub.challenge`). `POST /webhooks/whatsapp`:
  - Verify `X-Hub-Signature-256` HMAC with `WHATSAPP_APP_SECRET` over the **raw body**. Configure raw body for this
    route only, without breaking the global JSON parsing.
  - Status updates → update QueueMessage by `providerId`.
  - Inbound text → `QueueInboundService.handle(phoneE164, text)`.
- **Inbound handling** — `QueueInboundService.handle(phone, text)`, called by the webhook and by the dev endpoint.
  - Find the latest active entry today by `phoneHash`, across tenants: run as system, then set the tenant
    context from the entry.
  - Store an IN message.
  - Keywords (`parseReply`):
    - STATUS → STATUS reply with position and ETA.
    - CANCEL → cancel the entry (via Q-B's `QueueService.cancelBySystem`) and send CANCELLED.
    - LATE → only when status is CALLED and not yet extended: graceUntil += 5 min, graceExtended = true, send
      GRACE_EXTENDED. Otherwise send GRACE_REFUSED.
    - UNKNOWN, or no active entry → HELP.
  - Set `lastReply` and publish `queue.reply`.
- **Q-B ↔ Q-C contract:**
  - Q-B owns `QueueService` and exports `cancelBySystem(entryId)`, `extendGrace(entryId)`, `statusOf(entryId)`.
  - Q-C owns `QueueMessagingService` and `QueueInboundService`.
  - To avoid a circular DI, Q-C imports `QueueModule` with `forwardRef`. Q-B injects only `QueueMessagingService`,
    exported from `QueueMessagingModule`.

### 2.6 Jobs, matching and realtime (Q-B)

- **Queue job** (every 30 s, runAsSystem, per outlet with active entries):
  - (a) CALLED and `graceUntil < now` and no `graceAlertedAt` → a Notification `queue_grace` for users with
    `guests.queue` EDIT on the outlet ("W-002 · grace over"), and set `graceAlertedAt`.
  - (b) CALLED and `calledAt + autoNoShowAfterMinutes < now` (and `> 0`) → NO_SHOW + message.
  - (c) Once a day: blank `phoneE164`/`phoneHash` (entries) and `toE164` (messages) older than 90 days.
- **Match suggestions:** `QueueService.onTableFreed(tableId)` publishes `queue.suggestion` when `matchTable`
  finds a candidate. Call it after commit from:
  - `FloorService.setStatus` when the new status is FREE;
  - wherever orders/payments set a table to FREE (grep `status: 'FREE'` / `TableStatus.FREE`).
  Pass the call through an `@Optional()` injected `QueueHooks` interface, the same pattern as `GuestHooks`, so
  floor/orders don't import the queue module directly. Q-B owns these small hook call-site edits.
- **Realtime events** (outlet room, after commit):
  - `queue.updated {entryId, status}` on every change;
  - `queue.suggestion {tableId, entryId}`;
  - `queue.reply {entryId, keyword}` (published by Q-C).

### 2.7 Monitor view (Q-B)

```json
{ "outletName": "Pegs & Bottles", "now": "…", "languages": ["en","ta","hi"],
  "nowCalling": [{"token":"W-008","name":"Rahul S."}],
  "waiting":    [{"token":"W-011","name":"Vikram","partySize":3,"status":"ON_HOLD","etaMinutes":null},
                 {"token":"W-012","name":"Ananya","partySize":2,"status":"WAITING","etaMinutes":20}],
  "upNext":     [{"token":"W-009","name":"Sana K.","partySize":6}],
  "promo": ["Happy hour at the bar until 8 pm", "Start a bar tab. It moves to your table when you're seated."],
  "selfJoinUrl": "http://…/q/PB01" }
```
- `upNext` = the first 2 WAITING entries by position across groups.
- `waiting` = the other active entries, capped at 12.
- `selfJoinUrl` is null when selfJoin is off.

### 2.8 Frontend contracts (Q-D, Q-E)

- Routes:
  - Staff shell: `/queue` (host desk), `/settings/queue`.
  - Outside the shell, no staff auth:
    - `/queue/monitor` (TV: uses the device key stored by device pairing, same as the kiosk display);
    - `/q/:outletCode` (public join);
    - `/q/s/:publicToken` (public status).
- Nav: "Walk-in queue" under Guests & displays, visible with `guests.queue` ≥ VIEW. The badge shows the active
  count. Settings entry with `admin.settings`.
- Repository: `features/queue/data/queue_repository.dart`. It is an abstract interface with an Http and a Mock
  implementation, selected with `--dart-define=QUEUE_MOCK=true`. It's **owned by Q-D**; Q-E adds its own
  `public_queue_repository.dart` and `monitor_repository.dart`.
- Realtime: refresh on `queue.updated` / `queue.suggestion` / `queue.reply` through `core/realtime`. Poll every
  5 s while disconnected. The monitor polls every 3 s (no device socket this phase).

---

## 3. Workstreams

### Q-A — Data model, config, pure logic, seed (backend)
- Owns:
  - `schema.prisma` (queue models and the relations named in 2.1);
  - migration `20261130120000_walkin_queue`;
  - the tenancy model list;
  - `modules/queue-config/**`;
  - `modules/queue/queue-math.ts` + spec;
  - `prisma/seed.ts` queue section.
- Seed: a QueueConfig for the demo outlet with `selfJoin: true`; 4 demo entries (W-001…W-004, mixed groups and
  areas, consent on, `+91` test numbers); a TV device "Waiting area TV".
- `app.module.ts`: register `QueueConfigModule` only.

### Q-B — Queue service, host + public + monitor APIs, jobs, hooks (backend)
- Owns:
  - `modules/queue/**` (except `queue-math.ts`);
  - `app.module.ts` line for `QueueModule`;
  - the `QueueHooks` call sites in floor/orders/payments (2.6).
- Specs for: token creation and retry, every status transition (allowed and refused), seat with and without a
  tab, position/ETA, suggestions, stats, the job's grace alert and auto no-show, public join limits
  (ALREADY_IN_QUEUE, paused, self-join off).
- Injects `QueueMessagingService.enqueue`. Until Q-C merges, code against the interface in 2.5. The planner
  merges Q-C before running CI.

### Q-C — Messaging: providers, outbox sender, webhook, inbound replies, templates (backend)
- Owns `modules/queue-messaging/**`, the raw-body setup for `/webhooks/whatsapp` (in `main.ts`, minimal edit) and
  `app.module.ts` line for `QueueMessagingModule`.
- Add the env vars to `.env.example`.
- Specs for:
  - the log driver;
  - the meta driver request shape (mock `fetch`);
  - signature verification (valid, invalid, missing);
  - sender claim/backoff/FAILED/SMS fallback;
  - every inbound keyword path, including LATE twice and the unknown number.

### Q-D — Host desk + settings (frontend)
- Owns `features/queue/**` except `presentation/monitor/**` and `presentation/public/**`, plus the router lines for
  `/queue` and `/settings/queue`, the nav entry and the l10n keys prefixed `queue.`.
- Screens:
  - Host desk per `QueueHost`:
    - stats strip;
    - suggestion banner with Call / Pick another;
    - group filter A/B/C and status tabs;
    - table with WhatsApp status and actions, plus row menu for Link tab / Print / Messages;
    - New-token side panel with the validation states from `MobileQueue`;
    - WhatsApp replies feed.
  - Seat dialog listing FREE tables that fit, with the suggested one first.
  - Phone layout: list cards and a full-screen new-token form per `MobileQueue`.
  - Queue settings form for every field of 2.2.
  - The Pause toggle.
- Widget tests: form validation (the 3 errors), suggestion banner → call, status actions per state, mobile layout.

### Q-E — Waiting-area monitor + public join/status (frontend)
- Owns `features/queue/presentation/monitor/**`, `features/queue/presentation/public/**`,
  `features/queue/data/public_queue_repository.dart`, `monitor_repository.dart`, the router lines for the three
  public routes and l10n keys prefixed `queue_public.` / `queue_monitor.`.
- Monitor:
  - TV landscape per `QueueMonitor`: Now calling (large, pulsing highlight), Waiting, Up next, promo panel, clock;
  - language rotation every 15 s through `languages`;
  - QR code of `selfJoinUrl`, drawn in Dart (no external QR service; if no QR package is available, add `qr_flutter`
    to `pubspec.yaml` and list it in your report);
  - "Names are shortened for privacy" footer.
- Public:
  - join form (name, mobile, party size, area, consent), with the `MobileQueue` validation copy;
  - status page with position, ETA, the "Your table is ready" state when CALLED, and Leave queue;
  - the paused and self-join-off states.
- Widget tests: monitor renders all three sections from a fixture; join validation; status page per status.

### Q-F — Integration and QA (planner)
- The planner merges A → C → B → D → E, fixes the seams, makes CI green on the PR, writes
  `docs/phase-5/INTEGRATION.md` with the pilot script (exit test) and known gaps.

---

## 4. Build order (multi-agent)

1. **Wave 1:** Q-A alone (everyone depends on the schema and `queue-math`). Planner reviews, merges into
   `phase-5-walkin-queue`.
2. **Wave 2 (parallel, from the updated branch):** Q-B, Q-C, Q-D, Q-E.
3. **Wave 3:** the planner merges C → B → D → E, pushes, and reads the CI comments. Failures go back to the
   owning agent as a fix brief. Repeat until green.

## 5. Non-functional requirements
- Queue change → host screen < 2 s (realtime), monitor < 3 s (poll).
- Every status transition, token numbering, ETA and matching path has a spec. `queue-math.ts` has 100 %
  coverage.
- Privacy:
  - phones are masked everywhere except the edit form;
  - monitor and public views show short names only;
  - no phone in logs: the log driver prints the masked phone;
  - retention is 90 days.
- No message without consent. Every send is in the outbox with its status.
- Secrets only from env, never stored in `QueueConfig` or returned by the API.

## 6. Decisions (taken by the planner)

| # | Decision |
|---|---|
| D-1 | One queue per outlet per business day (05:00 cut-over, same as tabs). Tokens `W-001…`, unique index + retry. |
| D-2 | Party groups fixed: A 1–2, B 3–4, C 5+. Position and ETA are per group (a party of 2 doesn't wait behind a party of 8). |
| D-3 | ETA = (ahead in group + 1) × recent seating interval for that group (last 2 h, ≥ 3 seatings), else the configured minutes per party; rounded up to 5, 5–120 min. Shown as "about N min". |
| D-4 | Matching suggests, never auto-calls. Eligible: WAITING, fits the seats, fills at least 50 % of them, and wants that area or Any; area match first, then longest wait. |
| D-5 | Grace 10 min from the call. One "5 MIN" reply extends it by 5 min. Host alert at grace end; auto no-show at 20 min (configurable, 0 = off). |
| D-6 | Seating claims the table (FREE/RESERVED → OCCUPIED). It doesn't open an order; the POS opens one as today. A linked bar tab moves to the table with `TabsService.moveToTable`. |
| D-7 | Bar-while-waiting = the host links an existing open counter tab (`link-tab`). Opening the tab stays in the Bar tabs screen. |
| D-8 | WhatsApp via the Meta Cloud API behind a provider interface. Default driver `log` until credentials exist (Q-1). Business-initiated messages use approved templates; replies use session messages. |
| D-9 | SMS fallback: interface + `log` driver only this phase; a real SMS gateway (MSG91/Twilio) later. |
| D-10 | No Redis yet: DB outbox + 5 s sender job, max 3 attempts with backoff. |
| D-11 | Self-join from the monitor QR is off by default, rate-limited, one active entry per phone per day, no OTP (the WhatsApp message itself confirms the number). Pausing blocks self-join only. |
| D-12 | Without consent: no phone stored, no messages; the host prints a paper token. |
| D-13 | Monitor polls every 3 s with a TV/KIOSK device key; a device socket comes with the Display Control Center phase. |
| D-14 | No new persona: `guests.queue` already exists (EDIT for admin/manager/cashier/captain, VIEW for waiter/bartender). Settings need `admin.settings`. |
| D-15 | Phones blanked after 90 days, same as Phase 4 guests. |

**Open (doesn't block the build):**
- **Q-1:** the WhatsApp Business account, phone number ID, token and three approved templates (token created,
  table ready, no-show) are needed to switch `WHATSAPP_DRIVER=meta` for the pilot.
