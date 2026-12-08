# Phase 10 — integration notes and pilot test script

Plan: `docs/phase-10/PLAN.md`. Workstream reports: `docs/phase-10/reports/N-A..G.md`. Built by seven Sonnet agents
(N-A…N-G) and integrated by the planner.

Nobody has run it end to end on devices yet; the pilot script below is that run. Before go-live, also check
against a real UrbanPiper sandbox account.

## What landed

| Area | Backend | Frontend |
|---|---|---|
| Data model | `online_channels`, `channel_credentials`, `online_channel_items`, `online_orders` + `online_order_events`, `channel_sync_jobs`, `aggregator_settlements`; `Product.channels`/`foodType`; `Order.channelId/onlineOrderId/ecoTax`; AGGREGATOR tender; 5 accounts (migration `20261219100000_online_channels`) | — |
| Permissions | `online.orders`, `online.manage`, `online.settlements` | nav: Online orders, Channel menu, Settlements, Online channels settings |
| Aggregators (N-B) | UrbanPiper and Mock drivers; channels, credentials (encrypted), pause/resume; one webhook for orders, status, rider and callbacks; idempotent ingest with item matching; sync outbox worker with retries; channel menu, publish, 86 → item toggles; sync log; simulator | settings cards, credentials card, channel menu with problems and publish, sync log with retry |
| Order lifecycle (N-C) | accept (creates the POS order, fires the KOT), reject, map item, ready (auto on KDS bump), dispatch, complete, cancel; platform-driven moves; auto-accept | live board (columns / tabs), order drawer and dialogs, new-order banner with sound on every screen, nav badge |
| Orders and money (N-D) | external orders at channel prices; §9(5) no-GST mode; packaging and delivery as charge lines; AGGREGATOR tender with no invoice; KOT/bill headers; day-close channel split; tender and charges posting; settlements with journal; channels report | settlements screen with live difference, channels report card, channel badge in orders |
| Own ordering (N-E, N-G) | public menu, quote, WhatsApp OTP, place, track, cancel; WhatsApp updates | `/o/:outletCode` menu → cart → checkout → `/o/s/:token` tracking |
| Product editor | `channels`, `foodType` in the API | channel checkboxes and food type; DELIVERY in modifier group "Show on" |

## Integration decisions and fixes made by the planner

- **Option prices on accepted orders.** Ingest and the public page record each line's item price and its options
  separately. `createExternal` wants the final unit price, so accept now passes item price + Σ option price × qty.
  Without this, an order with paid add-ons would have been under-charged on the POS.
- **Platform transitions bound directly.** The order lifecycle now binds to the webhook hook N-B added, so platform
  Dispatched, Completed and Cancelled reach the POS order.
- **Fixes after merging:**
  - a slot-count spec off by one (11:00–23:15 is 50 slots);
  - spec typing (transaction stand-ins, Decimal journal lines, a mock-call cast);
  - simulator item typing;
  - modifier groups could only show on 3 channels; now 4;
  - the online settings screen builds all four cards so none is missing off screen.
- **Env:** `CHANNEL_SECRET_KEY`, `PUBLIC_API_URL`, `URBANPIPER_BASE_URL`, `GUEST_APP_BASE_URL` and
  `ONLINE_ORDER_JWT_SECRET` are documented in `backend/.env.example`.
- **Merging:** ARB files merged as JSON (`onl_*` + `ord_*`); module imports merged.

## Decisions taken during the build (on top of PLAN section 6)

- Packaging and delivery fee are stored as two charge lines on the POS order (status SERVED, never sent to the
  kitchen). Own orders tax them at the food rate. Aggregator and online orders get no service charge, and
  aggregator orders skip rounding so platform amounts stay exact.
- An `AGGREGATOR` payment is refused on non-aggregator orders (`AGGREGATOR_TENDER_NOT_ALLOWED`).
- Printed KOT/bill text is ASCII: "SWIGGY #SWG-4821 - less spicy", and "GST paid by e-commerce operator (Sec 9(5))".
- `settleExternal` / `voidExternal` refuse `DAY_LOCKED` once the day is Z-locked. A platform "Completed" that arrives
  after the Z lock becomes a note on the order instead of being retried. Settle it by hand the next day.
- Mock menu, item and store jobs end **SENT** (real UrbanPiper jobs end CONFIRMED when their callback arrives).
- The UrbanPiper **store toggle endpoint is a best guess** (`POST /hub/api/v1/location/`). Check it against their
  docs before go-live. The order status, menu and item toggle calls follow their published API.
- `GET /online/channels/status` lets cashiers see pause and enable state without `online.manage`.
- Own ordering:
  - OTPs and rate limits are kept in memory: fine for one API instance; use a shared store before scaling out.
  - New customers from the ordering page are tagged with the QR guest source (there's no separate "online" source).
  - The quote uses the cart's highest GST rate; the POS order recomputes tax per line.
- Settlements are per outlet.

## Before running

```bash
cd backend && npx prisma migrate deploy && npx prisma generate && npm run seed
```

The seed adds, at Main outlet:
- Swiggy (Mock, +10 % rounded to ₹5) and Zomato (Mock, no markup), both enabled;
- Own ordering, enabled, as in the exit test, open 11:00–23:30;
- food types and the Delivery-apps flag on the six food items. Chocolate Brownie has no image, so it's flagged.

No new logins: use `priya` (manager), `ravi` (cashier) and `riya` (accountant) as before.

For real UrbanPiper:
1. Set `CHANNEL_SECRET_KEY` and `PUBLIC_API_URL`.
2. Enter the username, API key and biz id in Settings → Online channels.
3. Copy the webhook URL into UrbanPiper.
4. Set each channel's provider to UrbanPiper and its store ref to the UrbanPiper location ref.

## Pilot test script

The exit test from PLAN.md:

1. **Settings → Online channels:** check Swiggy, Zomato and Own; markup, prep, accept-within; own pincodes, fees,
   hours. Copy the public link `/o/MAIN`.
2. **Channel menu → Swiggy:**
   - Biryani ₹420, Paneer Butter Masala ₹375;
   - no liquor;
   - Brownie flagged "No image";
   - Publish → force → the sync log shows SENT.
3. **Online orders → Simulate order (Swiggy):**
   - the banner rings on any screen;
   - Accept with 25 min → the POS order SWG-…, total ₹1,195, tax ₹0 with the §9(5) note;
   - the KOT prints with the channel, number, OTP and "less spicy".
4. **KDS:** bump both tickets → Food ready.
   - Simulate status "Dispatched" with a rider → Out.
   - Simulate "Completed" → Done; the POS order is paid by AGGREGATOR with no invoice.
5. **86 and pause:**
   - 86 Paneer Butter Masala → item-disable jobs for Swiggy and Zomato in the sync log; back in stock → enable;
   - Pause store 30 min → a store-off job, which resumes by itself.
6. **Needs attention:** simulate a Zomato order with an unknown item → "Needs attention". Accept is blocked; Map item
   → accept, or Reject with `invalid_item`.
7. **Own ordering** on a phone at `/o/MAIN`:
   - 2 × Paneer Butter Masala, delivery to 641004 → quote ₹777;
   - 641035 is refused;
   - OTP: the code is in the API log with `WHATSAPP_DRIVER=log`;
   - cash on delivery → tracking shows Placed;
   - the staff board: Accept → Ready → Dispatch (rider name and phone) → Complete with Cash;
   - the tracking page and WhatsApp log follow each step; the POS order has a GST invoice.
8. **Accounting → Settlements → New:**
   - Swiggy, this week → expected ₹1,195;
   - enter commission 263, GST 47.34, TDS 12, payout 872.66 → difference 0.00;
   - Post → the journal in Ledger.
9. **Reports:**
   - the Channels card shows Swiggy and Own, with commission 22.0 % and realisation 73.0 %;
   - Day close shows the channel split, with Aggregators outside cash expected.

## Known gaps

- **Not checked against real UrbanPiper:** the payload parsers are tolerant, but field names should be confirmed with
  their sandbox. The store toggle endpoint is a guess.
- **No sound on web:** `SystemSound.alert` is silent in Flutter web, so the banner flashes but doesn't ring in the
  browser. An audio plugin is a small follow-up, and the sound is behind one provider.
- **One API instance only for own ordering:** OTP storage and rate limits are in memory.
- **Platform "Completed" after the Z lock:** it is noted, not settled automatically.
- **86 toggle and rollback:** the 86 toggle job is queued inside the stock transaction, so a rolled-back stock
  movement could leave a toggle job behind (harmless: the next 86 change corrects it).
- **Auto-accept cashier picker:** it lists users only for people with Users & roles access.
- **Translations:** Tamil and Hindi strings are English copies.
- **Out of scope** (D-10):
  - online prepayment (payments phase);
  - direct Swiggy/Zomato APIs;
  - settlement file import;
  - map-radius delivery;
  - rider tracking;
  - multi-brand kitchens.
