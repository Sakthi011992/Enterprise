# Phase 6 — Reservations & CRM: implementation plan

Branch: `phase-6-reservations-crm`, stacked on `phase-5-walkin-queue` (PR #10). The PR targets `main` and shows
only Phase 6 once #10 is merged. Builds on Phases 1–5 (`docs/phase-{1..5}/PLAN.md`).
ERP spec: `docs/ERP_REQUIREMENTS.md` §1.7 (CRM & loyalty) and §1.8 (Reservations).

**UI source of truth:**
- `docs/ui-design/project/Customers.dc.html`: Customers & bookings with these tabs:
  - Customers: list, tier/segment filters, edit drawer, visit history, adjust points, erase;
  - Reservations (today);
  - Loyalty tiers.
- `GuestBooking.dc.html`: the public booking page.

The board's Events & tickets, Marketing campaigns, Feedback and House accounts tabs are **not in this phase**
(section 6); hide them.

**Status: READY TO BUILD.** All decisions are in section 6. Nothing blocks the build.

---

## What we are building

**CRM.** Every guest with a phone number becomes a **customer profile**, created either explicitly by staff or
automatically from a reservation or queue entry. When a bill with a customer attached is paid, the profile gains a
**visit**, adds the **spend**, and **earns points**; tiers follow lifetime spend. Staff attach a customer to an
order from the POS by phone or name. The customer can **redeem points** as a payment at the till. Managers
segment customers (tier, birthday this week, not visited in 60 days), adjust points with a reason, import a CSV,
and **erase** a customer on request (DPDP: the profile is anonymised and the history kept).

**Reservations.** Hosts book tables for a date and time; guests can also book online from a public page. The
system offers only the time slots that still have a table that fits, picks the best table, and lets the host
change it or join tables. The guest gets a WhatsApp **confirmation** and a **reminder**, and can reply
**CONFIRM** or **CANCEL**. Shortly before the booking the table shows **Reserved** on the floor plan, and the
walk-in queue stops suggesting it. The host **seats** the party (the tables go Occupied). After the hold time a
party that hasn't come is flagged and then marked **no-show**. A **deposit** taken at booking (cash/UPI/card,
recorded by staff) is **applied to the bill** at payment, without opening the cash drawer.

**Exit test (pilot gate):**
1. Manager sets Loyalty: 2 points per ₹100 on food and soft drinks (not liquor); 1 point = ₹0.25; tiers Member
   0, Silver from ₹50,000, Gold from ₹1,50,000 lifetime spend, with multipliers 1×, 1.25×, 1.5×.
2. Cashier opens an order on T4, taps **Customer**, types 98xxxxxx20 and creates "Anita P" (birthday 22 Nov,
   WhatsApp offers ✓). The bill is ₹2,400 food + ₹1,600 liquor. On payment Anita earns 48 points (food only,
   Member 1×), visits 1, lifetime spend ₹4,000, last visit Today. The Customers list shows her.
3. Next visit: the bill is ₹1,000 food. In the payment dialog **Redeem points** offers up to 48 points
   (₹12, capped at 50 % of the bill). She redeems 40 points (₹10) plus ₹990 cash and earns 19 points
   (₹990 × 2 / 100, floored). Her balance is 48 − 40 + 19 = 27. Refunding that bill reverses both ledger lines.
4. Host → Reservations → New: Arjun N, 98xxxxxx30, 6 guests, Sat 21:30, Rooftop.
   - Only free slots are offered, and R9 (6 seats, Rooftop) is suggested.
   - Deposit ₹1,500 recorded as UPI (rule: from party 6 at ₹250 per person).
   - Status Confirmed. A RES_CONFIRMED WhatsApp is logged, and Arjun's customer profile is created or linked.
5. A guest books on `/book/PB01` for 4 people, Sat 20:00, Indoor, with WhatsApp consent. The booking is
   **Unconfirmed** (deposit "payable at the venue"), and the host sees it. The guest replies "CONFIRM" (dev
   inbound): it becomes Confirmed and the host sees "Replied CONFIRM".
6. 3 hours before, the reminder is logged. 30 min before, R9 shows **Reserved** on the floor plan. A walk-in
   suggestion for R9 is **not** offered, since it is protected for 60 min before a booking.
7. Arjun arrives; the host taps **Seat** and R9 goes OCCUPIED. The POS opens the order on R9. At payment the
   dialog shows "Reservation deposit ₹1,500 available"; applying it pays ₹1,500 of the bill and the cash drawer
   does not open for it.
8. The 20:00 party doesn't come. At 20:15 (hold) the host is alerted; at 20:30 it is auto-marked **No-show**, the
   table is released if it was set to Reserved, and RES_NO_SHOW is logged.
9. Customers → filter **Birthday this week** shows Anita. **Not visited 60 days** and the tier filters work.
   **Adjust points** +100 with reason "Complaint goodwill" writes a ledger line. **Erase** turns her into
   "Erased customer", removes phone, email and birthday, and keeps her visits and spend in reports.
10. Import a CSV of 3 customers (one bad phone): 2 are created and 1 row is reported as an error.

---

## 0. Ground rules (same as Phase 5)

1. Edit only the files your workstream owns (section 3). Anything you need from another workstream goes in your
   report under "Requests"; don't edit their files.
2. Contracts in section 2 are exact (names, paths, JSON keys, methods, error codes). Don't rename them.
3. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can(key, min)`,
   `@CurrentUser()`, `apiError(...)`, `TenantContext`. Mutations run in `repo.transaction`; realtime events go out
   after commit. Background jobs use `setInterval` (off when `NODE_ENV=test`) with `TenantContext.runAsSystem`,
   like `queue.job.ts`.
4. **Reuse, don't fork:**
   - phone handling: `normalisePhone`, `shortName` and the sha256 `phoneHash` in `modules/queue/queue-math.ts`
     (move nothing; import them);
   - table claims: `OrdersRepository.claimTable`;
   - the Phase 5 WhatsApp outbox and inbound handler (`modules/queue-messaging`), extended by R-C (2.6);
   - optional-hook pattern: `QueueHooks` / `GuestHooks`;
   - deposit-without-drawer: the Phase 5 `TAB_DEPOSIT_REFERENCE` approach in `payments/payment-references.ts`;
   - public route + rate-limit pattern: `modules/queue` public controller and `QueueRateLimiter`.
5. Frontend: UI kit `core/ui/ui.dart`, colours from `context.tokens`/`context.ext`, Riverpod repositories with an
   abstract interface plus Http and Mock implementations (`--dart-define=CRM_MOCK=true` /
   `RESERVATIONS_MOCK=true`).
   - **Every new string goes through the ARB layer** (`lib/l10n/app_*.arb`, as Phase 5 did): snake_case keys
     prefixed `crm_` / `res_`, with en/ta/hi (ta/hi = English copy marked `x-untranslated`).
   - Placeholders in order of appearance; curly apostrophes.
   - Don't hand-edit the generated `app_localizations*.dart` (CI regenerates them).
   - Call `tester.pump()` after `enterText` before asserting on enabled buttons.
6. **Git:** each agent works only in its own worktree on its own `phase6/r-<letter>` branch, created by the
   planner. Commit as you go, never push, and write `docs/phase-6/reports/R-<letter>.md` (files changed,
   decisions, deviations, requests, untested).
7. **No toolchain in the agent sandbox:** CI is the compiler. Read the types you use; check every import and every
   Prisma field. Write specs and tests anyway.

---

## 1. Reuse map

| Need | Reuse | New |
|---|---|---|
| Customer phone | `normalisePhone`, sha256 hash (Phase 5) | `Customer.phoneHash` unique per tenant |
| Visit/spend on payment | `PaymentsService.settle` → paid transition (where `tabs.onOrderPaid` is called) | `CrmHooks.onOrderPaid(tx, orderId)` (optional) |
| Refund reversal | payments refund path | `CrmHooks.onPaymentRefunded(tx, …)` |
| Points as payment | `PaymentMethod` enum + `settle` lines | enum value `LOYALTY` |
| Deposit on bill | `payment-references.ts` (`TAB_DEPOSIT_REFERENCE`, no drawer) | `RESERVATION_DEPOSIT_REFERENCE` |
| Reserved tables | `TableStatus.RESERVED`, `claimTable(['FREE','RESERVED'])` | job sets RESERVED, releases on no-show/cancel |
| Walk-in protection | `QueueService.onTableFreed` + `matchTable` | skip tables with a booking within `protectForWalkInMinutes` |
| WhatsApp | Phase 5 outbox, sender, webhook, inbound | `reservationId` on messages, RES_* kinds, CONFIRM keyword |
| Public page | Phase 5 public queue controller, rate limiter, outlet by code | `/public/reservations/...` |

---

## 2. Shared contracts

### 2.1 Data model (owned by R-A) — one migration `20261201100000_reservations_crm`

```prisma
enum CustomerSource { STAFF POS RESERVATION QUEUE IMPORT GUEST_QR }
enum LoyaltyEntryType { EARN REDEEM ADJUST REVERSE }
enum ReservationStatus { UNCONFIRMED CONFIRMED SEATED COMPLETED CANCELLED NO_SHOW }
enum ReservationSource { HOST PHONE ONLINE }
enum DepositStatus { NONE REQUIRED PAID APPLIED REFUNDED FORFEITED }
// PaymentMethod gains: LOYALTY
// QueueMessageKind gains: RES_CONFIRMED RES_REMINDER RES_CANCELLED RES_NO_SHOW RES_CONFIRM_ACK

model Customer {
  id                String         @id @default(uuid())
  tenantId          String
  name              String
  phoneE164         String?
  phoneHash         String?
  email             String?
  birthday          DateTime?      @db.Date   // year may be 2000 when unknown; month/day drive segments
  notes             String?        // preferences, max 500
  tierKey           String         @default("MEMBER")
  pointsBalance     Int            @default(0)
  visits            Int            @default(0)
  lifetimeSpend     Decimal        @db.Decimal(12, 2) @default(0)
  lastVisitAt       DateTime?
  consentWhatsapp   Boolean        @default(false) // marketing offers; service messages follow the booking/queue consent
  consentSms        Boolean        @default(false)
  consentEmail      Boolean        @default(false)
  consentUpdatedAt  DateTime?
  source            CustomerSource @default(STAFF)
  erasedAt          DateTime?
  createdById       String?
  createdAt         DateTime       @default(now())
  updatedAt         DateTime       @updatedAt
  ledger            LoyaltyEntry[]
  reservations      Reservation[]
  orders            Order[]

  @@unique([tenantId, phoneHash])
  @@index([tenantId, lastVisitAt])
  @@index([tenantId, tierKey])
  @@map("customers")
}

model LoyaltyEntry {
  id          String           @id @default(uuid())
  tenantId    String
  customerId  String
  customer    Customer         @relation(fields: [customerId], references: [id], onDelete: Cascade)
  type        LoyaltyEntryType
  points      Int              // signed: EARN/ADJUST(+) positive, REDEEM negative, REVERSE either
  orderId     String?
  paymentId   String?
  reason      String?          // required for ADJUST
  createdById String?
  createdAt   DateTime         @default(now())

  @@index([customerId, createdAt])
  @@index([orderId])
  @@map("loyalty_entries")
}

model Reservation {
  id               String            @id @default(uuid())
  tenantId         String
  outletId         String
  customerId       String?
  customer         Customer?         @relation(fields: [customerId], references: [id], onDelete: SetNull)
  publicToken      String            @unique
  guestName        String
  phoneE164        String?
  phoneHash        String?
  whatsappConsent  Boolean           @default(false)
  partySize        Int
  startAt          DateTime
  endAt            DateTime
  areaId           String?
  occasion         String?           // "Birthday", "Anniversary", free text ≤ 40
  notes            String?           // ≤ 200
  status           ReservationStatus @default(CONFIRMED)
  source           ReservationSource @default(HOST)
  depositStatus    DepositStatus     @default(NONE)
  depositAmount    Decimal?          @db.Decimal(12, 2)
  depositMethod    PaymentMethod?
  depositReference String?
  depositOrderId   String?           // order the deposit was applied to
  confirmedAt      DateTime?
  reminderSentAt   DateTime?
  holdAlertedAt    DateTime?
  lastReply        String?
  seatedAt         DateTime?
  closedAt         DateTime?
  closedReason     String?
  createdById      String?
  createdAt        DateTime          @default(now())
  updatedAt        DateTime          @updatedAt
  tables           ReservationTable[]

  @@index([outletId, startAt])
  @@index([outletId, status])
  @@index([phoneHash])
  @@index([tenantId])
  @@map("reservations")
}

model ReservationTable {
  reservationId String
  reservation   Reservation @relation(fields: [reservationId], references: [id], onDelete: Cascade)
  tableId       String
  @@id([reservationId, tableId])
  @@index([tableId])
  @@map("reservation_tables")
}

model CrmConfig {          // per tenant
  tenantId    String   @id
  config      Json     // CrmConfigValue (2.2)
  updatedById String?
  updatedAt   DateTime @updatedAt
  @@map("crm_configs")
}

model ReservationConfig {  // per outlet
  outletId    String   @id
  tenantId    String
  config      Json     // ReservationConfigValue (2.2)
  updatedById String?
  updatedAt   DateTime @updatedAt
  @@map("reservation_configs")
}
```
- `Order` gains `customerId String?` (relation `customer Customer? @relation(..., onDelete: SetNull)`) plus an
  index.
- `QueueMessage` gains `reservationId String?` (index; plain id, no FK, so messages survive deletion).
- All new models are added to the tenant-scoped list. `ReservationTable` has no `tenantId`; it is reached only
  through `Reservation`, so check how the tenancy extension treats join models and follow that.
- **Permissions:** add catalog keys:
  - `crm.customers` ("Customers & loyalty", Guests & displays);
  - `crm.loyalty` ("Adjust points & loyalty rules");
  - `reservations` ("Reservations").
  The migration inserts the catalog rows and the default persona grants:

| persona | crm.customers | crm.loyalty | reservations |
|---|---|---|---|
| admin, manager | EDIT | EDIT | EDIT |
| cashier, captain | EDIT | VIEW | EDIT |
| waiter, bartender | VIEW | NONE | VIEW |

  Other personas get no grant. Use the real persona keys from the Phase 1 migration.

### 2.2 Config (R-A) — `modules/crm-config` and `modules/reservation-config`

```ts
export interface LoyaltyTier { key: string; name: string; minLifetimeSpend: number; multiplier: number }
export interface CrmConfigValue {
  loyalty: {
    enabled: boolean;            // default true
    earnPointsPer100: number;    // default 2 (0–100)
    earnOnLiquor: boolean;       // default false
    pointValue: number;          // ₹ per point, default 0.25 (0.01–10)
    minRedeemPoints: number;     // default 20
    maxRedeemPercent: number;    // default 50 (1–100) of the bill's amount due
    tiers: LoyaltyTier[];        // default MEMBER 0 ×1, SILVER 50000 ×1.25, GOLD 150000 ×1.5; first tier must be 0; keys unique, ascending spend
  };
  segments: { lapsedDays: number };  // default 60
}
export interface ReservationConfigValue {
  enabled: boolean;                 // default true
  onlineBooking: boolean;           // default false
  slotMinutes: 15 | 30 | 60;        // default 30
  durationMinutes: number;          // default 120 (30–360)
  holdMinutes: number;              // default 15 after startAt
  autoNoShowAfterMinutes: number;   // default 30 after startAt (0 = off; else ≥ holdMinutes)
  reserveTableBeforeMinutes: number;// default 30: FREE table → RESERVED
  protectForWalkInMinutes: number;  // default 60: walk-in suggestions skip tables booked within this window
  openingHours: { day: 0|1|2|3|4|5|6; open: string; close: string }[]; // "18:00"/"01:00" (close < open = after midnight); default every day 18:00–01:00
  lastBookingBeforeCloseMinutes: number; // default 60
  maxPartyOnline: number;           // default 10
  maxDaysAhead: number;             // default 30
  depositFromParty: number;         // default 6 (0 = never)
  depositPerPerson: number;         // default 250 (₹)
  reminderHoursBefore: number;      // default 3 (0 = off)
  freeCancelHoursBefore: number;    // default 4 (shown to guests; informational this phase)
}
```
- `GET /crm/config` (`crm.customers` VIEW), `PUT /crm/config` (`crm.loyalty` EDIT).
- `GET /reservations/config` (`reservations` VIEW), `PUT /reservations/config` (`admin.settings` EDIT).
- Both validate the full object and merge defaults. Services expose `get(tenantId)` / `get(outletId)`.

### 2.3 Pure logic (R-A) — 100 % spec coverage

`modules/crm/loyalty-math.ts`:
- `tierFor(lifetimeSpend, tiers) → LoyaltyTier`: the highest tier whose `minLifetimeSpend ≤ spend`.
- `earnPoints({ eligibleAmount, earnPointsPer100, multiplier }) → Int`:
  `floor(eligibleAmount × earnPointsPer100 / 100 × multiplier)`.
- `eligibleAmount({ lines: {amount, isLiquor}[], earnOnLiquor, paidByPoints, total })`:
  1. base = the sum of line amounts (all lines if `earnOnLiquor`, else non-liquor only);
  2. scale base by (`total − paidByPoints`) ÷ `total` (no points on the redeemed part);
  3. round to 2 decimals.
- `maxRedeemable({ balance, amountDue, pointValue, maxRedeemPercent, minRedeemPoints }) → {points, value}`:
  - `points = min(balance, floor(amountDue × maxRedeemPercent / 100 / pointValue))`;
  - 0 when below `minRedeemPoints`;
  - `value = points × pointValue` rounded to 2 decimals.
- `reverseFor({ earned, redeemed, refundRatio })` → the points to take back (rounded half up) and to give back,
  for a partial/full refund.
- Segments: `birthdayInWeek(birthday, today, tz)` (Mon–Sun week of `today`, any year, Feb 29 → Feb 28 in
  non-leap years); `isLapsed(lastVisitAt, today, days)`.

`modules/reservations/reservation-math.ts`:
- `slotsFor(date, cfg, tz) → Date[]`: slot starts from opening to close − `lastBookingBeforeCloseMinutes`, every
  `slotMinutes`. A close past midnight belongs to the opening day.
- `overlaps(aStart, aEnd, bStart, bEnd)`: half-open intervals.
- `fitTables(partySize, areaId|null, tables: {id, seats, areaId, active}[], busyTableIds: Set<string>) →
  string[] | null`:
  - the **single** free table with the fewest seats ≥ partySize, preferring the requested area (else any area);
  - else null (the host joins tables manually; auto-join is out of scope).
- `slotAvailability(date, partySize, areaId, cfg, tables, reservations, tz) → {start, available}[]`: a slot is
  available when `fitTables` finds a table with no overlapping active reservation (UNCONFIRMED / CONFIRMED /
  SEATED) for `[start, start + durationMinutes)`.
- `depositFor(partySize, cfg) → number` (0 below `depositFromParty`).
- `parseReservationReply(text) → 'CONFIRM' | 'CANCEL' | 'STATUS' | 'UNKNOWN'`:
  - CONFIRM: `CONFIRM`, `YES`, `Y`, `OK`;
  - CANCEL / STATUS: same words as the queue.

### 2.4 CRM API (R-B) — `modules/crm`

`CustomerView`:
```json
{ "id":"…","name":"Anita P","phoneMasked":"98•••••20","email":null,"birthday":"2000-11-22","notes":null,
  "tier":{"key":"SILVER","name":"Silver"},"pointsBalance":1240,"visits":14,"lifetimeSpend":"62300.00",
  "lastVisitAt":"…","consent":{"whatsapp":true,"sms":false,"email":false},"source":"POS","erased":false,"createdAt":"…" }
```
- Staff never see the full phone; it is only sent, not returned.
- `phoneMasked` uses the Phase 5 masking.

| Method & path | Perm | Body / query | Result | Errors |
|---|---|---|---|---|
| `GET /crm/customers` | crm.customers VIEW | `?q=&tier=&segment=birthday_week\|lapsed&page=&pageSize=` (q matches name or the last 4+ phone digits; page size ≤ 100; sort lastVisitAt desc, nulls last) | `{data: CustomerView[], total}` | — |
| `GET /crm/customers/lookup` | VIEW | `?phone=` (full number; normalised and hashed) | `CustomerView` or 404 `CUSTOMER_NOT_FOUND` | `PHONE_INVALID` |
| `POST /crm/customers` | EDIT | `{name, phone?, email?, birthday?, notes?, consent?:{whatsapp,sms,email}}` | `CustomerView` 201 | `CUSTOMER_EXISTS` 409 (same phone; details `{id}`), `PHONE_INVALID`, `NAME_REQUIRED` |
| `PATCH /crm/customers/:id` | EDIT | same fields, optional | `CustomerView` | `CUSTOMER_ERASED` 409 |
| `GET /crm/customers/:id` | VIEW | — | `CustomerView & {visitsRecent:[{orderId, invoiceNumber, paidAt, total, pointsEarned, pointsRedeemed}] (last 20), reservationsUpcoming:[ReservationView]}` | — |
| `GET /crm/customers/:id/ledger` | VIEW | — | `{data:[{id,type,points,orderId,reason,createdAt,createdBy}]}` | — |
| `POST /crm/customers/:id/points` | crm.loyalty EDIT | `{points (≠0, ±100000), reason (3–120)}` | `CustomerView` | `POINTS_NEGATIVE_BALANCE` 409 |
| `POST /crm/customers/:id/erase` | crm.loyalty EDIT | `{confirm:"ERASE"}` | `CustomerView` (name "Erased customer", phone/email/birthday/notes null, consent false, `erasedAt`) | `CONFIRM_REQUIRED` |
| `POST /crm/customers/import` | EDIT | multipart `file` (CSV, ≤ 2 MB, ≤ 5000 rows; headers `name,mobile,email,birthday,whatsapp_consent,sms_consent,email_consent`; birthday `YYYY-MM-DD` or `DD-MM`) | `{created, updated, errors:[{row, code}]}`. Existing phone → update the empty fields only | `CSV_INVALID` |
| `PUT /orders/:id/customer` | sales.orders.take | `{customerId \| null}` | the order view (existing shape plus `customer:{id,name,tier,pointsBalance}\|null`) | `ORDER_CLOSED` 409 |
| `GET /orders/:id/loyalty` | sales.payments.take | — | `{customerId, balance, redeemable:{points,value}, pointValue}`, or `{customerId:null}` | — |

**Payments integration (R-B owns these edits in `payments/`):**
- Payment line `{method: 'LOYALTY', amount, points}`.
- Inside `settle`:
  - the order must have a customer;
  - `points` must equal `amount / pointValue` (±0.01) and must not exceed `maxRedeemable` computed in the same
    transaction (lock the customer row: `SELECT … FOR UPDATE` via `$queryRaw`, or a guarded decrement
    `updateMany where pointsBalance ≥ points`);
  - write REDEEM, decrement the balance;
  - LOYALTY never opens the drawer.
- Errors: `LOYALTY_NO_CUSTOMER`, `LOYALTY_INSUFFICIENT`, `LOYALTY_OVER_LIMIT` (400/409).
- **On the paid transition:** `CrmHooks.onOrderPaid(tx, orderId)`, next to `tabs.onOrderPaid`. If the order has
  a customer:
  - `visits+1`; `lifetimeSpend += grandTotal − paidByPoints`; `lastVisitAt = paidAt`;
  - tier recomputed;
  - EARN by `earnPoints(eligibleAmount…, tier multiplier before this order)` when loyalty is enabled and points
    > 0.
  - Liquor lines are identified the way the excise/stock modules identify liquor (find the existing product flag
    or category; document it).
- **Refunds:** `CrmHooks.onRefund(tx, orderId, refundRatio)` writes REVERSE lines via `reverseFor` and reduces
  `lifetimeSpend`. Visits are kept.
- **Auto-link** `CrmService.findOrCreateByPhone(tx, {tenantId, name, phoneE164, source})`, used by R-C
  (reservations) and called from the queue's create (R-B owns that one-line edit in `queue.service.ts`). It
  creates the profile with consent false (service consent is not marketing consent) or returns the existing one;
  it never changes names.
- Guest QR orders: when the guest session has a verified phone, attach the existing customer by phoneHash on order
  creation, without creating one.

### 2.5 Reservations API (R-C) — `modules/reservations`

`ReservationView`:
```json
{ "id":"…","guestName":"Arjun N","phoneMasked":"98•••••30","partySize":6,"startAt":"…","endAt":"…",
  "area":{"id":"…","name":"Rooftop"},"tables":[{"id":"…","name":"R9","seats":6}],"occasion":null,"notes":null,
  "status":"CONFIRMED","source":"HOST","deposit":{"status":"PAID","amount":"1500.00","method":"UPI","required":"1500.00"},
  "customer":{"id":"…","name":"Arjun N","tier":"MEMBER"},"whatsappConsent":true,"lastReply":null,
  "lastMessage":{"kind":"RES_CONFIRMED","status":"DELIVERED"},"holdOver":false,"createdAt":"…" }
```

| Method & path | Perm | Body / query | Result | Errors |
|---|---|---|---|---|
| `GET /reservations` | VIEW | `?date=YYYY-MM-DD` (outlet business day) or `?from=&to=`; `&status=` | `{data: ReservationView[]}` by startAt | — |
| `GET /reservations/availability` | VIEW | `?date=&partySize=&areaId=` | `{slots:[{start, available, suggestedTables:[{id,name,seats}]}], depositRequired}` | — |
| `POST /reservations` | EDIT | `{guestName, phone?, partySize(1–50), startAt, areaId?, tableIds?, occasion?, notes?, whatsappConsent, deposit?:{amount, method, reference?}, status?:'CONFIRMED'\|'UNCONFIRMED'}` | `ReservationView` 201. No `tableIds` → `fitTables` (null = no tables; allowed for host bookings, flagged "needs tables") | `SLOT_CLOSED` (outside hours), `TABLE_CONFLICT` 409 (details: table ids), `PHONE_INVALID`, `CONSENT_REQUIRED`, `PARTY_SIZE_INVALID` |
| `PATCH /reservations/:id` | EDIT | any of the create fields (time/party/table changes re-check conflicts) | `ReservationView` | `RESERVATION_CLOSED` 409 |
| `POST /reservations/:id/confirm` | EDIT | — | `ReservationView` (+ RES_CONFIRMED if not yet sent) | from UNCONFIRMED only |
| `POST /reservations/:id/seat` | EDIT | `{tableIds?}` (default: assigned tables) | `ReservationView`; claims each table `['FREE','RESERVED']`→OCCUPIED in one transaction | `TABLE_OCCUPIED` 409 (details: table id) |
| `POST /reservations/:id/complete` | EDIT | — | SEATED → COMPLETED (also automatic when the seated tables' orders are paid; optional, see D-9) | — |
| `POST /reservations/:id/cancel` | EDIT | `{reason?, deposit?: 'REFUNDED'\|'FORFEITED'}` | `ReservationView` + RES_CANCELLED | active only |
| `POST /reservations/:id/no-show` | EDIT | `{deposit?: 'FORFEITED'\|'REFUNDED'}` (default FORFEITED) | `ReservationView` + RES_NO_SHOW | — |
| `POST /reservations/:id/deposit` | EDIT | `{amount, method:'CASH'\|'UPI'\|'CARD', reference?}` | `ReservationView` (status PAID) | `DEPOSIT_ALREADY_PAID` |
| `POST /reservations/:id/remind` | EDIT | — | `ReservationView` (+ RES_REMINDER now) | needs phone + consent |
| `GET /orders/:id/reservation-deposit` | sales.payments.take | — | `{reservationId, amount}` for a PAID deposit of a reservation SEATED on this order's table today, else `{reservationId:null}` | — |

- **Deposit on the bill (R-C owns the payments edit):** a payment line `{method: <depositMethod>, amount,
  reference: RESERVATION_DEPOSIT_REFERENCE}`.
  - Inside settle: the reservation must be PAID with `amount ≤` the deposit; mark it APPLIED with
    `depositOrderId`.
  - Like `TAB_DEPOSIT_REFERENCE`, it **never opens the drawer** and counts in day-close totals as its original
    method.
  - The deposit cash was physically taken at booking. Record a `CashMovement`/paid-in for cash deposits **if**
    the cash-drawer module has a paid-in concept; otherwise list this in the report as a known gap.
- **Customer link:** on create (and on phone change) call `CrmService.findOrCreateByPhone` (source RESERVATION).
- **Public API** (no auth, rate-limited like the Phase 5 public queue):
  - `GET /public/reservations/:outletCode?date=&partySize=&areaId=` →
    `{outletName, onlineBooking, areas, slots:[{start, available}], depositRequired, freeCancelHoursBefore,
    maxPartyOnline, maxDaysAhead}`.
  - `POST /public/reservations/:outletCode` `{guestName, phone, partySize, startAt, areaId?, occasion?,
    whatsappConsent:true}` → `{publicToken, status:'UNCONFIRMED', startAt, depositRequired}`.
    - Errors: `ONLINE_BOOKING_OFF` 403, `SLOT_UNAVAILABLE` 409, `PARTY_TOO_LARGE`, `TOO_FAR_AHEAD`.
    - Max 2 active online bookings per phone.
  - `GET /public/reservations/booking/:publicToken` and `POST …/cancel`.
- **Jobs (every 60 s):**
  - (a) reminder at `startAt − reminderHoursBefore` (once, consent only);
  - (b) at `startAt − reserveTableBeforeMinutes`, assigned FREE tables → RESERVED (never touch OCCUPIED/CLEANING);
  - (c) at `startAt + holdMinutes`, alert hosts (Notification `reservation_hold`, once);
  - (d) at `startAt + autoNoShowAfterMinutes`, NO_SHOW + release RESERVED tables back to FREE (only tables this
    booking reserved and that no other booking needs now);
  - (e) cancel/no-show also release.
- **Walk-in protection:** `ReservationsService.protectedTableIds(outletId, now) → Set<string>` (tables of active
  bookings starting within `protectForWalkInMinutes`). The queue's suggestion code skips them; R-C owns the edit
  in `queue.service.ts` `onTableFreed`/`suggestions` via an `@Optional()` injected `ReservationHooks`.
- **Realtime:** `reservation.updated {reservationId, status}` (outlet room).

### 2.6 Messaging extension (R-C) — in `modules/queue-messaging`

- `QueueMessagingService.enqueueReservation(tx, reservation, kind, vars)`: same rules as `enqueue` (phone +
  consent + WhatsApp enabled), with `reservationId` set and `entryId` null.
- Templates in en/ta/hi for RES_CONFIRMED, RES_REMINDER, RES_CANCELLED, RES_NO_SHOW, RES_CONFIRM_ACK:
  - variables: `{name} {date} {time} {party} {outlet} {deposit} {statusUrl}`;
  - `statusUrl` = `${GUEST_APP_BASE_URL}/book/s/{publicToken}`.
  - Meta template env names: `WHATSAPP_TPL_RES_CONFIRMED`, `WHATSAPP_TPL_RES_REMINDER`.
- **Inbound routing:** for a phone with an **active queue entry today** → queue handling (unchanged). Else, with
  an active reservation starting within the next 24 h → `parseReservationReply`:
  - CONFIRM: UNCONFIRMED → CONFIRMED, send RES_CONFIRM_ACK;
  - CANCEL: cancel, deposit untouched, the host decides;
  - STATUS: send the booking details.
  Else → HELP. Store `lastReply` and publish `reservation.updated`.
- The sender's variable rebuild handles reservation rows (it currently reads only queue entries).

### 2.7 Frontend contracts (R-D, R-E)

- Routes (staff shell):
  - `/customers`: tabs Customers | Reservations | Loyalty tiers (one screen; Reservations tab content owned by
    R-E);
  - `/customers/:id`;
  - `/reservations`: a deep link to the Reservations tab;
  - `/settings/reservations`.
- Public, outside the shell: `/book/:outletCode` and `/book/s/:publicToken`.
- Nav: "Customers & bookings" under Guests & displays, visible with `crm.customers` VIEW or `reservations` VIEW.
  The badge shows today's unconfirmed bookings.
- Repositories:
  - `features/crm/data/crm_repository.dart` (R-D);
  - `features/reservations/data/reservations_repository.dart` and `public_booking_repository.dart` (R-E).
- **POS changes (R-D):**
  - the order screen gets a **Customer** chip: search by phone/name, quick-create, remove; it shows the tier and
    points;
  - the payment dialog gets **Redeem points** (uses `GET /orders/:id/loyalty`, adds a LOYALTY line) and a
    **Reservation deposit** chip (uses `GET /orders/:id/reservation-deposit`, adds the deposit line with the
    reference). R-D owns the payment dialog; R-E doesn't touch it.
- **Floor plan (R-E):** a RESERVED table shows the booking time and name ("21:30 · Arjun · 6"). The table menu
  gets "Seat reservation" when a booking is assigned to it within the hour.

---

## 3. Workstreams

### R-A — Data model, permissions, configs, pure logic, seed (backend)
- Owns:
  - `schema.prisma` changes (2.1) and migration `20261201100000_reservations_crm`;
  - the permission catalog + persona grants (also the frontend permission key list, if one exists — find it);
  - the tenancy model list;
  - `modules/crm-config/**`, `modules/reservation-config/**`;
  - `modules/crm/loyalty-math.ts` + spec, `modules/reservations/reservation-math.ts` + spec;
  - the seed section;
  - the `app.module.ts` lines for the two config modules.
- Seed:
  - CrmConfig defaults, plus ReservationConfig with `onlineBooking: true` for the demo outlet;
  - 4 customers matching the board (Vikram S Gold, Anita P Silver, Rahul S Member, plus one with a birthday this
    week relative to the seed date) with ledger lines that sum to their balances;
  - 3 reservations today matching the board (20:00 Birthday · Kavya 12 on two tables, 21:30 Arjun N 6 deposit
    paid, 22:00 Match night group 8 unconfirmed with no tables);
  - idempotent.

### R-B — CRM backend: customers, loyalty, POS + payments integration
- Owns:
  - `modules/crm/**` (except `loyalty-math.ts`);
  - the `app.module.ts` line for `CrmModule`;
  - in `payments/`: the LOYALTY line handling and the `CrmHooks` calls (paid + refund);
  - in `orders/`: `PUT /orders/:id/customer`, `GET /orders/:id/loyalty`, the `customer` field on the order view,
    guest-QR auto-attach;
  - the one-line `findOrCreateByPhone` call in `queue.service.ts` create.
- Specs:
  - CRUD, lookup, segments, CSV import (good/bad rows, update-empty-only), erase;
  - adjust points (negative balance refused);
  - earn on paid (liquor excluded/included, multiplier, redeemed part excluded);
  - redeem (limits, concurrency guard, no drawer);
  - refund reversal.

### R-C — Reservations backend + messaging extension
- Owns:
  - `modules/reservations/**` (except `reservation-math.ts`);
  - the `app.module.ts` line;
  - the RESERVATION_DEPOSIT edit in `payments/`;
  - `GET /orders/:id/reservation-deposit` (in the reservations module, not orders);
  - the `ReservationHooks` call in `queue.service.ts` suggestions;
  - the messaging extension in `modules/queue-messaging/**` (2.6);
  - `.env.example` additions.
- **Coordinate:** R-B also edits `payments.service.ts` and `queue.service.ts`. Keep your edits in separate,
  clearly commented blocks: R-B adds LOYALTY handling and CrmHooks; you add the deposit reference. The planner
  resolves textual conflicts.
- Specs: availability and slots (past midnight), fitTables use, create with/without tables, conflicts, every
  status transition, seat multi-table claim, deposit apply (no drawer, amount cap, APPLIED), each job step
  (reminder once, RESERVED only on FREE, hold alert once, auto no-show releases only its tables), walk-in
  protection, public booking limits, inbound CONFIRM/CANCEL/STATUS routing (queue first).

### R-D — CRM frontend + POS customer & payments
- Owns:
  - `features/crm/**`;
  - the shell screen `/customers` (tab scaffold, Customers tab, Loyalty tiers tab); Reservations tab content is
    R-E's widget `ReservationsTab`, imported from `features/reservations/presentation/reservations_tab.dart` — use
    a placeholder until merged and note it;
  - `/customers/:id`;
  - the POS customer chip;
  - the payment dialog changes (Redeem points + Reservation deposit chip; call R-E's `reservations_repository`
    method `depositForOrder(orderId)` — the contract is 2.5 `GET /orders/:id/reservation-deposit`; implement the
    call in your own crm repository file if needed, to avoid a dependency);
  - the nav entry + badge;
  - the router lines for `/customers*`;
  - the `crm_` ARB keys.
- Screens per the Customers board:
  - list with tier/segment filters and search;
  - edit drawer (name, mobile, birthday, tier read-only, points balance, preferences, consent toggles);
  - visit history, adjust points dialog (reason required), erase confirm (type ERASE);
  - CSV import dialog with a result summary;
  - Loyalty tiers & rules settings (CrmConfigValue).
- Widget tests: list filters, edit validation, adjust points, erase confirm, POS chip search/create, redeem points
  capped, deposit chip adds a line.

### R-E — Reservations frontend + public booking page
- Owns:
  - `features/reservations/**` (including `ReservationsTab`, used by R-D's screen);
  - the router lines for `/reservations`, `/settings/reservations`, `/book/:outletCode`, `/book/s/:publicToken`
    (public routes exempt from login, like `/q/...`);
  - the floor plan RESERVED label + "Seat reservation" (minimal edits in `features/floor/**`);
  - the `res_` ARB keys.
- Screens:
  - Reservations tab: date picker; today's list per the board (time, guest, party, tables, deposit, status,
    actions: confirm/seat/cancel/no-show/remind/edit);
  - New/edit reservation side panel with live availability slots for date + party + area, suggested tables, a
    multi-table picker, deposit section shown when required, consent;
  - a timeline/day view is optional (skip if time is short; note it);
  - reservation settings form (ReservationConfigValue, opening hours editor);
  - public booking page per GuestBooking (date, guests, area, slot grid with full slots struck out, name,
    mobile, occasion, consent; the deposit note says "payable at the venue" when required; button "Request
    booking"; ONLINE_BOOKING_OFF state);
  - booking status page with cancel.
- Widget tests: slot grid (full slots disabled), form validation, status actions per state, public page states.

### R-F — Integration & QA (planner)
- Merge order: A → B → C → D → E. Fix the seams, get CI green, write `docs/phase-6/INTEGRATION.md` with the pilot
  script.

---

## 4. Build order
1. **Wave 1:** R-A alone. The planner reviews, merges, and pushes; CI must be green, including the drift check.
2. **Wave 2 (parallel):** R-B, R-C, R-D, R-E from the updated branch.
3. **Wave 3:** the planner integrates; CI failures go back to the owning agent as fix briefs until green.

## 5. Non-functional requirements
- Points and money: `Decimal` in the DB, 2-decimal rounding at the edges, integer points; no float sums for money
  in services (use Prisma `Decimal` or integer paise).
- Every ledger change is in `loyalty_entries`; `pointsBalance` always equals the sum of the customer's ledger
  (spec-checked in the R-B tests and seed).
- Concurrency:
  - double booking is impossible: the table-conflict check and insert happen in one transaction with
    `SELECT … FOR UPDATE` on the involved `dining_tables` rows, or an equivalent guard;
  - points can't go negative under concurrent redeems.
- Privacy:
  - phones are masked in every view;
  - erase anonymises the customer (and their reservations' name/phone) and keeps the financial history;
  - marketing consent is separate from service messages.
- Booking response < 300 ms for availability on 100 tables.

## 6. Decisions (taken by the planner)

| # | Decision |
|---|---|
| D-1 | One customer per tenant per phone (phone optional for walk-up profiles). Profiles are tenant-wide; reservations are per outlet. |
| D-2 | Profiles are auto-created from reservations and queue entries (service relationship), always with marketing consent **off**. Guest QR orders only attach existing profiles. |
| D-3 | Tiers by **lifetime spend** (not points), recomputed on each paid order, never downgraded automatically this phase. |
| D-4 | Earn: 2 points per ₹100 of eligible spend × tier multiplier; **liquor excluded by default** (state excise rules on liquor promotions); no points on the part paid with points. |
| D-5 | Redeem as a payment method `LOYALTY`: 1 point = ₹0.25, minimum 20 points, at most 50 % of the bill. Refunds reverse proportionally. |
| D-6 | No points expiry this phase (needs a scheduled job and a guest notice; next CRM iteration). |
| D-7 | Erase = anonymise in place (name "Erased customer", PII nulled, consent off, `erasedAt`); orders, ledger and spend stay for accounting. |
| D-8 | Reservations: single best-fit table auto-assigned; the host can pick several tables (joined). Auto-joining tables needs adjacency data the floor plan lacks. |
| D-9 | A seated reservation auto-completes when all its tables' orders are paid, if simple via the paid hook; otherwise the host taps Complete. R-C decides and reports. |
| D-10 | Deposits are recorded by staff (cash/UPI/card) and applied to the bill as a payment with a reference (no drawer). **No online payment** this phase (Razorpay phase). Online bookings needing a deposit say "payable at the venue". |
| D-11 | Online bookings are created **Unconfirmed**; the guest confirms by replying CONFIRM or the host confirms. Host bookings default to Confirmed. |
| D-12 | Tables go RESERVED 30 min before; walk-in suggestions skip tables booked within 60 min; hold 15 min; auto no-show at 30 min, which releases tables and forfeits the deposit by default (the host can choose refund). |
| D-13 | WhatsApp reuses the Phase 5 outbox (the `queue_messages` table gains `reservationId`); renaming it to a generic name waits for the campaigns phase. Inbound replies route to an active queue entry first, then to a booking in the next 24 h. |
| D-14 | Out of scope (hidden tabs): events & tickets / cover charge, marketing campaigns, feedback, house accounts (they need accounts receivable — Accounting phase), points expiry, birthday auto-offers. |
| D-15 | New permissions `crm.customers`, `crm.loyalty`, `reservations` with the persona grants in 2.1. |
