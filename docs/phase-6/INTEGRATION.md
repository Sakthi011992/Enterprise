# Phase 6 — integration notes and pilot test script

Plan: `docs/phase-6/PLAN.md`. Workstream reports: `docs/phase-6/reports/R-A..E.md`. Built by five Sonnet agents
(R-A…R-E) and integrated by the planner. CI on PR #11 is the build. It runs:
- migrations on Postgres 16;
- the schema/migration drift check;
- type-check, seed and Jest;
- Flutter analyze, tests and web build.

Final CI on PR #11: backend 77 suites / 953 tests, Flutter 487 tests, web build OK.
The app has not been run end to end against a device or a real WhatsApp number yet. The pilot script below is
that run.

## What landed

| Area | Backend | Frontend |
|---|---|---|
| Data model | `customers`, `loyalty_entries`, `reservations`, `reservation_tables`, `crm_configs`, `reservation_configs`; `orders.customerId`; `queue_messages.reservationId`; `PaymentMethod.LOYALTY`; RES_* message kinds (migration `20261201100000_reservations_crm`) | — |
| Permissions | `crm.customers`, `crm.loyalty`, `reservations` with persona grants | `Perm` keys, nav gating |
| Config | `GET/PUT /crm/config` (tenant), `GET/PUT /reservations/config` (outlet) | Loyalty tiers tab, `/settings/reservations` (opening-hours editor) |
| Pure logic | `loyalty-math.ts` (tiers, earn, eligible amount, redeem cap, refund reversal, segments), `reservation-math.ts` (slots past midnight, overlaps, best-fit table, availability, deposit, reply keywords) | — |
| CRM | `modules/crm`:<br>• customers list/lookup/detail/create/edit/ledger<br>• adjust points, erase, CSV import<br>• `PUT /orders/:id/customer`, `GET /orders/:id/loyalty`<br>• `CrmHooks` (global): earn on paid, LOYALTY redeem in settle, refund reversal, `findOrCreateByPhone`, guest-QR attach | `/customers` (Customers \| Reservations \| Loyalty tiers), `/customers/:id`, edit drawer, adjust points, erase, CSV import; POS Customer chip; Pay screen **Redeem points** |
| Reservations | `modules/reservations`:<br>• host API: availability, create/edit with a table-row lock, confirm, seat (multi-table claim), complete, cancel, no-show, deposit, remind<br>• public API, 60 s job, walk-in protection<br>• deposit on the bill, auto-complete on paid (D-9) | Reservations tab with the live-slot panel and multi-table picker; Reserved labels + "Seat reservation" on the floor plan; public `/book/:outletCode` and `/book/s/:publicToken`; Pay screen **Reservation deposit** chip |
| Messaging | `enqueueReservation`, reservation variables in the sender, inbound routing (queue entry first, then a booking from 2 h ago to 24 h ahead: CONFIRM / CANCEL / STATUS), RES_* templates, Meta template kinds | — |

## Integration fixes made by the planner

- Type errors from the first CI runs: seed customer typing (two, one mine), the slot spec helper, and placeholder
  RES_* template entries so the template map stays complete before R-C.
- **Payments and queue hot spots.** R-B and R-C both edited `payments.service.ts` and `queue.service.ts`. I merged
  both optional hooks (CRM first, then reservations) and both `onOrderPaid` calls. One `hasCash` rule now covers
  LOYALTY lines (not cash), tab deposits and reservation deposits, none of which open the drawer. I also fixed the
  positional arguments in the specs that construct these services.
- **Import path.** R-C coded against `../crm/crm.hooks`, but R-B built `../crm/crm-hooks`; corrected.
- **One screen for bookings.** Customers & bookings now embeds R-E's real `ReservationsTab` instead of R-D's
  placeholder, and `/reservations` redirects to `/customers?tab=reservations`. CRM screen tests run the tab on
  its mock repository.
- R-D's test helper lacked `flutter_test`, and a fake repository's `bill()` clashed with the interface; fixed.
- The ARB files were merged as JSON (`crm_*` + `res_*`, no clashing keys). CI regenerates the localisation code.
- **Pay screen bug (R-D):** shares were never loaded when the pay screen opened before its order had loaded
  (deep link, slow network), so Redeem points and the deposit chip showed nothing. The screen now loads them
  when the order arrives.
- **Booking layout fixes:**
  - the date button is on its own line in the 400 px panel;
  - the reservations list switches to cards below 1000 px (the actions column was too narrow with the panel
    open);
  - the public page's date button is wider;
  - the panel's Save/Cancel row wraps;
  - the panel's consent and deposit list tiles get a Material layer (ListTile assertion).
- CI's failure comment now includes the overflowing widget, app stack frames and the first exception blocks.

## Decisions taken during the build (on top of PLAN section 6)

**CRM / loyalty (R-B)**
- CRM failures are not swallowed: they roll back the payment or queue transaction, because a swallowed SQL error
  leaves the Postgres transaction aborted anyway.
- A refund take-back is capped at the current balance (it never goes negative). Refunds never change the tier.
  Repeated partial refunds use cumulative ratios.
- The redeem cap uses the amount due before this payment, the same basis as `GET /orders/:id/loyalty`.
- Extra error codes:
  - `LOYALTY_POINTS_MISMATCH`, `REASON_REQUIRED`, `EMAIL_INVALID`, `BIRTHDAY_INVALID`, `ROW_FAILED`;
  - `LOYALTY_OVER_LIMIT` also covers loyalty off, the minimum, and a second LOYALTY line.
- Erase also anonymises the customer's reservations (matched by customer or old phone hash). Queue entries are
  untouched; their phones expire after 90 days anyway.
- Day-close lists LOYALTY as its own payment-method row.

**Reservations (R-C)**
- D-9: a seated booking auto-completes when every order opened on its tables since seating is settled. Manual
  Complete stays.
- Deposit on the bill:
  - needs a booking seated on the order's table in the last 24 h, with a PAID deposit of the same method;
  - an amount below the deposit still uses up the whole deposit.
- Host bookings must fall inside opening hours, but not on the slot grid. Online bookings must be on the grid.
- Host bookings may keep a phone without WhatsApp consent (it links the customer) and send no messages. Only the
  public booking requires consent.
- Public limits:
  - 10 bookings/min/IP, 3/hour/phone, 2 open online bookings per phone (`TOO_MANY_BOOKINGS`);
  - `GET` returns `onlineBooking:false` instead of a 403.
- Meta templates: `RES_CONFIRMED` (name, party, outlet, date, time, statusUrl) and `RES_REMINDER` (party, outlet,
  time). Cancel, no-show and confirm-ack go as session text, so on the Meta driver they can fail outside the
  24 h window.

## Before running

```bash
cd backend && npx prisma migrate deploy && npx prisma generate && npm run seed
```
The seed adds:
- loyalty and reservation settings (online booking on for the demo outlet);
- 4 customers whose ledgers match their balances;
- 3 of today's bookings, matching the board.

It also raises rooftop tables R7–R9 to 6 seats when they still have 4.

New env: `WHATSAPP_TPL_RES_CONFIRMED`, `WHATSAPP_TPL_RES_REMINDER` (see `.env.example`).

## Pilot test script

The exit test from PLAN.md, with the WhatsApp driver on `log`. Replies go through `POST /api/v1/queue/dev/inbound
{phone, text}`.

1. Customers & bookings → Loyalty tiers: check 2 pts / ₹100, liquor off, 1 pt = ₹0.25, min 20, max 50 %, and
   tiers Member 0 / Silver ₹50,000 ×1.25 / Gold ₹1,50,000 ×1.5.
2. POS, T4: Customer → 98xxxxxx20 → create "Anita P" (birthday 22 Nov, WhatsApp offers on). Bill ₹2,400 food
   + ₹1,600 liquor, paid in cash → +48 pts, visits 1, spend ₹4,000, last visit Today.
3. Next bill ₹1,000 food: Redeem points offers 48 pts (₹12). Redeem 40 pts (₹10) + ₹990 cash → +19 pts,
   balance 27, and the drawer opens only for the cash. Refund the bill → two REVERSE lines.
4. Reservations → New: Arjun N, 6, Sat 21:30, Rooftop → R9 suggested; deposit ₹1,500 UPI → Confirmed;
   RES_CONFIRMED logged; customer linked.
5. Phone browser `/book/PB01`: 4 people, Sat 20:00, Indoor, consent → Unconfirmed. Dev inbound "CONFIRM" from that
   number → Confirmed, and "Replied CONFIRM" shows.
6. 3 h before → RES_REMINDER logged. 30 min before → R9 Reserved on the floor plan with "21:30 · Arjun · 6".
   Freeing a nearby table never suggests R9 to the walk-in queue.
7. Seat Arjun (floor plan "Seat reservation" or Reservations tab) → R9 OCCUPIED. At payment the Reservation
   deposit chip applies ₹1,500 with no drawer pop. After payment the booking shows Completed.
8. The 20:00 party doesn't come → at 20:15 the host is alerted; at 20:30 it's No-show, R9's reservation is
   released, and RES_NO_SHOW is logged.
9. Filters: Birthday this week (Anita), Not visited 60 days, tiers. Adjust +100 "Complaint goodwill" → ledger
   line. Erase → "Erased customer", PII removed, visits and spend kept.
10. Import a 3-row CSV with one bad phone → 2 created, 1 error row.

## Known gaps

- **No online payment:** deposits are recorded by staff, and online bookings say "payable at the venue"
  (Razorpay phase).
- Cash deposits taken at booking aren't recorded as cash-in, because the cash-drawer module has no paid-in.
  Reconcile manually until it does.
- Refunding an order that used a reservation deposit leaves the deposit APPLIED.
- A table a host set to Reserved by hand inside a booking's reserve window may be released by that booking's
  cancel or no-show. There is no "reserved by" marker yet.
- Unrecognised replies to a booking get the queue's HELP text.
- Read-only CRM users can type into the drawer fields; Save, Adjust and Erase are hidden.
- A user with only `crm.customers` gets no bookings badge (the count call needs `reservations`).
- Events & tickets, campaigns, feedback, house accounts, points expiry and birthday offers are out of scope
  (PLAN D-14).
- Tamil and Hindi strings and templates are English copies marked untranslated.
