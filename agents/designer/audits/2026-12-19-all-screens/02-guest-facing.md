# Guest-facing screens

Users: guests on their own phones, guests at a kiosk, people waiting in a
queue, and TVs in the venue. These pages are the brand in the guest's hand, so
they follow food-delivery and fintech habits more than POS habits.

India fit for every guest page: veg / non-veg / egg mark on every dish (FSSAI
habit), Hindi and regional language switch, UPI first, WhatsApp for updates,
fast on a low-end Android over 4G.

---

## 1. Table QR ordering

`/t/:qrToken` · `features/guest/` (light only, own palette, three layouts)

**Works today**
- Join table, verify phone by OTP, browse with tabs and search, cart, table
  order view, call a waiter, ask for the bill. Phone, tablet and desktop
  layouts. Guest rounds go to staff in `/service/guest-orders` for confirm.
- Totals through `formatRupees`.

**Behind the market**
- **Pay online is a placeholder.** Toast Mobile Order & Pay lets the guest pay
  and tip from the phone; in India, Swiggy Dineout, Zomato Pay and District
  settle the bill by UPI with an offer at the table.
- No group ordering. Toast lets one guest start a group and others join from
  a list at the same table, with a shared cart.
- No veg / non-veg mark on the table menu (the online ordering page has one,
  `FoodDot`).
- Light only; a dark pub at night makes a white page glare. Square offers a
  dark display for low-light bars.
- No "order again" from history.

**Options**

| | A. Pay-at-table first (recommended) | B. Group order first | C. Menu-only + call waiter |
| --- | --- | --- | --- |
| What | Sticky bottom bar: "View bill ₹…" → bill with split by item or equally → UPI intent (opens the guest's UPI app) → success with WhatsApp receipt. Veg marks, dark mode by venue theme | Join a group at the table, shared cart with names on lines, one person sends | For venues that do not want guest ordering: menu, call waiter, ask bill |
| Taps: guest pays the full bill | 3 (View bill, Pay by UPI, confirm in UPI app) | – | – |
| Pros | Turns tables faster; India's most-asked feature | Fits groups at pubs | Simple |
| Cons | Needs gateway UPI | More states to design | No revenue upside |

**Recommendation:** A, then B. C is a settings switch, not a new design.

---

## 2. Online ordering (own website)

`/o/:outletCode`, `/o/s/:publicToken` · `features/online_order/`

**Works today:** open / closed, pickup / delivery toggle, category chips,
two-column menu from 900 px, floating cart bar, cart sheet, checkout, tracking
stepper with ready-by time, rider, call outlet, cancel while placed. Veg mark.
This is close to the Swiggy / Zomato pattern guests already know.

**Behind the market**
- Category chips should be a scrolling, sticky `AppSegmentedBar` that tracks
  scroll position (Swiggy, Zomato and Toast online ordering all do this).
- No "Bestseller" or "Must try" tags, no item photos in a hero size, no
  reorder. Tracking polls every 15 s; fine, but a WhatsApp status message is
  what Indian guests watch.

**Options:** A. Polish (sticky scroll-spy categories, tags, photo cards,
WhatsApp updates) (recommended). B. Full storefront with banners and offers
(ties into brand campaigns later). **Recommendation:** A.

---

## 3. Public booking

`/book/:outletCode`, `/book/s/:publicToken` · `features/reservations/presentation/public/`

**Works today:** date, guests and area give a slot grid with full slots struck
out; name, mobile, occasion, WhatsApp consent; request then venue confirms;
all edge states.

**Behind the market:** date is a field, not a horizontal date strip (District,
OpenTable, BookMyShow use a 7-day strip); party size should be a stepper or a
1 to 8+ `AppSegmentedBar`; struck-out slots are colour plus strike, good.

**Options:** A. Date strip + party `AppSegmentedBar` + slot grid, one page
(recommended). B. Three-step wizard. **Recommendation:** A (fewer taps: 4).

---

## 4. Walk-in queue: join, status, host desk, new token

`/q/:outletCode`, `/q/s/:publicToken`, `/queue`, new token screen

**Works today:** phone-first join; paused and self-join-off states; host desk
with stats, suggestion banner, filters, list actions, side panel for a new
token and a WhatsApp replies feed; phone layout with cards. This matches Yelp
Guest Manager and Waitwhile.

**Behind the market:** host filters (Waiting, Called, Seated) should be one
`AppSegmentedBar`; estimated wait on the guest status page should be large and
live with a "You are 3rd" line; quoted wait should come from history, not a
fixed number (Yelp for Restaurants added AI guest management in June 2026).

**Options:** A. Polish as above (recommended). B. Merge queue into the floor
plan as a "Waiting" side list (Toast Tables does this). **Recommendation:** A
now, B when floor plan B is built.

---

## 5. Queue monitor (TV)

`/queue/monitor` · `monitor_screen.dart`

**Works today:** fixed design canvas scaled to any TV, language strip with
native names, rotating languages without blank frames. Good engineering.

**Behind the market:** none on function. Visual: should follow the signage
design (spec 1.17) so brand ads and queue share one player. Hold until the
signage design.

---

## 6. Kiosk display

`/kiosk` · `kiosk_display_screen.dart`

**Works today:** `PageView` of featured items, exit for staff.

**Behind the market**
- Shows `Error: $e` on failure (X5) on a public screen.
- It is a slideshow, not a self-order kiosk. McDonald's, KFC India and
  Square Kiosk let guests order and pay by UPI or card at the kiosk.
- Exit text at 38% opacity is unreadable by design, fine for staff-only, but
  needs a long-press or PIN, not just low contrast.

**Options:** A. Keep as display; fold into signage (recommended for now).
B. Self-order kiosk (large tiles, upsell, UPI QR pay). **Recommendation:** A;
B is a new feature for the PM agent to weigh.
