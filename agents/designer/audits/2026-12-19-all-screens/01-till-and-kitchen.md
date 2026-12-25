# Till and kitchen screens

Users: cashier, captain, bartender, kitchen, manager. Devices: 10 to 15 inch
till tablet (landscape, the main target), captain phone, kitchen TV or tablet.
These screens decide how fast a bill goes out, so they come first.

Tap counts assume a dine-in table with 3 items, one of which has a variant.

---

## 1. POS quick start

`/pos` · `pos_screen.dart` `_QuickStart`

**Works today**
- Order type is a 4-way `AppSegmentedBar` (Dine-in, Bar, Takeaway, Delivery)
  after PR #19. Matches the owner's rule and the B mock in `ui-mocks/`.
- Tables show as tiles with name, seats and a status badge (label + colour).
- Guest count prompt, cash in/out and Open tab are one tap away.

**Behind the market**
- Tiles sit in a `Wrap`, so tables do not keep their room position; Toast and
  Lightspeed show the same floor map here as on the floor plan.
- No timer, spend or server on a running table tile. Toast shows guest count,
  time since open, total spend and server initials on every active tile.
- Guest count prompt is a wrap of number buttons; Petpooja and Toast allow
  skip (default to seats) so a walk-in takes one tap less.
- Takeaway and delivery start with a single centred button; no customer phone
  field up front, which Indian takeaway and delivery always need for the bill
  and WhatsApp receipt.

**Options**

| | A. Keep tiles, add data | B. Reuse floor plan (recommended) | C. List-first |
| --- | --- | --- | --- |
| What | Same wrap of tiles; add timer, spend and server initials on running tiles; "Skip" on guest prompt | Quick start shows the same spatial map as Floor plan for Dine-in and Bar, with a list toggle; Takeaway and Delivery show a phone field plus "Start" | A sortable list of open checks with a big "+ New" button (Toast "All checks" style) |
| Taps to start a dine-in order | 2 (table, guest count) or 1 with skip | 2 or 1 with skip | 3 (New, table, guests) |
| Pros | Smallest change | One mental model for staff; spatial map is what Toast, Lightspeed and Petpooja use | Best for QSR and bar counters with no tables |
| Cons | Still not spatial | Depends on floor plan redesign | Slower for table service |

**Recommendation:** B. Staff learn one map. For bar-only outlets, default to
the list view from option C via the toggle.

---

## 2. POS order workspace

`/pos/:orderId` · `pos_screen.dart` `_OrderWorkspace`, `pos_product_grid.dart`,
`pos_ticket_panel.dart`. Side ticket above 1024 px; bottom sheet below.

**Works today**
- Category list, search, favourites and combos; product grid; ticket on the
  right on tablet. Same three-zone layout as Toast, Square and Petpooja.
- Line status chips (New, Sent, Served), seat badge, happy-hour badge.
- Primary actions are clear: "Send KOT/BOT (n)" and "Pay ₹…" full width at
  the bottom of the ticket, in thumb reach.
- Offline queue with a pending screen.

**Behind the market**
- **Seven ghost buttons in a row** under the ticket (Hold, Split, Discount,
  Transfer, Void item, Print bill, Close table). They wrap into 2 rows on
  smaller tablets and are 52 dp tall. Toast keeps only Hold, Stay, Send, Print
  and Pay at the bottom and moves the rest to a ⋯ overflow on the check.
- **Variant chips on product cards** are 36 dp high with 12 px text; peg,
  bottle and pitcher choices on a bar menu are the most-tapped targets in a
  pub. Needs 56 dp.
- No **seat and course grouping** in the ticket. Toast groups lines by seat
  and by course and lets the server fire a course. The spec lists courses and
  seat-wise ordering (1.1).
- Tapping a line opens separate dialogs; Toast opens one line panel (qty,
  repeat, delete, seat, course, note, discount) at the bottom.
- No quantity keypad: "3 × Kingfisher" takes 3 taps on the card.
- Product cards have no image option; Square promotes photos for faster entry.
  Optional, because many Indian bars prefer text-only for speed.

**Options**

| | A. Tidy current layout | B. Action bar + overflow (recommended) | C. Bar mode |
| --- | --- | --- | --- |
| What | Keep layout; actions become an `AppSegmentedBar`-style icon row; variant chips to 48 dp | Ticket bottom shows only **Send** and **Pay** (56 dp, side by side) plus **Print**. Everything else moves to a ⋯ menu at the ticket header and to a **line panel** that slides up when a line is tapped (qty stepper, seat, course, note, discount, void). Product card = one 56 dp+ tap; items with variants open a variant sheet with 64 dp tiles (Peg 30 ml, 60 ml, Bottle, Pitcher). Ticket groups by seat and course with "Fire course" | A dense variant of B for bar counters: larger product tiles in a 4×n grid, variants shown as split tiles on the card (left half 30 ml, right half 60 ml), a quantity pre-tap row (×2 ×3 ×5) above the grid |
| Taps: 3 items, one with a variant, send | 5 | 6 (variant sheet adds one) | 4 |
| Pros | Least work | Matches Toast; frees space; clean ticket; meets 56 dp | Fastest at a busy bar |
| Cons | Still crowded | One more tap for variant items | Two layouts to keep in step |

**Recommendation:** B as the default, with C as a "Bar mode" density on
devices marked as bar tills, since pubs are the first market. Show the tap
count on the Canva frames.

---

## 3. Pay screen

`/pos/:orderId/pay` · `pay_screen.dart`

**Works today**
- Split whole bill, equally, by seat or by item; share cards with Paid / Due
  badges; tip none / 5% / 10% / custom; cash keypad with Exact; change to give.
- Totals with paise where it matters.

**Behind the market**
- **UPI is a typed amount and a typed reference.** In India UPI is the most
  common tender. Petpooja puts a dynamic QR on the bill; Razorpay's Growth DQR
  (Dec 2025) and Pine Labs Duo show a dynamic QR with the amount on a
  customer-facing screen, and a soundbox confirms it. No typing at all.
- Tenders are listed one under another (Cash, UPI, Card) with fields inside;
  the market shows tenders as large tiles first, then the detail for the one
  picked.
- Split mode is a chip row; four peers should be an `AppSegmentedBar`.
- No "Send bill on WhatsApp" or SMS receipt at the end (spec, Indian habit).

**Options**

| | A. QR-first tender tiles (recommended) | B. Keypad-first | C. Customer display split |
| --- | --- | --- | --- |
| What | Split mode on an `AppSegmentedBar`. Tender row of 3 tiles 72 dp (UPI, Cash, Card) with UPI first. Tap UPI: a large dynamic QR with the amount, "Waiting for payment…" and auto-complete on gateway callback; manual reference only as fallback. Cash: keypad with quick notes (₹500, ₹2,000, Exact). Success screen: Print / WhatsApp / SMS / No receipt | Cash keypad always visible on the right; tender chosen after amount (Petpooja counter style) | As A on the till, plus the QR and total mirrored on a second screen facing the guest (customer display mode from spec 1.17) |
| Taps, UPI full bill | 2 (UPI, then auto) | 3 | 2 |
| Taps, cash with change | 3 (Cash, ₹500, Complete) | 2 | 3 |
| Pros | Fits India; no typing errors; matches Razorpay and Pine Labs devices | Fast for cash-heavy counters | Best guest experience |
| Cons | Needs gateway UPI (PM proposal #2) for auto-complete; static QR until then | UPI still typed | Needs a second display |

**Recommendation:** A now (static outlet QR until gateway UPI lands), C later
with the Display Control Center work.

---

## 4. Floor plan

`/floor` · `floor_plan_screen.dart`; setup at `/settings/floor`.

**Works today**
- Area switch, table tiles with status style and label, side panel with order,
  covers, total, waiter, opened time and actions (Open bill, Start order, set
  status). Edit layout link for managers. Bookings shown.

**Behind the market**
- Areas are `ChoiceChip`s in a `Wrap`; on a phone with 5 areas they wrap into
  stacked rows (owner's rule X4).
- Tables flow in a wrap, not at the grid positions Floor setup already saves
  (`posX`, `posY`, shape). Toast, Lightspeed and
  Square show a spatial map with zoom; Toast shows less data when zoomed out
  and more when zoomed in.
- No timer, spend or server colour on the tile itself; the side panel holds it.
- Totals in the panel use raw `₹${…}` (X3).
- No move by long-press (Toast: press and hold a table to move its order).

**Options**

| | A. Smart grid | B. Spatial map + list toggle (recommended) | C. Timeline |
| --- | --- | --- | --- |
| What | Keep grid; sort by status; add timer, spend, server initials; areas on scrolling `AppSegmentedBar` | Tables at saved x/y with shapes from Floor setup; pinch zoom with two detail levels; areas on scrolling `AppSegmentedBar`; right panel on tablet, bottom sheet on phone; list toggle shows all open checks; long-press to move | Rows = tables, columns = time; bookings and seated parties as bars (SevenRooms / OpenTable style) |
| Taps: open a running table's bill | 2 | 2 (1 with panel hidden) | 2 |
| Pros | Fast to build; works on phone | What staff expect; same map as quick start | Best for booking-heavy fine dine |
| Cons | Not spatial | More design work; positions already exist (Floor setup saves `posX`/`posY` and shape) | Not for pubs on a busy night |

**Recommendation:** B. Keep C as a "Bookings" view inside Customers and
bookings later.

---

## 5. Bar tabs

`/tabs` · `bar_tabs_screen.dart`

**Works today:** table of tabs with guest, pre-auth, spend against limit;
bottle locker tab; actions per row. Uses `AppSegmentedBar` and `TabBar`.

**Behind the market:** up to five buttons per row (Add items, Edit, Close &
pay, Move to table, Void) in a `Wrap`; limit shown as text, not as a bar. Toast
and Square show tabs as cards with a spend meter and one primary action.

**Options:** A. Keep table, replace the button wrap with a row ⋯ menu and one
primary "Add items". B. **Card grid with a spend meter** (green, amber at 80%
with an icon, red over limit with a label), tap = add items, ⋯ = rest
(recommended for tablet; list on phone). C. Merge tabs into the floor plan as a
"Bar" area.

**Recommendation:** B.

---

## 6. Kitchen display (KDS)

`/kds` · `kds_screen.dart`

**Works today (at market)**
- New, Preparing, Ready columns; Start, Bump, Recall, Served; per-second age;
  colour bar green / amber / red with age text; All-day counts; offline
  poller; station filter; QR label for guest orders.

**Behind the market**
- Station filter is a `ChoiceChip` row (X4).
- Fixed text size. Toast offers S to XL, Square 4 to 10 columns and text size.
- All-day does not separate fired and held items (Square does).
- Ticket border does not tell dine-in from takeaway or delivery (Toast colours
  borders by dining option). Needs an icon too (rule: never colour alone).
- The age colour bar is 8 px; across a kitchen it is hard to see. Market KDS
  colour the whole ticket header.

**Options**

| | A. Column board + polish (recommended) | B. Ticket rail | C. Expo split |
| --- | --- | --- | --- |
| What | Keep columns. Station on scrolling `AppSegmentedBar`; ticket header fully coloured by age with icon (clock, warning, alarm); order-type icon + border; text size and column count settings per device; all-day with fired / held | One horizontal rail of tickets, oldest left, bump moves the rail (Fresh KDS / Toast grid style); no columns | Expo device shows every station's progress per order; prep devices show only their items |
| Taps to bump | 1 | 1 | 1 |
| Pros | Small change, big readability gain | Fits more tickets on a TV | Needed for larger kitchens |
| Cons | Columns waste space at quiet times | Staff retrain | More setup |

**Recommendation:** A now, C when outlets with more than two stations sign up.
KDS should default to a dark, high-contrast, non-glass theme (spec section on
device theming already allows this).

---

## 7. Ready to serve

`/service/ready` · `ready_to_serve_screen.dart` (captain phone)

**Works today:** Mine / All, overdue badge with label, Served button per ticket.

**Behind the market:** Mine / All is a `ChoiceChip` pair; should be
`AppSegmentedBar`. Served button sits inside the card, not in thumb reach.
Toast Go and Square push a notification with a vibration when food is ready.

**Options:** A. `AppSegmentedBar` + swipe right to mark served + 56 dp button
(recommended). B. Same plus a persistent "ready" banner on every captain
screen. **Recommendation:** A, then B with push notifications.

---

## 8. Orders

`/orders` · `orders_screen.dart`

**Works today:** `AppDataTable` with status, type, payment and date filters;
detail drawer with reprint, refund, void.

**Behind the market:** totals as raw `₹${…}` (X3); filters are 4 separate
selects; no quick date presets (Today, Yesterday, This week) that Toast and
Square put first; phone shows a squeezed table.

**Options:** A. Date presets on `AppSegmentedBar` + filter sheet + card list on
phone (recommended). B. Saved views ("Unpaid", "Refunds", "Online").
**Recommendation:** A, B later.

---

## 9. Day close

`/reports/day-close` · `day_close_screen.dart`

**Works today:** expected cash, counted cash, variance, history table.

**Behind the market:** single "Cash counted" field. Toast and Petpooja count by
denomination (₹2,000 × n, ₹500 × n …) and show tender totals (Cash, UPI, Card,
Online) side by side before close. No printable or WhatsApp Z-report.

**Options:** A. Denomination counter with live total and variance colour +
icon (recommended). B. Step flow: 1 count cash, 2 check UPI and card against
gateway, 3 review and close, 4 share Z-report. **Recommendation:** A now; B
when gateway UPI lands.

---

## 10. Staff PIN sign-in

`/pin` · `pin_login_screen.dart`

**Works today:** staff list, `PinPad`, "Not you?", device key setup.

**Behind the market:** pad key size depends on the kit (check ≥ 64 dp on a
till); no clock-in on the same screen (Toast and Square show Clock in next to
sign-in); staff list has no photos or initials avatars.

**Options:** A. Avatar grid → PIN pad 72 dp keys, "Clock in" button beside
"Sign in" (recommended). B. PIN only, no list (faster, less private).
**Recommendation:** A.
