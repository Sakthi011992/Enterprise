# Screen audit: every screen against current market designs

- **Date:** 19 Dec 2026
- **Status:** Research brief. Nothing is built and no Canva designs are made
  until the owner picks an option for each screen group.
- **Scope:** all 85 or so screens in `frontend/lib` (phone, tablet, web; light
  and dark; Frosted Glass theme). Back office, till, kitchen, guest-facing and
  platform screens.
- **Product context:** modular ERP for pubs and restaurants, sold as separate
  modules or together, later hotel and resort. India first.

## How this audit was done

1. Listed every route in `core/router/app_router.dart` and every menu entry in
   `core/shell/nav_registry.dart` (45 entries in 5 groups).
2. Read the layout code of each screen and the shared kit in `core/ui/`, and
   checked it against the Designer rules in [`../../AGENT.md`](../../AGENT.md).
3. Researched live (links in [Sources](#sources), all looked at on 19 Dec
   2026): Toast, Square, Lightspeed, Petpooja, Razorpay POS, Material 3
   Expressive, Apple Liquid Glass, Mobbin.

**Limit:** this pass is based on the code, not on screenshots of the running
app (the hosted demo is not reachable from the design workspace). A visual pass
with screenshots of each screen at phone, tablet and web sizes should follow
before the Canva designs.

## Files

| File | Screens |
| --- | --- |
| [01-till-and-kitchen.md](01-till-and-kitchen.md) | POS quick start, order workspace, pay, floor plan, bar tabs, KDS, ready to serve, orders, day close, PIN sign-in |
| [02-guest-facing.md](02-guest-facing.md) | Table QR ordering, online ordering, booking, walk-in queue (public and host), queue monitor, kiosk display |
| [03-back-office.md](03-back-office.md) | Shell and navigation, dashboard, menu and products, inventory, procurement, supply, accounting, staff and HR, customers, online channels, head office, franchise, AI assistant |
| [04-settings-and-platform.md](04-settings-and-platform.md) | Sign-in, outlet picker, all settings pages, appearance and theme editor, subscription, monitoring, platform console |

Each file gives, per screen or screen group: **what works today**, **what is
behind the market**, **2 or 3 options** with tap counts where the till is
involved, and a **recommendation**.

## Rules every option follows

These are the Designer rules, applied to every screen in this audit.

| Rule | Check |
| --- | --- |
| **No stacked full-width option buttons** | Top-of-screen choices use `AppSegmentedBar` (equal width on phone, capped on web, scrolls when it overflows). In-dialog choices use `PosChoiceChip`. |
| **Till speed** | The most common task takes the fewest taps. Tap counts are given for till screens and compared with Toast or Petpooja where known. |
| **Touch targets** | 48 dp minimum everywhere; **56 dp or more** for till actions (add item, send KOT, pay); 8 dp between targets. |
| **Readability on glass** | Text meets WCAG AA (4.5:1, 3:1 for large text) on the worst-case backdrop. Prices, totals and dense tables sit on `raised`, never on bare blur. |
| **Money** | Tabular figures, ₹ with Indian grouping (1,00,000) through `formatRupees`. |
| **Status** | Never colour alone: icon or label with every colour. |
| **One hand on phone** | Primary action in the bottom third. |
| **Light and dark** | Every screen in both. |

## Cross-cutting findings

These affect many screens at once, so fixing them in the shared kit gives the
biggest gain for the least work.

| # | Finding | Where | Why it matters |
| --- | --- | --- | --- |
| X1 | **Glass is used on the content layer.** `GlassBlur` frosts every card, the top bar and the sidebar. Apple's current guidance keeps glass for the control and navigation layer only and uses solid or thick materials for content. | `core/theme/glass.dart`, every `AppCard` | Busy backdrops behind cards lower contrast of prices and tables, and blur on many cards costs frame time on low-end Android tills. |
| X2 | **Till buttons are 52 dp, below the 56 dp rule.** POS density maps to `AppControlSize.lg` = 52. Variant chips on product cards are 36 dp high with 12 px text. | `core/theme/token_ext.dart`, `pos_product_grid.dart` | Missed taps at a busy bar, wet hands, and harder reading for older staff. |
| X3 | **Money not always in Indian grouping.** 45 places build `₹${value}` by hand instead of `formatRupees`, so ₹125000 shows instead of ₹1,25,000. | dashboard, floor plan, orders, day close, kiosk, combos, products and others | Breaks rule 8 and looks unfinished to Indian owners. |
| X4 | **Selectors are mixed.** Top-of-screen choices use four different widgets: `AppSegmentedBar` (9 screens), Material `TabBar` (14), `ChoiceChip` rows in a `Wrap` (floor areas, KDS stations, availability, P&L presets, supply board) and dropdowns. | many | Each screen feels different; chip rows wrap into stacked lines on phones, which is the pattern the owner asked to remove. |
| X5 | **Raw error text.** Ten screens show `Error: <exception>` instead of `ErrorState` with a retry. | dashboard, products, settings, branding, localisation, kiosk admin and display | Confuses staff; leaks technical detail on public screens like the kiosk. |
| X6 | **Flat, long menu.** 45 entries; Settings alone has 18. Market back offices (Toast Web, Square Dashboard) group settings into a searchable settings home. | `nav_registry.dart` | Owners hunt for pages; new modules will make it longer. |
| X7 | **Dashboards show numbers without comparison.** Today's revenue has no "vs last week" and no trend. Toast's dashboard shows every KPI with % change against a chosen period, and drills down on tap. | dashboard, HO, franchise | Owners judge a number by its change, not its size. |

### Shared-kit options (fix once, every screen benefits)

**X1: glass**

| Option | What | Pros | Cons |
| --- | --- | --- | --- |
| **A. Glass for chrome only** (recommended) | Top bar, side rail, phone tab bar, sheets' grab handle area and floating toolbars stay frosted. Cards, tables, tickets and dialogs become solid `raised` (alpha 0.85 to 0.95 light, solid tint dark). The colour backdrop still shows in gutters. | Matches Liquid Glass guidance; readable prices; cheaper to render. | Less "glassy" feel on content-heavy pages. |
| B. Thick glass for content | Keep blur on cards but raise surface alpha (light `#E6FFFFFF`, dark `#3DFFFFFF`) and add a 35% dim under text on busy areas. | Keeps the look everywhere. | Still costs blur per card; contrast still depends on backdrop. |
| C. Per-device setting | Till and KDS devices use solid surfaces; web and owner phone keep full glass. | Best of both where it matters. | Two looks to design and test. |

**X2: touch targets.** Raise `controlLg` in POS density to 56 and make product
cards one 56 dp+ tap each (variants open a sheet, see till file). No real
alternative here; it is a rule.

**X3 and X5:** engineering clean-up, no design choice. Listed so the Developer
agent can take them with the first redesign PR.

**X4: selectors.** One rule: a single row of 2 to 5 peers at the top of a page
is `AppSegmentedBar`; more than 5 or user-defined lists (areas, stations,
outlets) is a scrolling `AppSegmentedBar` that never wraps; page sections with
their own content stay `TabBar`. Chip rows that wrap are removed.

**X6: navigation** is covered in [03-back-office.md](03-back-office.md#shell-and-navigation).

## Priority

Ranked by how often the screen is used, money at stake and how far it is behind
the market. P1 first.

| Priority | Screen or group | Main gap | File |
| --- | --- | --- | --- |
| **P1** | POS order workspace | 7 small action buttons under the ticket, 36 dp variant chips, no seat or course view | [01](01-till-and-kitchen.md#2-pos-order-workspace) |
| **P1** | Pay screen | UPI is a typed reference field, not a QR on screen; no customer-facing QR | [01](01-till-and-kitchen.md#3-pay-screen) |
| **P1** | Floor plan | Tiles in a wrap, not a spatial map; no timers or spend on tiles; area chips wrap | [01](01-till-and-kitchen.md#4-floor-plan) |
| **P1** | Shared kit (X1 to X5) | Glass on content, 52 dp till buttons, money format, mixed selectors, raw errors | this file |
| **P2** | POS quick start | Good after PR #19; tables grid should match the floor plan | [01](01-till-and-kitchen.md#1-pos-quick-start) |
| **P2** | KDS and ready to serve | At market for colour timers and all-day; station chips wrap; text size not adjustable | [01](01-till-and-kitchen.md#6-kitchen-display-kds) |
| **P2** | Shell and navigation | 45 flat entries, 18 settings; no settings home | [03](03-back-office.md#shell-and-navigation) |
| **P2** | Dashboard | No comparison, no trend, no drill-down, raw ₹ | [03](03-back-office.md#dashboard) |
| **P2** | Table QR ordering (guest) | Good base; needs UPI pay at table and group order | [02](02-guest-facing.md#1-table-qr-ordering) |
| **P3** | Bar tabs, orders, day close | Work today; list density and close-out flow | [01](01-till-and-kitchen.md) |
| **P3** | Online orders board | Column board is right; needs aggregator badges and accept timer | [03](03-back-office.md#online-orders) |
| **P3** | Menu, inventory, procurement, accounting, HR, CRM | Data tables work; need list-detail on tablet and bulk edit | [03](03-back-office.md) |
| **P4** | Booking, queue, kiosk, monitor | Fine for now; polish when signage work starts | [02](02-guest-facing.md) |
| **P4** | Settings, appearance, platform | Admin-only; fold into settings home | [04](04-settings-and-platform.md) |

## What the owner needs to decide

For each P1 and P2 item, pick A, B or C (or ask for changes). The Designer
then builds Canva screens for the picked options only, phone 390×844, tablet
1180×820, web 1440×900, light and dark, and writes a handoff note per feature
under `designs/`.

The recommended set, if the owner wants one answer: **X1-A** (glass for chrome
only), **POS workspace B** (action bar + overflow), **Pay A** (QR-first tender),
**Floor plan B** (spatial map with list toggle), **Navigation B** (grouped rail
+ settings home), **Dashboard B** (KPI cards with comparison).

## Sources

Market lane:
- Toast new POS ordering screens: https://support.toasttab.com/article/New-POS-Experience-Ordering-Screens
- Toast managing tables (floor, timers, server colours): https://support.toasttab.com/en/article/New-POS-Managing-Tables
- Toast KDS ticket appearance: https://support.toasttab.com/article/Customize-the-Appearance-of-KDS-Tickets
- Toast reporting dashboard (KPI with % change, drill-down): https://support.toasttab.com/article/How-to-Use-the-Toast-Reporting-Dashboard
- Toast Mobile Order & Pay guest flow: https://support.toasttab.com/article/Guest-Experience-for-Toast-Mobile-Order-Pay
- Toast Now owner app: https://support.toasttab.com/article/Get-Started-with-the-Toast-Now-App
- Square for Restaurants features (dark mode for bars, split by seat or item): https://squareup.com/help/article/8179-understand-improvements-to-square-for-restaurants
- Square KDS (4 to 10 columns, yellow and red timers, fired and held all-day counts): https://squareup.com/help/us/en/article/7944-get-started-with-square-kds-android
- Lightspeed Restaurant K-Series: https://www.lightspeedhq.com/pos/restaurant/
- Petpooja billing (3-click order, KOT, bill QR, offline): https://www.petpooja.com/billing
- Petpooja KDS: https://www.petpooja.com/kds
- Razorpay POS Growth DQR (customer screen with dynamic UPI QR, offers, loyalty; launched Dec 2025): https://razorpay.com/newsroom/razorpay-pos-launches-growth-dqr-a-checkout-device-unifying-offers-loyalty-upi-on-a-single-screen/
- Razorpay dynamic soundbox: https://razorpay.com/docs/pos/dynamic-soundbox
- Pine Labs Duo (merchant + customer screens): https://www.pinelabs.com/products/duo-pos-machine
- Toast IQ assistant: https://support.toasttab.com/en/article/Toast-IQ-Overview
- Square Ask AI: https://squareup.com/help/ca/en/article/8516-use-ask-ai-to-get-insights-about-your-business
- Yelp for Restaurants AI guest management (Jun 2026): https://restauranttechnologynews.com/2026/06/yelp-for-restaurants-brings-ai-powered-guest-management-to-reservations-waitlists-and-front-of-house-operations/
- SevenRooms on waitlist apps: https://sevenrooms.com/blog/restaurant-waiting-list-app/

Design-world lane:
- Apple HIG, Materials (Liquid Glass for controls and navigation, not content; regular vs clear; 35% dim): https://developer.apple.com/design/human-interface-guidelines/materials
- Material 3 Expressive: button groups and split buttons: https://proandroiddev.com/material-3-expressive-design-a-new-era-9ea77959a262
- Material 3 Expressive navigation (flexible nav bar, expandable rail replaces drawer): https://9to5google.com/2025/05/14/material-3-expressive-navigation/
- Material 3 Expressive toolbars: https://9to5google.com/2025/05/18/material-3-expressive-toolbars/
- Mobbin, web point of sale screens: https://mobbin.com/explore/web/screens/point-of-sale-design
- Mobbin, mobile checkout screens: https://mobbin.com/explore/mobile/screens/checkout

Fit checks: WCAG 2.2 (https://www.w3.org/TR/WCAG22/), NPCI UPI
(https://www.npci.org.in/what-we-do/upi/product-overview).
