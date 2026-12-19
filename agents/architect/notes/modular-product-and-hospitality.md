# Design note: modular product line and hotel and resort management

| | |
| --- | --- |
| Status | Waiting for owner |
| Date | 2026-12-19 |
| Related | `docs/ERP_REQUIREMENTS.md`, `docs/phase-11/` (SaaS, entitlements), `docs/phase-10/` (channel adapters), health review [`../reviews/2026-12-19-health.md`](../reviews/2026-12-19-health.md) |

## Summary

The goal is one product family: a **restaurant** product and a **pub/bar**
product that can be sold on their own or together, then **hotel and resort**
management added later, without a rewrite.

The app is closer to this than it looks. It already has a feature catalog,
plans, add-ons, limits and per-outlet switches, and a backend guard and app
navigation that respect them. What it lacks is the idea of a **product**
(Restaurant, Bar, Hotel) above the features, a way for one customer to buy
more than one product, and an **outlet type** so a resort can have a
restaurant, a bar and rooms under one account.

**Recommendation:** keep one app and one backend (a "modular monolith"), add a
small **product catalog** on top of today's features (Option B), and build
hotel as **new modules inside the same backend and app** that reuse the shared
platform (Option H1), buying the OTA channel manager connection rather than
building it. To keep delivery fast, share only a small, stable **kernel** and
let product modules copy rather than share until the third time something is
needed (section "How to build so reuse does not slow delivery").

## The problem

- **Sell modules separately or together.** A restaurant buys Restaurant; a pub
  buys Bar; a gastropub buys both; a hotel buys Hotel and later adds Restaurant
  and Bar for its outlets. One login, one bill, one guest list.
- **Hotel and resort later:** rooms and room types, rates and availability,
  bookings, check-in and check-out with guest ID, folio (the guest's running
  bill), "charge to room" from the restaurant and bar, housekeeping, night
  audit, OTA channel manager. Resort adds packages and meal plans,
  activities and spa, multiple properties.
- **India first, then international** (owner's priority): GST, foreign guest
  reporting, UPI, WhatsApp.
- **Out of scope here:** prices and packaging (Product Manager's job, kept out of
  this public repo), visual design (Designer's job).

### What exists today (checked in code)

| Piece | Where | Ready for modular selling? |
| --- | --- | --- |
| Feature catalog (16 keys with `dependsOn`, `core`, `BETA/GA`) | `backend/src/modules/saas/saas-catalog.ts`, `Feature` table | Yes, the right base |
| Plans (tiers) with INCLUDED / ADDON features and limits | `Plan`, `PlanFeature`, `PlanLimit`, `Addon` | Partly: tiers, not products |
| One subscription per tenant (`Subscription.tenantId @unique`) | `schema.prisma` | No: cannot hold Restaurant and Hotel as two products |
| Tenant overrides, per-outlet toggles, limits | `TenantFeatureOverride`, `OutletFeatureToggle`, `limit.service.ts` | Yes |
| Backend route gating | `entitlement.guard.ts`, `feature-routes.ts` | Yes (unknown routes fail open, see review #4) |
| App navigation gating | `frontend/lib/core/entitlements/feature_nav.dart` | Yes, but a second hand-kept list |
| The `pos` core feature | "POS, tables, bar tabs, happy hours" | No: restaurant and bar features are fused in "core" |
| Outlet type | `OutletKind` = `OUTLET` / `CENTRAL_KITCHEN` | No venue type (restaurant, bar, hotel property) |
| Guest QR ordering | `GuestSession.tableId` is required | Tied to dining tables; rooms would need it too |
| Tax | `TaxClass` = one fixed rate per class | Hotel rooms need a rate chosen by tariff band |
| Day close and business date | `DayClose` per outlet | Concept fits hotel night audit |
| Channel adapters with retry jobs | `online/` (Swiggy, Zomato, UrbanPiper), `ChannelSyncJob` | Pattern fits OTA channel managers |
| Guest profile | `Customer` (tenant-wide, consent, house account) | Fits as the shared guest record |

## Part 1: selling modules separately

### Option A: more feature keys, same tier plans
- **How it works:** split `pos` into `pos` + `bar` keys, add `hotel_*` keys
  later, keep Starter/Growth/Pro tiers and sell extras as add-ons.
- **Good:** smallest change; nothing new in billing.
- **Bad:** "Restaurant only" vs "Bar only" vs "Hotel" become dozens of tier
  combinations; one subscription per tenant still cannot show two products on
  one bill; tiers keep being re-cut for each new vertical.
- **Effort:** S · **Risk:** low · **Hard to change later?** yes, plans multiply.

### Option B: products and editions over today's features (recommended)
- **How it works:** add a thin layer above features.
  - **Product**: `restaurant`, `bar`, `hotel` (later `resort` as a hotel
    edition). Each product lists its features.
  - **Edition** per product (for example Basic / Standard / Pro; names and
    prices live in the platform database, not the repo).
  - **Subscription items**: a tenant's subscription holds one or more
    product + edition lines plus add-ons. Shared features (CRM, accounting,
    inventory, HR) count once if any line includes them.
  - **Outlet type**: each outlet gets a `venueType` (restaurant, bar,
    restaurant-bar, hotel property, central kitchen). A feature is on at an
    outlet only if the tenant owns it **and** it fits that outlet's type.
  - The guard and the app keep asking one question, "is feature X on here?",
    so screens and routes do not change.
- **Good:** sell any mix, one bill, one login; adding Hotel later is one new
  product row, not new tiers; existing plans map onto it as bundles.
- **Bad:** a migration of `Subscription` (one row → items) and the SaaS billing
  maths; platform console screens for products and editions.
- **Effort:** M · **Risk:** medium (billing) · **Hard to change later?** no.

### Option C: separate apps per product
- **How it works:** a Restaurant app, a Bar app, a Hotel app, each with its own
  backend or deployment, joined by APIs.
- **Good:** very clear boundaries; teams can work apart.
- **Bad:** three logins, three menus, three stock books for one resort; shared
  pieces (tax, payments, printing, CRM, accounting) built or synced three
  times; many times the hosting and upkeep. Wrong for a one-person team.
- **Effort:** L · **Risk:** high · **Hard to change later?** very.

| | A: more keys | B: products + editions | C: separate apps |
| --- | --- | --- | --- |
| Effort | S | M | L |
| Risk | Low | Medium | High |
| Running cost | Same | Same | 2–3× |
| Sell any mix on one bill | No | Yes | No |
| Adds hotel cleanly | Partly | Yes | Yes, but duplicated |
| Easy to change later | Medium | Yes | No |

**Recommendation: Option B**, because it is the only option where "sold
individually or together" is a data change, not a code change, and hotel slots
in as one more product. Choose A instead only if hotel is more than a year away
and bar and restaurant will always be sold as one.

## Part 2: hotel and resort without a rewrite

### Option H1: hotel modules inside the same backend and app (recommended)
- **How it works:** new backend modules under `modules/hotel/` (rooms, rates,
  bookings, front desk, folio, housekeeping, night audit, channel) and new
  Flutter features under `features/hotel/`, sharing the platform kernel
  (tenancy, users and personas, outlets, devices, printing, tax, payments,
  CRM guest profile, accounting, inventory, notifications, entitlements).
  Restaurant and bar outlets in the same tenant post "charge to room" into the
  folio through a folio service, never by writing folio tables.
- **Good:** one guest record, one stock book, one ledger, one bill; reuses
  about half of what a hotel system needs; one deploy.
- **Bad:** the backend grows; needs the boundary rule (below) so hotel does not
  tangle with orders.
- **Effort:** L (in slices) · **Risk:** medium · **Hard to change later?** no:
  modules with clean boundaries can be split out later if ever needed.

### Option H2: a separate hotel service
- **How it works:** a separate hotel backend and database, sharing sign-in;
  POS talks to it over HTTP for charge to room.
- **Good:** hotel can be released on its own schedule.
- **Bad:** two databases to back up, network calls for every room charge,
  duplicated tenancy, entitlements, tax and printing. Premature at this size.
- **Effort:** L+ · **Risk:** high.

### Option H3: integrate an existing hotel PMS
- **How it works:** do not build rooms and bookings; connect the POS to an
  existing PMS for charge to room.
- **Good:** fastest way to serve hotel restaurants.
- **Bad:** no hotel product of our own; a partner owns the customer.
- **Effort:** S–M · **Risk:** low. Worth keeping as an **interface** anyway:
  some hotels will already have a PMS and only buy our Restaurant and Bar.

**Recommendation: H1**, with the folio behind an interface so the same "charge
to room" button can post to our folio **or** to a third-party PMS (H3) for
hotels that keep their own. **Buy** the OTA connection: integrate one channel
manager first (candidates widely used in India: STAAH, AxisRooms, eZee
Centrix; SiteMinder internationally), using the same adapter and sync-job
pattern as the Phase 10 food aggregators. Building direct OTA connections is
years of certification work.

## Design (for the recommended options)

### Data model

All new tables carry `tenantId` and are added to `TENANT_MODELS` on day one;
history tables are append-only. Additive migrations only.

**Product catalog (Option B)**
- `Product` (key, name, features) and `ProductEdition` (product, edition key,
  version, features, limits). Platform tables, not tenant tables.
- `SubscriptionItem` (subscription, product edition, quantity, status, period).
  Migration: one item per existing subscription from its current plan; keep
  `Subscription.planId` readable until billing reads items.
- `Outlet.venueType` enum, default from today's data (`RESTAURANT_BAR`), with a
  `ProductVenue` rule: which products apply to which venue types.
- Split the `pos` feature into `pos` (orders, tables, payments, KOT) and `bar`
  (bar tabs, bottle locker, happy hours, liquor variance, excise later).

**Hotel (Option H1)**
- A hotel **property is an outlet** with `venueType = HOTEL_PROPERTY`, so users,
  devices, printers, GSTIN, timezone and day close are reused. A resort is
  several outlets (property + restaurant + bar + spa) under one tenant.
- `RoomType`, `Room` (number, floor, type, status: vacant clean / vacant dirty
  / occupied / out of order).
- `RatePlan` (room only, CP, MAP, AP meal plans common in India; packages for
  resorts) and `RateDay` (date, room type, rate plan, price, min stay, closed).
- `Availability` per date and room type (derived and cached, rebuilt from
  bookings).
- `Booking` (guest = `Customer`, dates, source: walk-in / phone / own page /
  channel, status) and `BookingRoom` (room type, assigned room, guests, rate).
- `Stay` (actual check-in and check-out per room).
- `GuestIdentity` (ID type and number, nationality, visa details for foreign
  guests, foreign-guest report status). Kept apart from `Customer` with tighter
  permissions and a retention rule (DPDP Act).
- `Folio` per stay (split folios allowed) and `FolioLine`, append-only:
  room night, food and bar charge (with `orderId`), extras, tax lines,
  payments, and reversals as new lines, never edits.
- `NightAudit` (property business date; posts room nights; locks the day;
  reuses the day-close and accounting posting patterns).
- `HousekeepingTask`, `MaintenanceIssue` (puts a room out of order).
- `ChannelConnection`, `ChannelRoomMapping`, `AriSyncJob` (availability, rates,
  inventory to the channel manager; bookings back), reusing the
  `ChannelSyncJob` retry pattern.

**Small changes to today's tables (only when hotel starts)**
- `PaymentMethod` gains `ROOM_CHARGE`; a room-charge payment carries `stayId`.
- `GuestSession` gets an optional `roomId` (table **or** room), so in-room QR
  ordering reuses the guest QR feature.
- Tax: add **tax rules** above `TaxClass` (pick the class by room tariff band,
  and the restaurant rate by whether the property is a "specified premises").
  Rates are data, not code, because GST on rooms changed in 2025 and may change
  again.
- Indexes: `(tenantId, outletId, date)` on `RateDay` and `Availability`;
  `(outletId, status)` on `Room`; `(outletId, checkIn)` on `Booking`.

### API
- `/api/v1/hotel/...`: `room-types`, `rooms`, `rate-plans`, `rates` (bulk by
  date range), `availability`, `bookings`, `stays/:id/check-in|check-out`,
  `folios/:id/lines`, `housekeeping/tasks`, `night-audit`, `channel/...`.
  Every prefix goes into `FEATURE_ROUTES` with a hotel feature key.
- Channel manager webhooks under a skipped, signature-checked
  `webhooks/channel/:provider` route.
- **Idempotency keys** on booking create, check-in, folio posting, payments and
  every channel message (channels resend).
- "Charge to room" from POS: `POST /orders/:id/payments` with
  `method: ROOM_CHARGE` → `OrdersService` calls a `FolioPort` interface. The
  hotel module implements it; a third-party PMS adapter can implement it too.
- Realtime events: `room.status`, `booking.created`, `folio.line` for front
  desk and housekeeping screens.
- Additive only, so APKs in the field keep working.

### Screens (for the Designer)
- **Front desk** (tablet and web): room rack / tape chart, arrivals and
  departures, booking form, check-in with ID capture, folio and checkout
  invoice, night audit.
- **Housekeeping** (phone): room list by status, mark clean or out of order;
  must work on weak Wi-Fi (queue updates).
- **Revenue** (web): rate calendar, rate plans, channel mapping and sync status.
- **Guest**: own booking page, pre-check-in link, in-room QR ordering (reuses
  guest QR).
- POS gets one new payment choice, "Charge to room", with a room search and
  the guest's name to confirm.
- States: empty, loading, error, offline, no permission, overbooked, room not
  ready.

### Sync and offline
- Front desk and booking need the server (availability must be one truth).
- Housekeeping status updates and POS room charges queue offline and replay
  with idempotency keys; a room charge for a guest who has already checked out
  goes to a "late charges" list for the front desk.
- Channel manager sync is server-side only (jobs with retry).

## How to build so reuse does not slow delivery

The risk the owner raised is real: teams that try to make everything generic
before shipping end up building frameworks instead of features. The approach
below keeps a small shared core and lets everything else move fast.

### 1. Three layers, with one rule for each

| Layer | What is in it | Rule |
| --- | --- | --- |
| **Kernel** (shared, slow to change) | Tenancy and auth, users and personas, entitlements, outlets, devices, money and tax engine, payments, audit, notifications and consent, files, printing, the accounting ledger, the guest profile (`Customer`) | Changes need a design note or at least a second look. Every product depends on it, so it must be boring and well tested. |
| **Shared business modules** (owned, used by several products) | Catalog and menu, orders and KOT, inventory and recipes, procurement, CRM and loyalty, HR, reports | Owned by one module; others use its **service or events only**, never its tables. Can change freely inside. |
| **Product modules** (fast, local) | Bar (tabs, bottle locker, excise), Restaurant (floor, QR ordering, queue, table reservations), Hotel (rooms, bookings, folio, housekeeping, channel), later Resort extras | Free to move fast and to **copy** small helpers instead of sharing them. Only depends downward, never sideways. |

### 2. Copy first, share on the third use
- When a second module needs something similar, **copy it** and let the copies
  differ. Extract a shared piece only when a **third** use appears and the
  three really are the same.
- Example: table reservations and room bookings look alike but are different
  (time slots vs nights, covers vs rooms, deposits vs folios). Keep them
  separate; share only the pieces that are truly the same (notifications,
  consent, deposits through payments).
- Never build a generic "booking engine" or "universal order" before two real
  products need it.

### 3. Boundaries that cost nothing to keep
- A module reads another module only through its exported service, or listens
  to its events. Hotel starts this way from day one.
- Use the existing `@Optional()` hooks pattern (as in `OrdersService`) or Nest
  in-process events, so a module that is switched off or not built yet simply
  is not called. Add an "outbox" table only for events that must leave the
  server (channel manager, WhatsApp).
- Existing cross-module table reads (review finding 6) are fixed **only when
  someone is already changing that code**. No big clean-up project.
- A boundary check in CI (for example `dependency-cruiser` on the backend and
  an import rule on the Flutter side) starts as **warnings only**, so it never
  blocks a feature release.

### 4. One manifest per module
Today a feature is listed in four places: the catalog, the backend route map,
the app's navigation map and the app router. Move to one small manifest per
module (feature key, product, routes, nav items, permissions) that both sides
read, so adding a module is one file, not four edits that can drift.

### 5. Ship vertical slices behind flags
- Every phase ships something a venue can use end to end, not "all the tables
  first". The catalog already supports `BETA`; beta tenants get a feature
  before everyone else.
- Hotel MVP slice: rooms and room types → bookings and front desk → check-in and
  check-out → folio → charge to room → invoice → night audit. Channel manager,
  housekeeping app and booking page come as the next slices.

### 6. Design notes only for big things
Small features go straight to the Developer. A design note is for anything that
adds a product, changes the kernel, moves money or stock, or must work offline.

## Delivery order (proposal)

Each step ships on its own; nothing waits for the full vision.

1. **Fix before selling** (health review ranks 1–8): security list, durable
   data, dependencies, quick safety PR, integration tests.
2. **Product catalog (Option B)** and the `pos`/`bar` split; outlet
   `venueType`. Restaurant and Bar can now be sold on their own or together.
3. **Bar depth and India compliance**: liquor excise registers (already first
   on the remaining-features plan), then **offline POS stage A**, which venues
   will ask for before anything hotel.
4. **Kernel prep for hotel** (small): tax rules by tariff band, `ROOM_CHARGE`
   payment and the `FolioPort` interface, `GuestSession.roomId`, move shared
   Flutter helpers out of `pos/` to `core/`.
5. **Hotel MVP** behind a beta flag (slice above), first with one pilot
   property.
6. **Hotel growth**: one channel manager integration, own booking page,
   housekeeping app, foreign guest reporting export, revenue reports.
7. **Resort**: packages and meal plans, activities and spa (reusing the
   reservations module), multi-property dashboards (reusing head office).

## Build vs buy

| Choice | Effort to build | Effort to keep up | Cost | Lock-in | Privacy / compliance |
| --- | --- | --- | --- | --- | --- |
| Build rooms, bookings, folio, housekeeping (H1) | L | Medium | Hosting only | None | We hold guest ID data: must follow DPDP Act and foreign guest reporting |
| Build direct OTA connections | Very large (per-OTA certification) | High | High | None | Same |
| Buy a channel manager connection (STAAH, AxisRooms, eZee Centrix, SiteMinder) | M per provider | Low | Per-property fee paid by hotel or us | Medium (adapter keeps it swappable) | Booking data shared with provider; contract needed |
| Integrate an existing PMS for charge to room (H3) | S–M per PMS | Low | Usually none | Low | Minimal |
| Foreign guest reporting | S (export or form fill) | Low | None | None | Must be filed within 24 h of arrival |

## Risks and edge cases

- **For the owner:** the subscription migration (one plan → items) touches SaaS
  billing; do it before there are many paying tenants. Hotel is a large area;
  starting it before offline POS and excise may slow the restaurant and bar
  sales that come first in India.
- **For QA:** overbooking when two channels sell the last room at once; a room
  charge after checkout; a split folio paid by two people; a booking across a
  GST rate change date; night audit run twice; a channel resending the same
  booking; a guest QR session in a room after checkout; a resort tenant whose
  bar outlet is off the plan while the hotel is on.

## Open questions for the owner

1. Option B (products and editions) or Option A (more feature keys on tiers)?
2. Hotel as modules inside the app (H1), and buy the channel manager link?
3. Is the order in "Delivery order" right, in particular excise and offline POS
   before hotel?
4. Which venues come first for hotel: small hotels with a restaurant, or
   resorts? This decides whether packages and meal plans are in the MVP.
5. Does any early customer already run a hotel PMS that we should connect to
   (H3) instead of replacing?

## Sources

- GST on hotel rooms and restaurants after GST 2.0: [Taxscan](https://www.taxscan.in/gst/gst-on-the-hospitality-industry-in-india-everything-you-need-to-know-about-gst-20-2), [CAclubindia on specified premises](https://www.caclubindia.com/articles/specified-premises-under-gst-for-hotels-annexure-vii-viii-ix-timelines-and-rates-54636.asp) (checked 2026-12-19). Rates must be confirmed with a tax adviser before building.
- Foreign guest reporting (Form C, 24 hours) under the Immigration and Foreigners Act 2025: [Immigration and Foreigners Rules, 2025 (PDF)](https://www.thc.nic.in/Central%20Governmental%20Rules/Immigration%20and%20Foreigners%20Rules,%202025..pdf), [india.gov.in Online Form C](https://www.india.gov.in/online-form-c-bureau-immigration) (checked 2026-12-19).
- Channel manager integrations: [AxisRooms integrations](https://www.axisrooms.com/integrations/), [AxisRooms PMS API](https://pms.api.axisrooms.com/), [SiteMinder developer guide](https://www.siteminder.com/developer-guide/) (checked 2026-12-19).
