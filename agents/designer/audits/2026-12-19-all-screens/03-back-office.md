# Back-office screens

Users: owner, manager, accountant, store keeper, head office. Devices: laptop
web first, then owner's phone, sometimes the till tablet after close. These
screens are judged on how fast an owner finds an answer and how easy bulk
work is.

Pattern reference for all data pages: list on the left, detail on the right
on tablet and web (Square Dashboard, Toast Web, Linear, Stripe); full-screen
detail on phone; bulk select with a floating action bar (Material 3
Expressive floating toolbar).

---

## Shell and navigation

`core/shell/app_shell.dart`, `mobile_nav.dart`, `nav_registry.dart`,
`command_palette.dart`

**Works today**
- Breakpoints: full side nav ≥ 1280, icon rail 768 to 1279, phone footer bar
  with 4 persona-picked tabs plus More. Ctrl K command palette. Pinned pages.
  Outlet switcher. Notifications panel. Locked items show an Upgrade chip.
- This is already close to Material 3 Expressive (rail on medium and larger,
  short bar on phone).

**Behind the market**
- 45 entries in 5 groups; **Settings alone has 18**, Sales has 11. Toast Web
  and Square Dashboard put settings behind one "Settings" home with search and
  cards per area.
- The rail at 768 to 1279 shows icons only; Material 3 Expressive's rail can
  expand in place to show labels and secondary pages instead of a drawer.
- Module selling (PM proposal #3) will add and remove whole groups; the nav
  should be grouped by module so a locked module is one row, not ten.
- Glass sidebar is right per Liquid Glass (navigation layer), keep it.

**Options**

| | A. Trim | B. Module groups + Settings home (recommended) | C. App launcher |
| --- | --- | --- | --- |
| What | Keep groups; move rarely used items under More | Nav groups = modules (POS, Bar, Kitchen, Guests, Menu & stock, Accounts, People, Online, Head office). Each group collapses. All 18 settings move to one **Settings** page: search box + cards by area, each card opens the existing page. Rail expands in place on tablet | A home grid of module tiles (Zoho, Odoo style); each module has its own nav |
| Clicks to reach Tax settings | 2 | 2 (Settings, Tax) or Ctrl K | 2 |
| Pros | Smallest change | Fits module selling; shorter nav; matches Toast and Square | Clear for very large ERPs |
| Cons | Still long | One new page to design | Extra hop on every visit |

**Recommendation:** B.

---

## Dashboard

`/dashboard` · `dashboard_screen.dart`

**Works today:** outlet `AppSegmentedBar`, today's revenue, top products,
recent orders, all-outlets panel.

**Behind the market**
- One number with no comparison. Toast's dashboard shows Net sales, Labour
  cost, Guest count and Top items, each with % change against prior week or
  same week last year, and every value opens the full report. Head office
  (`/ho`) already has "change vs previous period"; dashboard does not.
- No trend chart, no hour-by-hour sales (owners check the peak).
- Raw `₹${…}` (X3) and raw `Error: $e` (X5).
- On phone the owner wants a Toast Now style glance: 3 or 4 numbers and a
  live "open checks" count.

**Options**

| | A. KPI strip | B. KPI cards + trend + drill-down (recommended) | C. Role dashboards |
| --- | --- | --- | --- |
| What | 4 KPI tiles with % change and icon arrow | Period `AppSegmentedBar` (Today, Week, Month); 4 KPI cards (Net sales, Orders, Avg bill, Covers; Labour % when payroll lands) with % change, arrow icon and sparkline; hourly sales bar chart; top items with change; each card opens its report | Different first page per persona: cashier sees open checks and day close; owner sees money; chef sees KDS stats |
| Pros | Quick | Matches Toast; reuses HO maths | Most relevant per user |
| Cons | No drill-down | Needs a chart component (follow `dataviz` rules) | More to design and maintain |

**Recommendation:** B, with C's idea limited to the phone footer tabs that
already vary by persona.

---

## Menu and products

`/menu`, `/menu/products/:id`, categories, modifiers, combos, happy hours,
availability, outlet prices

**Works today:** product list, editor with variants, modifier groups, tax
class and 86 switch; categories, modifier groups, combos, price rules,
availability by station, outlet prices with an adjust dialog.

**Behind the market**
- Editor is one long form; Square and Toast split into sections with a sticky
  save bar and a live preview of the POS tile.
- No bulk edit (select 20 items, change tax or price by 5%); outlet prices has
  a dialog, menu list does not.
- No veg / non-veg / egg field on the POS tile (only on online ordering).
- Availability and product editor use `ChoiceChip` rows for stations and
  options (X4).
- Products list raw `₹${…}` and raw error (X3, X5).

**Options:** A. Sectioned editor with sticky save and POS preview. B. **List
+ side editor on web and tablet, bulk select with floating toolbar, inline
price edit** (recommended). C. Spreadsheet grid view for large menus (Petpooja
offers Excel import; the AI assistant here already imports menus).
**Recommendation:** B, with C as a "Grid" toggle later.

---

## Inventory, stock count, procurement, supply

`/inventory` (7 tabs), `/stock-count`, `/procurement` (4 tabs), reorder, PO,
GRN, `/supply`

**Works today:** KPI tiles plus tabs; purchase orders with status count chips;
GRN against PO; reorder suggestions; supply requests, incoming, dispatch
board, production; a central kitchen opens on Incoming.

**Behind the market**
- Seven tabs on inventory overflow on tablet; MarketMan and Restroworks group
  them as Stock, Movements (transfers, wastage), Counts.
- Stock count should be a phone-first, one-item-at-a-time counter with a big
  number pad and barcode scan (MarketMan, Square for Retail), not a table.
- Supply board uses `ChoiceChip` for When (X4).
- Liquor stock needs bottle + peg units side by side (ties to excise
  registers, PM proposal #1).

**Options:** A. Regroup tabs to 3 and use scrolling `AppSegmentedBar` for
filters. B. **A + phone stock-count flow (scan or search, keypad 64 dp keys,
next item)** (recommended). **Recommendation:** B; design excise registers in
the same visual language when that feature starts.

---

## Accounting

`/accounting` (8 tabs: day close, expenses, ledger, payables, receivables,
bank, chart of accounts, P&L)

**Works today:** header actions (Export, X-report, Record expense); bank
reconciliation; P&L with presets; expenses with `AppSegmentedBar`.

**Behind the market:** 8 tabs is a lot for a restaurant owner. P&L presets
and Z reasons use `ChoiceChip` (X4). Owners think in two jobs, daily cash
(day close, expenses) and books for the CA (ledger, payables, receivables,
bank, chart, P&L), so the tabs can split the same way. A GST summary
(GSTR-1 / 3B view) is what Indian owners and their CA ask for first.

**Options:** A. Two groups: Daily and Books, each with ≤ 4 tabs (recommended).
B. Keep tabs, add a GST summary tab. **Recommendation:** A, and add GST
summary inside Books.

---

## Staff, HR, my shifts

`/staff`, `/settings/hr`, `/my-shifts`

**Works today:** roster with copy last week and publish; leave with
`AppSegmentedBar`; phone-first My shifts with clock status, swaps, tips,
leave balance. My shifts is at market (similar to 7shifts and Homebase).

**Behind the market:** roster is a table; 7shifts and Deputy use a
drag-and-drop week grid with labour cost per day. Clock dialog uses
`ChoiceChip` (allowed, it is in a dialog; should be `PosChoiceChip`).

**Options:** A. Week grid with drag and labour cost row (recommended for web).
B. Keep table, add a day view on phone. **Recommendation:** A on web and
tablet, B on phone.

---

## Customers, bookings, loyalty

`/customers` (Customers, Reservations, Loyalty tiers), `/customers/:id`

**Works today:** one screen with three tabs; customer detail; reservation
panel.

**Behind the market:** no visits or spend timeline on the customer page
(SevenRooms and Toast guest book show visits, favourite items, tags, notes);
reservations is a list, not a day timeline.

**Options:** A. Customer profile with header stats (visits, spend, last
visit, favourite) and a timeline (recommended). B. Reservations timeline view
(floor plan option C). **Recommendation:** A now, B with floor plan.

---

## Online orders

`/online`, channel menu, settlements, online settings

**Works today:** five-column board (New, Preparing, Ready, Out, Done today)
with tabs on phone; detail drawer; accept and reject; channel menu; settlements.
Column board is what UrbanPiper and Petpooja use.

**Behind the market:** no aggregator badge (Swiggy, Zomato, own site) with
logo colour and name on the card; no accept countdown (aggregators cancel
after a few minutes); new-order sound and full-screen alert are standard.

**Options:** A. Card badge with channel name + icon, countdown ring on New,
loud alert with snooze (recommended). B. Merge online orders into the POS
order list. **Recommendation:** A.

---

## Head office and franchise

`/ho`, `/franchise`

**Works today:** HO dashboard with period `AppSegmentedBar`, change vs
previous period, approvals, outlet table and outlet cards below 1000 px.
Franchise royalty statements and statement of account.

**Behind the market:** fine for now. Align HO KPI cards with the new
dashboard cards (one component) so the two pages look the same.

---

## AI assistant

`/ai`

**Works today:** chat left, import work right, stacked below 1000 px.

**Behind the market:** Toast IQ and Square's Ask AI answer questions like
"how were sales yesterday" from inside the back office, next to the page the
owner is on, not on a separate page.

**Options:** A. Keep page; add an "Ask AI" entry in the Ctrl K palette.
B. Side panel from any page, keeping the import view as a full page
(recommended). **Recommendation:** B.
