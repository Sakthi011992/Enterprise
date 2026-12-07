# Phase 10 — Online channels: implementation plan

Branch: `phase-10-online-channels` from `main` (Phases 1–9 merged). ERP spec: `docs/ERP_REQUIREMENTS.md` §1.9
("QR ordering, aggregators, own ordering, menu boards"). QR ordering shipped in Phase 4. Menu boards belong to the
Display Control Center phase.

**UI source of truth:**
- `docs/ui-design/project/Menu.dc.html`: per-product channel checkboxes "QR menu · Kiosk · Delivery apps".
- `Orders.dc.html`: orders list with type "Delivery · App" and payment "Online · Paid".
- `TabletOps.dc.html`: "Turning an item off hides it on POS, QR menu, kiosk and delivery apps at once."
- `Errors.dc.html`: "Delivery app menu sync failed for 4 items (missing images). Fix items."
- Screens without a board design (Online orders board, channel settings, channel menu, settlements, public ordering
  page) follow the existing kit and the nearest screen:
  - KDS for the live board;
  - Guest ordering settings for channel settings;
  - Outlet prices for the channel menu;
  - Accounting for settlements;
  - the public booking page `/book/:outletCode` for the public ordering page.

**Status: READY TO BUILD.** All decisions are in section 6. Nothing blocks the build.

---

## What we are building

**Swiggy and Zomato orders straight into the POS**, through **UrbanPiper**, the integration layer used by Indian POS
vendors. Swiggy and Zomato don't give individual POS products a public API; UrbanPiper relays orders from both (and
others) to a POS webhook. It also takes status updates, menu publishes and item and store toggles back.
- A **Mock provider** behind the same interface, plus an in-app **simulator**, lets the whole flow run without
  UrbanPiper credentials (pilot, demos, CI).
- A direct Swiggy/Zomato driver can be added later behind the same interface.

**Online orders board (POS):**
- New orders ring on every POS screen, with a countdown to accept.
- **Accept** (with prep time) creates a normal POS order and fires the KOT/BOT to the kitchen. **Reject** needs a
  reason code.
- **Food ready** is set by hand or automatically when the kitchen bumps every ticket.
- **Dispatched:** rider details for our own delivery; the rider status comes from the platform for theirs.
- **Completed** settles the POS order.
- Each order has a timeline of every status change, pushed to the platform with retries.

**Channel menu:**
- Per channel, the products listed for delivery (product flag "Delivery apps").
- A channel price markup (e.g. Swiggy +10 %, rounded to ₹5) and per-item channel prices.
- Food type (veg / non-veg / egg) and image checks before publishing.
- **Publish menu** to the platforms.
- **86 and back** toggles the item on every platform automatically. **Pause store** (busy) for N minutes.
- A **sync log** shows every outbound call and its result.

**Own online ordering** (`/o/:outletCode`, public, no app needed):
- menu, cart, phone OTP;
- pickup or delivery (by pincode), ASAP or scheduled;
- pay at pickup, cash on delivery or UPI on delivery (online payment comes in the payments phase);
- a tracking page plus WhatsApp updates;
- orders land on the same board.

**Tax done right:**
- Aggregator orders are restaurant services supplied through an e-commerce operator. The **platform pays the 5 %
  GST** (CGST Act §9(5), since 1 Jan 2022) and issues the customer's invoice, so the POS records them **without
  GST**, marked "GST paid by e-commerce operator (§9(5))", and issues no tax invoice.
- Own online orders are ordinary restaurant sales: GST and our own invoice.

**Money:**
- Aggregator orders are paid by method **AGGREGATOR** into an aggregator receivable.
- **Settlements:** the platform's weekly payout entered with commission, GST on commission, TDS and other deductions.
  It posts a journal and shows the difference against the orders in the period.
- **Channel sales report:** orders, net sales, cancellations, commission and net realisation per channel.

**Exit test (pilot gate):**
1. Settings → Online channels (Main outlet):
   - Swiggy and Zomato use the **Mock** provider. Swiggy has markup +10 % rounded to ₹5, auto-accept off,
     accept-within 3 min and prep 20 min.
   - Own ordering is on: pickup + delivery to pincodes 641002 and 641004, delivery fee ₹40, free above ₹1,000,
     minimum order ₹200, packaging ₹20 per order, prep 20 min, delivery 30 min.
2. Channel menu (Swiggy):
   - Chicken Biryani ₹380 → **₹420**, Paneer Butter Masala ₹340 → **₹375**;
   - liquor is never listed;
   - Chocolate Brownie is flagged "missing image";
   - Publish → the sync log shows the job SENT (Mock).
3. Simulate a Swiggy order:
   - 2 × Chicken Biryani at ₹420 + 1 × Paneer Butter Masala at ₹375 = ₹1,215, packaging ₹30, a merchant-funded
     discount ₹50 → **₹1,195**;
   - partner delivery; instructions "less spicy".
   - The POS rings with a banner on the POS screen.
   - **Accept** with prep 25 min → POS order `SWG-…`, type DELIVERY, source AGGREGATOR, items at the channel prices,
     **tax ₹0** with the §9(5) note, total ₹1,195.
   - The KOT prints with "SWIGGY #… · less spicy". Status ACKNOWLEDGED is pushed (Mock).
4. The kitchen bumps both tickets → FOOD_READY pushed.
   - A simulated rider status shows "Rider arrived" → **Handed over** → DISPATCHED.
   - A simulated platform "Completed" → the POS order is paid by AGGREGATOR ₹1,195 and closed.
5. 86 Paneer Butter Masala → an item-disable job for Swiggy and Zomato appears in the sync log. Back in stock →
   enable.
   - Pause store 30 min → a store-off job; it resumes by itself.
6. Simulate a Zomato order containing an unknown item ref → the order shows **Needs attention: 1 item not matched**.
   Accept is blocked until the line is mapped to a product or the order is rejected (reason `invalid_item`).
7. Own ordering on a phone at `/o/MAIN`:
   - 2 × Paneer Butter Masala → delivery to 641004 → OTP by WhatsApp (log driver) → cash on delivery;
   - quote: ₹680 + packaging ₹20 + delivery ₹40 = ₹740 + GST 5 % ₹37 = **₹777**;
   - pincode 641035 → "We don't deliver there yet".
   - Placed → the tracking page shows *Placed*.
   - Staff accept → WhatsApp "accepted, ready by 8:40 pm" → ready → Dispatched (rider Ravi, 98xxxxxx10) → Delivered,
     with cash collected recorded → a POS invoice with GST.
8. Settlement (Accounting → Settlements → Swiggy, this week):
   - expected ₹1,195 from 1 completed order;
   - entered: commission ₹263.00, GST on commission ₹47.34, TDS ₹12.00, payout ₹872.66;
   - the difference is ₹0.00 → Post → Dr Bank 872.66, Dr Aggregator commission 263.00, Dr GST input (CGST 23.67 +
     SGST 23.67), Dr TDS receivable 12.00 / Cr Aggregator receivable (Swiggy) 1,195.00.
9. Reports → Channels: Swiggy 1 order ₹1,195, own 1 order ₹777, commission 22.0 %, net realisation 73.0 %.
   Day close shows a channel split, and the AGGREGATOR tender goes to the aggregator receivable.

---

## 0. Ground rules (as in Phases 5–9)

1. Edit only the files your workstream owns (section 3). Put cross-workstream needs in your report under
   "Requests".
2. Contracts in section 2 are exact (names, paths, JSON keys, methods, error codes).
3. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can`,
   `@CurrentUser()`, `apiError`, `TenantContext`. Mutations run in `repo.transaction`.
   - Cross-module calls go through `@Optional()` hooks in a `@Global()` module (pattern: `crm-hooks.ts`,
     `accounting-hooks.ts`), bound on init.
   - Pass `tenantId` explicitly on creates of new models (they are not in `TenantScopedDelegate` unless M-A-style
     registration is done; check `TENANT_MODELS`).
   - Realtime via `outletEvent(outletId, …)`.
4. Dates: business dates in the **outlet's** timezone (`businessDateFor`, `zonedInstant`). Opening hours are outlet
   local and may cross midnight.
5. Money: `Decimal`, half-up to 2 dp per line. Journals via `LedgerService.post` (balanced, idempotent on
   (source, sourceId)), dated like GRNs (a locked date moves to the next open date).
6. **External calls never run inside a DB transaction.** They go through the `channel_sync_jobs` outbox and the
   worker (section 2.4).
7. **Webhooks:**
   - return 2xx fast;
   - store first, process after;
   - be idempotent on the external id (platforms retry);
   - never trust amounts for anything but the aggregator order record.
8. Frontend:
   - kit `core/ui/ui.dart`; colours from tokens;
   - repositories: abstract + Http + Mock (`--dart-define=ONLINE_MOCK=true`);
   - every string through ARB with snake_case keys, prefix `onl_` (N-F) or `ord_` (N-G); ta/hi = English copies
     marked `x-untranslated`; don't edit the generated `app_localizations*.dart`.
9. **Frontend traps (these failed CI in earlier phases):**
   - `AppButton` never shrinks its label (use Wrap or full width);
   - `ListTile` on decorated cards needs `Material(type: MaterialType.transparency)`;
   - wide tables need ~1000 px, so use cards below that and give tests a big surface;
   - `ensureVisible` before tapping scrolled items;
   - `tester.pump()` after `enterText`;
   - helper files import `flutter_test`; put `tapKey`-style helpers in **your own** helper file and commit it;
   - don't mutate `const` mock lists;
   - import riverpod whole (`show AsyncValue` hides `.when`);
   - unique key prefixes per widget;
   - `ref.listen` for data loaded elsewhere;
   - never `results?.add(await showX())`;
   - toasts replace each other, and a visible toast can **cover a bottom bar's buttons**: in tests, pump 5 s
     before tapping a bottom button after a toast;
   - `const ValueKey('x-${id}')` is not const, so drop `const` with interpolation;
   - a collection-`if` covers one element only.
10. **TypeScript traps:**
    - `Promise.resolve([])` infers `never[]`;
    - interactive-transaction clients (`tx.model.create`) are strictly typed: pass `tenantId` and cast to
      `Prisma.XUncheckedCreateInput` when needed;
    - spec helpers returning grant maps need explicit types;
    - fake repos in specs must apply the same filters as the real repository;
    - shared fixtures must be copied per test.
11. **Git:** each agent works only in its own worktree on its own `phase10/n-<letter>` branch, commits as it goes,
    never pushes, and writes `docs/phase-10/reports/N-<letter>.md`.
12. **No toolchain in the agent sandbox** (npm registry unreachable): CI is the compiler. Read every type you use.
    Write specs and tests anyway. **Commit early and often:** a usage limit can stop you mid-task.

---

## 1. Reuse map

| Need | Reuse | New |
|---|---|---|
| Orders, KOT | `OrdersService.create/addItems/send`, KDS tickets and bump, print routing | `OrdersService.createExternal` (prices and tax mode from the channel) |
| Menu | `Product`, `ProductVariant`, `ModifierGroup.showOn`, outlet prices (`effectivePrice`), per-outlet 86 (`ProductOutlet`), `adjustPrice` | `Product.channels`, `Product.foodType`, `OnlineChannelItem` |
| Public pages | `/public/reservations/:outletCode` pattern, `GuestRateLimiter`, verification providers | `/public/order/**` |
| WhatsApp | Phase 5 outbox `queue_messages`, templates, log/meta drivers | kinds `ONLINE_OTP`, `ONLINE_UPDATE` |
| Webhooks | `rawBody: true`, the WhatsApp webhook controller pattern | `/webhooks/channels/:provider/:token` |
| Payments, day close | `PaymentsService`, `DayClose` totals, accounting day-close posting by tender | `PaymentMethod.AGGREGATOR`, channel split |
| Ledger | `LedgerService.post`, chart system keys | 5 accounts, `JournalSource.AGGREGATOR_SETTLEMENT` |
| CRM | `Customer` by phone, consent | link own-order customers |

---

## 2. Shared contracts

### 2.1 Data model (owned by N-A) — migration `20261219100000_online_channels`

```prisma
enum ChannelKind { SWIGGY ZOMATO OWN }
enum ChannelProvider { URBANPIPER MOCK NONE }        // OWN uses NONE
enum OnlineFulfilment { DELIVERY PICKUP }
enum OnlineDeliveredBy { PARTNER SELF }              // PARTNER = platform rider; own orders are SELF
enum OnlineOrderStatus { PLACED ACKNOWLEDGED FOOD_READY DISPATCHED COMPLETED CANCELLED }
enum OnlinePaymentMode { PREPAID_PLATFORM PAY_AT_PICKUP CASH_ON_DELIVERY UPI_ON_DELIVERY }
enum CancelledBy { RESTAURANT CUSTOMER PLATFORM }
enum SyncJobKind { ORDER_STATUS MENU_PUBLISH ITEM_TOGGLE STORE_TOGGLE }
enum SyncJobStatus { PENDING SENT CONFIRMED FAILED }
enum SettlementStatus { DRAFT POSTED VOID }

model OnlineChannel {
  id                 String          @id @default(uuid())
  tenantId           String
  outletId           String
  kind               ChannelKind
  provider           ChannelProvider @default(MOCK)
  enabled            Boolean         @default(false)
  storeRefId         String?         // our store id at the provider (location_ref_id); default outlet code
  autoAccept         Boolean         @default(false)
  autoAcceptUserId   String?         // cashier recorded on auto-accepted orders (required when autoAccept)
  acceptWithinSec    Int             @default(180)
  prepMinutes        Int             @default(20)
  autoReadyOnBump    Boolean         @default(true)
  priceMarkupPercent Decimal         @db.Decimal(5, 2) @default(0)
  priceRounding      String          @default("NONE") // NONE | NEAREST_1 | NEAREST_5 | NEAREST_10
  hours              Json?           // [{ day: 0..6, open: "11:00", close: "23:30" }] outlet local; close < open = past midnight
  pausedUntil        DateTime?
  // OWN only
  pickupEnabled      Boolean         @default(true)
  deliveryEnabled    Boolean         @default(false)
  deliveryPincodes   String[]        @default([])
  deliveryFee        Decimal         @db.Decimal(10, 2) @default(0)
  freeDeliveryAbove  Decimal?        @db.Decimal(10, 2)
  minOrder           Decimal         @db.Decimal(10, 2) @default(0)
  packagingCharge    Decimal         @db.Decimal(10, 2) @default(0)  // per order, OWN only (platforms send their own)
  deliveryMinutes    Int             @default(30)
  scheduleDays       Int             @default(0) // 0 = ASAP only; n = up to n days ahead
  lastMenuPublishAt  DateTime?
  createdAt          DateTime        @default(now())
  updatedAt          DateTime        @updatedAt
  @@unique([outletId, kind])
  @@index([tenantId])
  @@map("online_channels")
}

model ChannelCredential {          // per tenant and provider; secrets encrypted (secret-box, AES-256-GCM, env CHANNEL_SECRET_KEY)
  id            String          @id @default(uuid())
  tenantId      String
  provider      ChannelProvider
  username      String?
  apiKeyEnc     String?         // "v1:<iv>:<tag>:<cipher>" base64
  bizId         String?
  webhookToken  String          @unique // random 32 bytes hex; part of the webhook URL
  updatedAt     DateTime        @updatedAt
  @@unique([tenantId, provider])
  @@map("channel_credentials")
}

model OnlineChannelItem {          // no row = listed (if the product is on DELIVERY) at the channel price
  channelId String
  productId String
  variantId String   @default("")  // "" = the product itself
  tenantId  String
  price     Decimal? @db.Decimal(12, 2)
  listed    Boolean  @default(true)
  @@id([channelId, productId, variantId])
  @@map("online_channel_items")
}

model OnlineOrder {
  id               String            @id @default(uuid())
  tenantId         String
  outletId         String
  channelId        String
  kind             ChannelKind
  externalId       String            // provider order id (UrbanPiper order id); OWN: our number
  platformOrderId  String?           // Swiggy/Zomato order id (ext_platforms[0].id)
  displayNumber    String            // "SWG-4821", "ZOM-7712", "W-0012"
  status           OnlineOrderStatus @default(PLACED)
  fulfilment       OnlineFulfilment  @default(DELIVERY)
  deliveredBy      OnlineDeliveredBy @default(PARTNER)
  paymentMode      OnlinePaymentMode @default(PREPAID_PLATFORM)
  ecoTax           Boolean           @default(false) // true for SWIGGY/ZOMATO: GST paid by the operator (§9(5))
  customerName     String?
  customerPhone    String?
  address          Json?             // { line1, line2, landmark, pincode, city, lat, lng }
  instructions     String?
  scheduledFor     DateTime?
  lines            Json              // OnlineLine[] (2.2)
  needsAttention   Boolean           @default(false) // any line unmatched
  subtotal         Decimal           @db.Decimal(12, 2)
  packaging        Decimal           @db.Decimal(12, 2) @default(0)
  deliveryFee      Decimal           @db.Decimal(12, 2) @default(0)
  discount         Decimal           @db.Decimal(12, 2) @default(0) // merchant-funded
  platformDiscount Decimal           @db.Decimal(12, 2) @default(0) // platform-funded, info only
  tax              Decimal           @db.Decimal(12, 2) @default(0)
  total            Decimal           @db.Decimal(12, 2) // what the restaurant earns before commission
  prepMinutes      Int?
  readyBy          DateTime?
  orderId          String?           @unique // the POS order, set on accept
  customerId       String?
  publicToken      String?           @unique // OWN tracking link
  otp              String?           // platform pickup OTP (shown on the KOT)
  riderName        String?
  riderPhone       String?
  riderStatus      String?           // free text from the platform: "assigned", "arrived", "picked_up"…
  acceptedAt       DateTime?
  acceptedById     String?
  readyAt          DateTime?
  dispatchedAt     DateTime?
  completedAt      DateTime?
  cancelledAt      DateTime?
  cancelledBy      CancelledBy?
  cancelReason     String?           // reason code (2.3)
  rawPayload       Json?
  createdAt        DateTime          @default(now())
  updatedAt        DateTime          @updatedAt
  events           OnlineOrderEvent[]
  @@unique([channelId, externalId])
  @@index([outletId, status])
  @@index([outletId, createdAt])
  @@map("online_orders")
}

model OnlineOrderEvent {
  id            String   @id @default(uuid())
  onlineOrderId String   // cascade
  kind          String   // "PLACED" | "STATUS" | "RIDER" | "NOTE" | "SYNC_FAILED" | "MAPPED"
  fromStatus    String?
  toStatus      String?
  actorId       String?  // null = platform/system
  message       String?
  createdAt     DateTime @default(now())
  @@index([onlineOrderId, createdAt])
  @@map("online_order_events")
}

model ChannelSyncJob {
  id            String        @id @default(uuid())
  tenantId      String
  outletId      String
  channelId     String
  kind          SyncJobKind
  onlineOrderId String?
  payload       Json
  status        SyncJobStatus @default(PENDING)
  attempts      Int           @default(0)
  nextAttemptAt DateTime      @default(now())
  referenceId   String?       // provider reference for async callbacks
  lastError     String?
  response      Json?
  createdAt     DateTime      @default(now())
  updatedAt     DateTime      @updatedAt
  @@index([status, nextAttemptAt])
  @@index([channelId, createdAt])
  @@index([referenceId])
  @@map("channel_sync_jobs")
}

model AggregatorSettlement {
  id              String           @id @default(uuid())
  tenantId        String
  outletId        String
  channelId       String
  number          String           // "AST-0001" (DocumentNumberRepository key "AST")
  periodFrom      DateTime         @db.Date
  periodTo        DateTime         @db.Date
  payoutDate      DateTime         @db.Date
  reference       String?          // UTR / statement id
  ordersCount     Int
  expected        Decimal          @db.Decimal(14, 2) // Σ completed aggregator orders' total in the period (computed)
  commission      Decimal          @db.Decimal(14, 2)
  commissionGst   Decimal          @db.Decimal(14, 2) @default(0)
  tds             Decimal          @db.Decimal(14, 2) @default(0)
  otherDeductions Decimal          @db.Decimal(14, 2) @default(0)
  otherNote       String?
  adjustments     Decimal          @db.Decimal(14, 2) @default(0) // + extra paid by platform (e.g. refunds of penalties)
  payout          Decimal          @db.Decimal(14, 2)
  difference      Decimal          @db.Decimal(14, 2) // payout − (expected − commission − gst − tds − other + adjustments)
  status          SettlementStatus @default(DRAFT)
  postedAt        DateTime?
  createdById     String
  createdAt       DateTime         @default(now())
  updatedAt       DateTime         @updatedAt
  @@unique([tenantId, number])
  @@index([channelId, periodFrom])
  @@map("aggregator_settlements")
}
```

**Changes to existing models:**
- `Product`:
  - `channels String[] @default(["POS","QR","KIOSK"])` (`DELIVERY` = delivery apps and own online ordering);
  - `foodType String?` (`VEG` | `NON_VEG` | `EGG`).
  The migration adds `DELIVERY` to every active **non-liquor** product that has a category and price > 0, so a
  tenant starts with its food menu online-ready but unpublished: channels are created disabled.
- `ModifierGroup.showOn` accepts `DELIVERY` (no migration needed; existing values stay).
- `Order`:
  - `channelId String?`, `onlineOrderId String? @unique`, `ecoTax Boolean @default(false)`;
  - `OrderSource` + `AGGREGATOR`, `ONLINE`.
- Other enums:
  - `PaymentMethod` + `AGGREGATOR`;
  - `QueueMessageKind` + `ONLINE_OTP`, `ONLINE_UPDATE`;
  - `JournalSource` + `AGGREGATOR_SETTLEMENT`.

**Chart additions** (as in Phase 9: `default-chart.ts` + migration insert; next free code in the same hundred if
taken):

| Code | Name | Type | systemKey |
|---|---|---|---|
| 1080 | Aggregator receivable | ASSET | AGGREGATOR_RECEIVABLE |
| 1210 | TDS receivable | ASSET | TDS_RECEIVABLE |
| 4910 | Delivery & packaging charges | INCOME | DELIVERY_CHARGES |
| 6140 | Aggregator commission | EXPENSE | EXP_AGGREGATOR_COMMISSION |
| 6150 | Aggregator other deductions | EXPENSE | EXP_AGGREGATOR_OTHER |

### 2.2 Pure logic (N-A) — `modules/online/online-math.ts`, 100 % spec coverage

```ts
type OnlineLine = {
  ref: string;                 // external item ref (= our productId, or "<productId>:<variantId>")
  productId: string | null;    // null = unmatched
  variantId: string | null;
  name: string; qty: number; unitPrice: string; total: string;
  modifiers: { ref: string; modifierOptionId: string | null; name: string; price: string; qty: number }[];
  note: string | null;
  unmatchedReason: 'UNKNOWN_ITEM' | 'UNKNOWN_OPTION' | 'NOT_ON_CHANNEL' | 'LIQUOR' | null;
};
channelPrice(outletPrice: Decimal, markupPercent: Decimal, rounding, override: Decimal | null): Decimal   // override wins; else adjustPrice(outletPrice, markup, rounding)
itemRef(productId, variantId | null): string ; parseItemRef(ref): { productId; variantId | null }
canTransition(from: OnlineOrderStatus, to: OnlineOrderStatus, deliveredBy, kind): boolean
  // PLACED→ACKNOWLEDGED|CANCELLED; ACKNOWLEDGED→FOOD_READY|CANCELLED; FOOD_READY→DISPATCHED|CANCELLED(SELF only);
  // DISPATCHED→COMPLETED|CANCELLED(SELF only); COMPLETED/CANCELLED terminal.
  // Restaurant cancel of an aggregator PARTNER order only up to ACKNOWLEDGED.
aggregatorTotals(lines, packaging, merchantDiscount): { subtotal; total }      // total = Σ line totals + packaging − merchantDiscount
ownQuote(input: { lines: {unitPrice, qty, modifiers[]}[], mode, pincode|null, channel }, taxRate: Decimal):
  { subtotal; packaging; deliveryFee; taxable; tax; total; errors: ('MIN_ORDER'|'PINCODE'|'DELIVERY_OFF'|'PICKUP_OFF')[] }
  // packaging = channel.packagingCharge; deliveryFee = 0 when subtotal ≥ freeDeliveryAbove; tax = taxable × rate (food GST, 5 %)
isOpen(hours, pausedUntil, now: Date, timezone): { open: boolean; reason: 'PAUSED'|'CLOSED'|null; opensAt: string|null }
slotTimes(now, timezone, prepMinutes, deliveryMinutes, scheduleDays, hours): string[]  // 15-min ASAP+schedule slots inside hours
secondsLeftToAccept(createdAt, acceptWithinSec, now): number   // ≥ 0
settlementExpected(orders: {total}[]): Decimal
settlementDifference(s: { expected, commission, commissionGst, tds, otherDeductions, adjustments, payout }): Decimal
gstSplitHalf(amount): { cgst; sgst }   // odd paisa to SGST
realisation(net: Decimal, commission+deductions: Decimal): { commissionPercent: string|null; realisationPercent: string|null }
```

Exit numbers must be specs:
- 380 → 420 and 340 → 375 (+10 %, NEAREST_5);
- 1,215 + 30 − 50 = 1,195;
- own quote 680 + 20 + 40 → tax 37 → 777;
- free delivery at ≥ 1,000;
- the settlement difference is 0 for 1,195 / 263 / 47.34 / 12 / 872.66;
- GST split 23.67 + 23.67;
- realisation 263 / 1,195 = 22.0 %, 872.66 / 1,195 = 73.0 %;
- hours crossing midnight.

### 2.3 Provider interface (N-B) — `modules/online/providers/*`

```ts
interface ChannelProviderDriver {
  readonly provider: 'URBANPIPER' | 'MOCK';
  pushOrderStatus(ctx, job: { externalId; status: 'Acknowledged'|'Food Ready'|'Dispatched'|'Completed'|'Cancelled'; reasonCode?; prepMinutes?; riderName?; riderPhone?; message? }): Promise<SyncResult>;
  publishMenu(ctx, payload: MenuPayload): Promise<SyncResult>;           // categories, items, option_groups, options; liquor never included
  toggleItems(ctx, job: { storeRefId; itemRefs: string[]; optionRefs: string[]; enable: boolean; turnOnAt?: number }): Promise<SyncResult>;
  toggleStore(ctx, job: { storeRefId; enable: boolean }): Promise<SyncResult>;
}
type SyncResult = { ok: true; referenceId?: string; response?: unknown } | { ok: false; retry: boolean; error: string; response?: unknown };
```

**UrbanPiper driver** (host from env `URBANPIPER_BASE_URL`, default `https://pos-int.urbanpiper.com`; header
`Authorization: apikey <username>:<apiKey>` and `X-UPR-Biz-Id`):
- status: `PUT /external/api/v1/orders/:externalId/status/` with `{ new_status, message, reason_code, extra: { prep_time_mins, rider_name, rider_phone } }`;
- menu: `POST /external/api/v1/inventory/locations/:storeRefId/`;
- items: `POST /hub/api/v1/items/` with `{ location_ref_id, item_ref_ids, option_ref_ids, action: 'enable'|'disable', turn_on_at }`;
- store: the store toggle endpoint from their docs.

Rules:
- 2xx → ok; 429 / 5xx / network → retry; other 4xx → no retry.
- An `err_order_already_in_status` response is ok.

**Mock driver:** always ok with `referenceId = "mock-<uuid>"`.

**Cancel reason codes** (used everywhere): `item_out_of_stock`, `store_closed`, `store_busy`, `rider_not_available`,
`out_of_delivery_radius`, `connectivity_issue`, `total_mismatch`, `invalid_item`, `option_out_of_stock`,
`invalid_option`, `unspecified`.

### 2.4 Aggregator integration (N-B) — channels, credentials, webhooks, ingestion, sync worker, simulator

**Channels** (`online.manage`):
- `GET /online/channels` → `{ data: Channel[] }` for the current outlet. All fields, money as strings; credentials
  never included.
- `POST /online/channels` creates one `{ kind, provider }` (409 `CHANNEL_EXISTS`).
- `PATCH /online/channels/:id` updates any section 2.1 config field. Validations:
  - `AUTO_ACCEPT_USER_REQUIRED`;
  - `HOURS_INVALID`;
  - `PINCODE_INVALID` (6 digits);
  - OWN-only fields refused on others: `FIELD_NOT_FOR_CHANNEL`.
- `POST /online/channels/:id/pause` `{ minutes }` (`online.orders` EDIT) → sets `pausedUntil`, queues STORE_TOGGLE
  off. The worker queues "on" when the pause expires.
- `POST /online/channels/:id/resume`.

**Credentials** (`online.manage`, `@CompanyScope()`):
- `GET /online/credentials/:provider` → `{ provider, username, bizId, hasApiKey, webhookUrl }`, where
  `webhookUrl = <PUBLIC_API_URL>/webhooks/channels/<provider>/<webhookToken>`.
- `PUT` `{ username, apiKey?, bizId }` (the api key is write-only).
- `POST /online/credentials/:provider/rotate-webhook`.

**Webhooks** (public, `POST /webhooks/channels/urbanpiper/:token`, an unknown token → 404). One URL handles every
UrbanPiper event and discriminates on the body:
- **order relay** (`order.details` present) → ingest;
- **status change** (`new_state` present) → apply: `Completed` → COMPLETED (the platform completed it),
  `Cancelled` / `customer_cancelled` → CANCELLED by PLATFORM / CUSTOMER, `Dispatched` → DISPATCHED;
- **rider status** → `riderName/riderPhone/riderStatus` + event;
- **callbacks** for menu, item and store jobs (`reference_id`) → job CONFIRMED or FAILED, with per-platform messages
  kept in `response`.
- Unknown bodies are logged and get 200.

**Ingest** (idempotent on `(channelId, externalId)`):
- Channel = the one whose `storeRefId` = `order.store.merchant_ref_id` and `kind` from
  `details.channel` / `ext_platforms[0].name` (`swiggy` | `zomato`, else ignored with a log).
- Map items: `merchant_id` → `parseItemRef`; options `merchant_id` → `ModifierOption.id` or a variant ref.
  `unmatchedReason` covers: unknown item or option, product not on `DELIVERY` or unlisted for the channel, liquor.
- Amounts from the payload: line `price` × `quantity`, packaging = Σ `charges[].value` (order and item level),
  merchant discount = Σ discounts with `is_merchant_discount`, platform discount = the rest.
- Set `ecoTax = true`, `deliveredBy` from `delivery_type` (`partner` → PARTNER, else SELF),
  `displayNumber = SWG-|ZOM-` + the last 4 of the platform order id, and `otp` from `ext_platforms[0].extras.order_otp`.
- Save, add a `PLACED` event, emit realtime `online.order` `{ id, status, displayNumber, kind }`, and create a
  Notification for `online.orders` holders.
- Respond `{ order_ref_id: <OnlineOrder.id> }`.
- Then, if the channel has `autoAccept` and nothing is unmatched, call `OnlineOrdersService.accept` (N-C) as
  `autoAcceptUserId`, through the hook `OnlineHooks.onPlaced`.

**Sync worker** (`ChannelSyncWorker`, `@Interval(5000)`):
- Picks `PENDING` jobs with `nextAttemptAt ≤ now` (batch 20, `FOR UPDATE SKIP LOCKED`) and calls the driver.
- Ok → SENT, or CONFIRMED when there's no async callback (status pushes and Mock).
- Retry → backoff 10 s, 30 s, 2 m, 10 m, 30 m, then FAILED. On FAILED, add a `SYNC_FAILED` event to the order and
  emit `online.sync` with a Notification.
- Respect provider limits:
  - menu publish no more than 1 per 5 s per tenant;
  - item toggles up to 400 refs per job.
- A job enqueue API is used by the other workstreams: `ChannelSyncService.enqueue(tx, { channelId, kind, onlineOrderId?, payload })`.

**Menu:**
- `GET /online/channels/:id/menu` → `{ items: [{ productId, variantId, name, category, outletPrice, channelPrice, override: string|null, listed, foodType, hasImage, problems: ('NO_IMAGE'|'NO_FOOD_TYPE'|'NO_CATEGORY'|'LIQUOR')[] }], summary: { listed, problems } }`.
- `PUT /online/channels/:id/menu` `{ changes: [{ productId, variantId?, price?: string|null, listed? }] }`.
- `POST /online/channels/:id/publish` → builds the payload (non-liquor products with `DELIVERY`, listed, channel
  prices; categories; modifier groups with `DELIVERY` in `showOn` as option groups) and enqueues MENU_PUBLISH.
  - Refuses `MENU_HAS_PROBLEMS` (with `details.items`) unless `force: true`, which skips the problem items.
- **86 hook:** when a product's `ProductOutlet.is86` changes at an outlet (manual or auto), enqueue ITEM_TOGGLE for
  every enabled aggregator channel of that outlet. N-B binds a listener through
  `OnlineHooks.onAvailabilityChanged(outletId, productIds, available)`; N-B adds the single call in
  `products.service.ts` and `stock-ledger.service.ts` (one line each).

**Sync log:** `GET /online/sync-jobs?channelId=&status=&from=` → `{ data: [{ id, kind, status, attempts, lastError, createdAt, updatedAt, onlineOrder: {id, displayNumber}|null }] }`.
`POST /online/sync-jobs/:id/retry` (`online.manage`).

**Simulator** (`online.manage`; refused with 403 `SIMULATOR_DISABLED` when the channel's provider isn't MOCK):
- `POST /online/simulate/order` `{ channelId, items?: [{ ref, qty, price? }], packaging?, merchantDiscount?, instructions?, deliveredBy? }`
  → builds an UrbanPiper-shaped payload and runs the **same ingest** code (default: the exit-test basket).
- `POST /online/simulate/status` `{ onlineOrderId, status: 'Dispatched'|'Completed'|'Cancelled'|'customer_cancelled', riderStatus?, riderName? }`
  → runs the same webhook handler.

### 2.5 Online order lifecycle (N-C) — `modules/online/orders/**`

Permissions: list/detail need `online.orders` VIEW; actions need EDIT.
- `GET /online/orders?status=&from=&to=&kind=` → `{ data: OnlineOrderSummary[] }`, newest first. Active statuses
  first when no status is given.
  - `OnlineOrderSummary = { id, kind, displayNumber, status, fulfilment, deliveredBy, paymentMode, customerName, total, itemsCount, needsAttention, createdAt, secondsLeftToAccept, readyBy, riderStatus, orderId }`.
- `GET /online/orders/:id` → the summary plus `lines`, `address`, `instructions`, `customerPhone` (masked except
  for EDIT holders), `packaging`, `deliveryFee`, `discount`, `platformDiscount`, `tax`, `subtotal`, `otp`, `rider`,
  `events[]`, `ecoTax`.
- `POST /online/orders/:id/map-line` `{ index, productId, variantId?, modifierOptionIds? }` → clears that line's
  `unmatchedReason` (event `MAPPED`) and recomputes `needsAttention`.
- `POST /online/orders/:id/accept` `{ prepMinutes? }`:
  - PLACED and not `needsAttention` (409 `ORDER_NEEDS_ATTENTION`); `ONLINE_INVALID_TRANSITION` otherwise.
  - In one transaction: `OrdersService.createExternal` (N-D) → link `orderId`, status ACKNOWLEDGED, `readyBy`,
    event, enqueue ORDER_STATUS `Acknowledged` with `prep_time_mins`.
  - After commit: send the tickets (`OrdersService.send` as the accepting user) so the KOT/BOT prints.
  - Own orders: enqueue the WhatsApp `ONLINE_UPDATE` "accepted".
- `POST /online/orders/:id/reject` `{ reasonCode, message? }` (PLACED) → CANCELLED by RESTAURANT; enqueue
  `Cancelled` with `reason_code`; own orders get a WhatsApp message.
- `POST /online/orders/:id/ready` → FOOD_READY. **Auto:** when every KDS ticket of the linked POS order is bumped
  and `autoReadyOnBump` is on, through the hook `OnlineHooks.onOrderTicketsDone(orderId)` (N-C adds the single call
  in the KDS bump path).
- `POST /online/orders/:id/dispatch` `{ riderName?, riderPhone? }`:
  - SELF requires both (`RIDER_REQUIRED`);
  - PARTNER = "handed over to the platform rider" (no rider fields needed);
  - pickup orders go FOOD_READY → COMPLETED through `complete` instead.
- `POST /online/orders/:id/complete` `{ tender?: 'CASH'|'UPI' }`:
  - SELF and pickup only; aggregator PARTNER orders complete from the platform webhook.
  - Settles the POS order through `OrdersService.settleExternal` (N-D): AGGREGATOR for platform orders, the given
    tender for own COD / UPI / pay-at-pickup (`TENDER_REQUIRED` if missing).
  - → COMPLETED; own orders get a WhatsApp message.
- `POST /online/orders/:id/cancel` `{ reasonCode, message? }` within the transition rules → voids the linked POS
  order through `OrdersService.voidExternal` (N-D), with no approval needed: the reason is the platform's or ours,
  and it's audited.
- The webhook-driven transitions from N-B call the same service methods with `actor = null` (platform).
  - **Platform COMPLETED** settles with AGGREGATOR.
  - **Platform/customer cancel** after accept voids the POS order. When food was already made (FOOD_READY or
    later), the voided items are marked wasted, using the existing void-with-waste option if present.
- Realtime `online.order` on every change. A POS-wide **alert stream:** `GET /online/orders/alerts` →
  `{ placed: n, oldestSecondsLeft, needsAttention: n }`.

### 2.6 Orders, tax, payments, day close, accounting, settlements, reports (N-D)

**`OrdersService.createExternal(tx, input, auth)`** → OrderView.
- `input = { outletId, channelId, onlineOrderId, source: 'AGGREGATOR'|'ONLINE', type: 'DELIVERY'|'TAKEAWAY', ecoTax, lines: [{ productId, variantId, qty, unitPrice, modifierOptionIds, note }], packaging, deliveryFee, discount, customerId?, note, orderNumberHint }`.
- Uses the line **prices given** (channel prices), not the POS resolver. It still validates product/variant exist
  (`ITEM_UNAVAILABLE`) and uses tax classes for food/liquor classification.
- `ecoTax = true` → **no tax lines** at all, and the bill/KOT shows "GST paid by e-commerce operator (§9(5))".
- Packaging and delivery fee become order-level charges:
  - own orders: taxed at the food GST rate as part of a composite restaurant supply;
  - aggregator orders: untaxed.
- The merchant discount is an order discount with reason "Platform offer (merchant-funded)", needing no approval.
- No table, `covers = 1`; `orderNumber` = the `displayNumber`.
- KOT header: channel + display number + OTP + instructions (extend the ticket/print header, not a new template).

**`OrdersService.settleExternal(tx, orderId, tender, auth)`:** pays the full balance by `AGGREGATOR` / `CASH` /
`UPI` and closes the order.
- An AGGREGATOR payment **never issues a tax invoice**: the order is marked paid with no invoice number. It shows
  "Invoice by Swiggy" in the orders list.
- Own orders get an invoice as usual.

**`OrdersService.voidExternal(tx, orderId, reason, auth)`:** voids with the reason and no approval.

**Payments and day close:**
- `AGGREGATOR` is a tender. It's excluded from cash expected, and shown in the X/Z report as "Aggregators (Swiggy …,
  Zomato …)" with a **channel split** `channels: [{ kind, orders, net }]` in day-close totals.
- Accounting day-close posting maps AGGREGATOR → `AGGREGATOR_RECEIVABLE`, and order charges (packaging, delivery
  fee) → `DELIVERY_CHARGES`.

**Settlements** (`online.settlements`):
- `GET /online/settlements?channelId=&status=` → `{ data }`; `GET /:id`.
- `POST /online/settlements/preview` `{ channelId, periodFrom, periodTo }` →
  `{ ordersCount, expected, orders: [{ onlineOrderId, displayNumber, completedAt, total }] }` (COMPLETED aggregator
  orders by completion business date).
- `POST /online/settlements` `{ channelId, periodFrom, periodTo, payoutDate, reference?, commission, commissionGst, tds, otherDeductions, otherNote?, adjustments, payout }`
  → DRAFT with `expected`, `ordersCount` and `difference` computed.
  - `SETTLEMENT_OVERLAP` (409) when another non-void settlement of the channel overlaps the period.
- `PATCH /:id` (DRAFT).
- `POST /:id/post` → journal `AGGREGATOR_SETTLEMENT` `<id>`:
  - Dr BANK payout, Dr EXP_AGGREGATOR_COMMISSION commission, Dr GST_INPUT_CGST/SGST (`gstSplitHalf`),
    Dr TDS_RECEIVABLE tds, Dr EXP_AGGREGATOR_OTHER other / Cr AGGREGATOR_RECEIVABLE expected,
    Cr EXP_AGGREGATOR_OTHER adjustments;
  - **any non-zero difference posts to SUSPENSE** (Cr when positive, Dr when negative) with the line text
    "Settlement difference". This balances because payout + deductions = expected + adjustments + difference;
  - → POSTED.
- `POST /:id/void` → reverses → VOID.

**Reports:** `GET /reports/channels?from=&to=` →
`{ data: [{ channel: 'POS'|'QR'|'SWIGGY'|'ZOMATO'|'OWN', orders, net, avg, cancelled, cancelledValue, commission: string|null, deductions: string|null, commissionPercent, realisationPercent }], totals }`.
Commission comes from settlements overlapping the period, pro rata by days.

### 2.7 Own online ordering backend (N-E) — `modules/online/public/**`, all `@Public()`, rate-limited

- `GET /public/order/:outletCode` →
  `{ outlet: { name, code, phone, address, timezone }, open: { open, reason, opensAt }, pickup, delivery, minOrder, deliveryFee, freeDeliveryAbove, packaging, prepMinutes, deliveryMinutes, slots: string[], categories: [{ id, name, items: [{ productId, name, description, foodType, imageUrl, price, variants: [{ variantId, name, price }], modifierGroups: [{ id, name, min, max, options: [{ id, name, price }] }], available }] }] }`.
  - Only the OWN channel's listed non-liquor `DELIVERY` products, at the channel price.
  - 86'd items are shown as unavailable. A disabled channel → 404 `ONLINE_ORDERING_OFF`.
- `POST /public/order/:outletCode/quote`
  `{ mode: 'PICKUP'|'DELIVERY', pincode?, items: [{ productId, variantId?, qty, modifierOptionIds? }] }` →
  `{ subtotal, packaging, deliveryFee, tax, total, errors: string[], lineErrors: [{ index, code }] }`.
- `POST /public/order/:outletCode/otp/start` `{ phone }` → sends a 6-digit OTP by WhatsApp (`ONLINE_OTP` through the
  Phase 5 outbox; the log driver shows it in dev) → `{ ttlSec: 300 }`.
  - Limits: 3 per phone per 15 min, 20 per IP per hour → 429 `RATE_LIMITED`.
- `POST /public/order/:outletCode/otp/verify` `{ phone, code }` → `{ orderToken }` (JWT 30 min, phone + outlet).
- `POST /public/order/:outletCode` (header `Authorization: Bearer <orderToken>`)
  `{ mode, name, address?: { line1, line2?, landmark?, pincode, city? }, slot?: string|null, items, paymentMode: 'PAY_AT_PICKUP'|'CASH_ON_DELIVERY'|'UPI_ON_DELIVERY', note?, marketingConsent?: boolean }`
  → re-quotes (refused on any error: `QUOTE_INVALID` with the details) → OnlineOrder (kind OWN, `ecoTax = false`,
  `deliveredBy` SELF, `displayNumber` `W-` + a 4-digit per-outlet sequence, `publicToken`).
  - Links or creates the CRM customer by phone, with marketing consent only when ticked.
  - Event PLACED, realtime and notification as in 2.4. Returns `{ publicToken, displayNumber }`.
  - Closed or paused → `ONLINE_ORDERING_CLOSED`.
- `GET /public/order/s/:publicToken` →
  `{ displayNumber, status, fulfilment, items, totals, slot, readyBy, rider: { name } | null, outlet: { name, phone }, timeline: [{ status, at }] }`.
- `POST /public/order/s/:publicToken/cancel` (PLACED only) → CANCELLED by CUSTOMER.
- WhatsApp `ONLINE_UPDATE` templates (`queue-templates.ts`): accepted (with ready-by time), ready (pickup),
  dispatched (rider name), delivered, cancelled (reason in plain words). They're sent by N-C's lifecycle through
  `OnlineNotifier.notify(onlineOrder, event)`, which N-E implements.

### 2.8 Frontend

**N-F — staff app:**
- **`/online` Online orders board:**
  - columns New · Preparing · Ready · Out · Done today (tabs on phone);
  - cards with the channel badge, number, countdown (red under 60 s), items count, total, "Needs attention";
  - the detail drawer shows lines (unmatched in red with **Map item**), customer, address, instructions, OTP, rider,
    timeline;
  - actions Accept (prep minutes), Reject (reason list), Ready, Dispatch (rider fields for own delivery), Complete
    (tender for own), Cancel;
  - a **Simulate order** button when any channel is Mock.
- **Global new-order alert:**
  - a banner on every shell screen while `placed > 0`, with an alarm sound, using the existing sound helper if any,
    else a repeated `SystemSound.alert`, mutable;
  - it uses realtime `online.order` + `GET /online/orders/alerts`;
  - a nav badge.
- **`/settings/online`:**
  - channel cards (Swiggy, Zomato, Own) with enable, provider (UrbanPiper/Mock), store ref, auto-accept + user,
    accept-within, prep, auto-ready, markup + rounding, hours editor, pause/resume;
  - the Own section: pickup/delivery, pincodes chips, fees, minimum, packaging, delivery minutes, schedule days, the
    public link `/o/<code>` with copy and a QR;
  - UrbanPiper credentials (username, API key write-only, biz id, webhook URL with copy, rotate).
- **`/online/menu`:** channel picker; table (≥ 1000 px, else cards) of items with outlet price, channel price
  (editable override), listed toggle and problem chips; filter "Problems only"; **Publish** (with force when there
  are problems); the **sync log** tab with retry.
- **`/online/settlements`** (nav under Accounting for `online.settlements`):
  - list;
  - new settlement: channel, period → preview orders → enter amounts → live difference → save → post;
  - void.
- **Product editor:** a "Channels" group with checkboxes POS, QR menu, Kiosk, Delivery apps (`channels`), and a
  **Food type** select. Modifier group editor: a `DELIVERY` checkbox in "Show on".
- **Reports:** a "Channels" card or tab using `/reports/channels`.
- **Orders list:** channel badge and "Invoice by Swiggy/Zomato" for AGGREGATOR-paid orders.

**N-G — public ordering web** (Flutter routes outside the shell, like `/book/:outletCode`):
- **`/o/:outletCode`:**
  - header with outlet, open/closed and pickup/delivery toggle;
  - category chips; items with the veg/non-veg dot, image, price, variant and modifier sheet;
  - cart sheet with quantities and live quote;
  - checkout: name; phone → OTP; address + pincode (delivery); slot (ASAP or a scheduled slot); payment mode; note;
    consent checkbox;
  - place → tracking.
  - Closed state with "Opens at …"; "We don't deliver to 641035 yet".
  - Phone-first layout; a 2-column menu ≥ 900 px.
- **`/o/s/:publicToken`:** status stepper (Placed → Accepted → Ready/On the way → Delivered/Picked up), ready-by
  time, rider name, items and totals, call outlet, cancel while Placed; polls every 15 s.

---

## 3. Workstreams

### N-A — Data model, permissions, accounts, math, secret box, seed (backend; wave 1)
Owns:
- `prisma/schema.prisma` + the migration;
- `common/permissions/catalog.ts`;
- `modules/accounting-config/default-chart.ts`;
- `modules/online/online-math.ts` (+ spec);
- `common/crypto/secret-box.ts` (+ spec);
- `modules/online/online.module.ts` skeleton + `online-hooks.ts` (the `@Global()` hook holder with `bind*` methods
  for `onPlaced`, `onAvailabilityChanged`, `onOrderTicketsDone`, `notifier`);
- `prisma/seed.ts`;
- frontend `permission_keys.dart`.

Permissions:

| Key | Group | Levels | Default grants |
|---|---|---|---|
| `online.orders` | Sales | VIEW / EDIT | admin, manager, cashier EDIT; captain, chef, bartender VIEW |
| `online.manage` | Admin | EDIT | admin, manager |
| `online.settlements` | People & money | VIEW / EDIT | admin, accountant EDIT; manager VIEW |

The migration grants these to existing personas. `outletadmin` (Phase 9) gets `online.orders` and `online.manage`.

Seed (idempotent) at MAIN:
- channels SWIGGY and ZOMATO (MOCK, enabled, Swiggy markup 10 NEAREST_5, Zomato markup 0) and OWN (enabled, as in
  the exit test, hours 11:00–23:30 every day);
- `foodType` on the food items (Biryani NON_VEG, Paneer Butter Masala VEG, Chicken Wings NON_VEG, Masala Peanuts
  VEG, Brownie EGG, Paneer Tikka VEG);
- images missing on Brownie;
- `DELIVERY` on the food items.

### N-B — Provider layer, channels, credentials, webhooks, ingestion, sync worker, channel menu, simulator (backend)
Owns:
- `modules/online/providers/**`, `modules/online/channels/**`, `modules/online/webhooks/**`,
  `modules/online/sync/**`, `modules/online/menu/**`, `modules/online/simulator/**`;
- the one-line 86 hook calls in `products.service.ts` and `stock-ledger.service.ts`;
- specs.

### N-C — Online order lifecycle (backend)
Owns:
- `modules/online/orders/**`;
- the one-line `onOrderTicketsDone` call in the KDS bump path;
- specs.

Calls N-D's `createExternal` / `settleExternal` / `voidExternal` and N-E's `OnlineNotifier` by the contracts above.

### N-D — Orders, tax, payments, day close, accounting, settlements, channel report (backend)
Owns:
- `modules/orders/**` (external methods, ticket header);
- `modules/payments/**` (AGGREGATOR, no invoice);
- `modules/printing/**` (header lines);
- `modules/day-close/**` (channel split);
- `modules/accounting/posting*.ts` and `accounting-math.ts` (tender mapping);
- `modules/online/settlements/**`;
- `modules/reports/**` (channels);
- specs.

### N-E — Own online ordering backend (public) + WhatsApp templates
Owns:
- `modules/online/public/**`, `modules/online/notifier/**`;
- `modules/queue-messaging/queue-templates.ts` (the two kinds);
- specs.

### N-F — Staff frontend
Owns:
- `features/online/**` (new);
- the product and modifier editors' channel parts in `features/menu/**` / `features/products/**`;
- the reports channels card;
- the orders list badge;
- the shell alert banner (`core/shell/**`: one widget inserted);
- router/nav block `// phase 10 N-F`; ARB `onl_*`; tests.

### N-G — Public ordering web
Owns:
- `features/online_order/**` (new);
- the router block `// phase 10 N-G`; ARB `ord_*`; tests.

### Planner
- Merges the branches, fixes seams and runs CI to green.
- Writes `docs/phase-10/INTEGRATION.md`.
- Opens the PR.

## 4. Build order
1. **Wave 1:** N-A. The planner merges it and runs CI.
2. **Wave 2:** N-B, N-C, N-D, N-E, N-F and N-G in parallel.
3. **Integration:** the planner merges, fixes seams and runs CI. Fix rounds go back to the same agent.

## 5. Non-functional requirements
- The webhook answers in < 500 ms (store, then process; no external calls inline).
- Ingest is idempotent: the same payload 5× = one order.
- The board updates within 2 s of a webhook (realtime). Countdowns are computed from server `createdAt`.
- Public endpoints are rate-limited per IP and phone. No customer phone numbers in logs.
- API keys are encrypted at rest; `CHANNEL_SECRET_KEY` is missing → the credentials PUT returns 503
  `SECRET_KEY_MISSING`, and Mock still works.
- Every staff action is audited.

## 6. Decisions (taken by the planner)

- **D-1 UrbanPiper first, behind a provider interface;** Mock + simulator for pilots. Direct Swiggy/Zomato drivers
  can be added when partner access exists.
- **D-2 Aggregator orders are recorded without GST** (§9(5): the platform pays 5 % and invoices the customer). No
  tax invoice and no invoice number on our side. "Specified premises" (hotels with a room tariff over ₹7,500, where
  the restaurant stays liable) is out of scope; tell the owner if that applies.
- **D-3 Own online orders are normal restaurant sales:** GST at the food rate, with packaging and delivery fee
  taxed as part of the composite supply, and our invoice.
- **D-4 No liquor on any online channel** (state excise; Tamil Nadu doesn't allow liquor delivery). It's never
  published, refused at ingest and hidden on the own ordering page.
- **D-5 Accept creates the POS order;** nothing reaches the kitchen before accept. Auto-accept is per channel and
  needs a cashier user to record.
- **D-6 Item refs are our ids** (`productId` or `productId:variantId`; options = `ModifierOption.id`), so mapping
  is exact. Unmatched lines block accept until mapped or rejected.
- **D-7 Channel price = outlet effective price + channel markup** (rounded), with optional per-item channel
  overrides.
- **D-8 Own ordering payment is pay at pickup or on delivery** (cash/UPI) until the payments phase; no online
  prepayment yet.
- **D-9 Settlements are entered from the platform's payout statement** (no file import yet). Any difference goes
  to Suspense, to be cleared by a manual journal.
- **D-10 Out of scope:**
  - online payment;
  - Swiggy/Zomato direct APIs;
  - settlement file import;
  - delivery radius by map distance (pincodes only);
  - rider tracking maps;
  - multi-brand cloud kitchens;
  - item-level platform pricing differences beyond one price per channel.
