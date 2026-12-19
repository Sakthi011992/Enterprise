# Handoff: App navigation (sections + page tabs)

- **Status:** Option picked, designs ready (HTML mocks rendered to images, not Canva)
- **Option picked:** C, "Section rail + page tabs", with the phone rule "3 tabs + N more". Sakthi, 19 Dec 2026 ("C looks good", then "Looks very clean" on the phone version).
- **Images:** [`images/`](images/). Full-size PNGs and the mock HTML source are in the project files under `design-review/2026-12-19/navigation/`.
- **Spec reference:** `docs/ERP_REQUIREMENTS.md` (all modules); audit finding X6 in `agents/designer/audits/2026-12-19-all-screens/03-back-office.md#shell-and-navigation`.
- **Users and context:** everyone who signs in. Owners and managers on web and phone, cashiers and captains on the till tablet and phone, kitchen on the KDS tablet.

## The problem

Today the side nav lists **45 entries** in 5 groups, and Settings alone has 18 (`core/shell/nav_registry.dart`). Owners have to hunt for pages, and every new module (events, excise, hotel rooms) makes the list longer.

## The design in one paragraph

The nav shows **7 work sections and Settings**, nothing else. When you are inside a section, its pages show as **one row of tabs** at the top of the content. On tablet and web the whole row shows. On phone, a section with 4 pages or fewer shows them all, and a section with 5 or more shows **3 tabs and an "N more" tab** that drops down the rest. All 19 settings move to a **Settings home** page with search and cards. The AI Assistant moves to the top bar.

![Grouping map](images/0-grouping-map.jpg)

## Sections (the grouping)

Routes do not change. Only the nav model and the shell change.

| Section | Icon | Pages, in tab order (nav id → label) |
| --- | --- | --- |
| Home | `space_dashboard` | `dashboard` Dashboard, `ho` Head office |
| Sell | `point_of_sale` | `pos` POS billing, `floor` Floor plan, `orders` Orders, `bar-tabs` Bar tabs, `guest-orders` **QR orders**, `online` Online orders |
| Kitchen | `soup_kitchen` | `kds` Kitchen display, `ready` Ready to serve |
| Guests | `groups` | `customers` Customers & bookings, `queue` Walk-in queue |
| Menu & stock (short label "Stock") | `inventory_2` | `menu` Menu & products, `availability` Availability, `online-menu` Channel menu, `inventory` Inventory, `stock-count` Stock count, `procurement` **Purchasing**, `supply` Supply |
| Money | `account_balance_wallet` | `day-close` Day close, `accounting` Accounting, `online-settlements` Settlements, `franchise` Franchise |
| Team | `badge` | `staff` Staff & shifts, `my-shifts` My shifts |
| Settings (bottom of rail) | `settings` | Settings home, see below |
| Top bar | `auto_awesome` | `ai` AI Assistant becomes an icon button next to search |

Label changes, routes unchanged: "Guest orders" → "QR orders", "Procurement" → "Purchasing". Short tab labels on phone: POS, Floor, Orders, Bar tabs, QR orders, Online · Menu, Availability, Channel, Inventory, Count, Purchasing, Supply · Accounts, Day close, Settle, Franchise.

### Later modules

A new module adds a section or pages to one, nothing else. The mocks show **Rooms** (hotel: front desk, housekeeping, room rates) as a locked add-on in the rail. Events and excise registers would fit as pages under Guests and Money.

### Permissions and entitlements

- A section shows only the pages the user's permissions allow (`NavItem.allows`). A section with no allowed pages is hidden.
- Modules not in the plan follow today's rule in `core/entitlements/feature_nav.dart`. Staff don't see them. Admins see them locked with an "Add-on" chip. A section whose pages are **all** locked shows as one locked rail item (Rooms in the mocks), not as a list of locked pages.

## Settings home

![Settings home](images/4-settings-home.jpg)

One page at `/settings` with a search box and 6 cards. Each row opens the existing page, so no settings page changes.

| Card | Rows (nav id) |
| --- | --- |
| Venue | `outlets`, `floor-setup`, `devices`, `hardware`, `kiosk` |
| Tax & accounts | `tax`, `accounting-settings` |
| Look & language | `appearance`, `branding`, `localisation`, `general` |
| Guests & channels | `queue-settings`, `reservation-settings`, `online-settings` |
| People & access | `users`, `personas`, `hr-settings` |
| Plan & support | `subscription`, `monitoring` |

Search filters rows by label and keywords (for example "GST" finds Tax, "printer" finds Hardware, "logo" finds Branding). Cards with no allowed rows are hidden. On phone, cards stack in one column. On a settings sub-page, the top bar shows "Settings ›" as a back crumb.

## Screen list

| # | Screen | Phone | Tablet | Web | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Shell: section rail + page tabs | ✓ | ✓ | ✓ | [image](images/3-option-C-rail-page-tabs-recommended.jpg) |
| 2 | Phone page tabs: 3 + "N more" and dropdown | ✓ | – | – | [image](images/5-option-C-phone-3-tabs-plus-more.jpg) |
| 3 | Settings home | ✓ | ✓ | ✓ | [image](images/4-settings-home.jpg) |

Not picked (for the record): [A collapsible groups](images/1-option-A-collapsible-groups.jpg), [B slim rail + panel](images/2-option-B-slim-rail-panel.jpg).

## Layout by breakpoint

| Width | Nav | Page tabs |
| --- | --- | --- |
| ≥ 768 (tablet, web) | Section rail, 88 dp wide, icon + label under it, glass. Settings pinned at the bottom. Replaces both the full side nav (≥ 1280) and the icon rail (768–1279). | `AppSegmentedBar` row under the top bar with every page of the section, icon + label. If a narrow tablet overflows, it scrolls (the existing bar behaviour). |
| < 768 (phone) | Bottom bar: 4 sections picked per role + More. More opens a sheet with every section and Settings. | Equal-width row of up to 4 slots (rules below). Never scrolls sideways. |

Top bar (all sizes): section name (or "Settings › page"), search / Ctrl K, outlet switcher, AI Assistant, alerts, avatar. On phone: section name, search, AI, avatar.

## Phone page-tab rules

1. A section with **4 pages or fewer** shows all of them. No "more" tab.
2. A section with **5 or more** pages shows **3 tabs and an "N more" tab** (label, for example, "4 more", with an `expand_more` icon). Don't use a hamburger icon, because the phone bottom bar already has a "More".
3. "N more" opens a **dropdown under the tab row** (not a bottom sheet), listing the hidden pages with a live hint where one is cheap (for example "4 open POs", "86 items") and a last row, **"Choose my 3 tabs"**.
4. Opening a hidden page puts it in the **3rd slot while you are on it**, so the current page is always visible. A one-time toast explains it the first time. Leaving the section restores the user's 3.
5. **Choose my 3 tabs** lets the user pin their 3 for that section. Store the pins per user and section, next to today's pinned nav (`core/shell/pinned_nav.dart`, `SessionStore`).
6. Default 3 per role (used until the user picks their own; skip pages the role can't open and fill in tab order):

| Role | Sell | Menu & stock |
| --- | --- | --- |
| admin, manager | POS, Floor, Orders | Menu, Inventory, Count |
| cashier | POS, Orders, Bar tabs | Availability, Menu, Inventory |
| bartender | Bar tabs, POS, Orders | Availability, Count, Inventory |
| captain, waiter | Floor, POS, QR orders | Availability, Menu, Inventory |
| chef | POS, Orders, Floor | Availability, Count, Inventory |
| storekeeper | Orders, POS, Floor | Count, Inventory, Purchasing |
| accountant | Orders, Online, POS | Purchasing, Inventory, Channel |

Phone bottom-bar sections per role (4 + More; skip what the role can't see and fill in rail order): admin Home, Sell, Stock, Money · manager Home, Sell, Kitchen, Stock · cashier Sell, Money, Guests, Team · bartender Sell, Stock, Kitchen, Team · captain and waiter Sell, Kitchen, Guests, Team · chef Kitchen, Stock, Sell, Team · storekeeper Stock, Money, Kitchen, Team · accountant Money, Stock, Guests, Team · hr Team, Money, Home, Settings.

## States

| Screen | Empty | Loading | Error | Offline | No permission |
| --- | --- | --- | --- | --- | --- |
| Shell | – | Rail shows section icons at once (no data needed) | – | Existing offline banner under the top bar | Hidden sections; deep link to a page you can't open shows the existing access page |
| Page tabs | Section with 1 page: hide the tab row | Live hints in the dropdown load lazily; show the row without the hint until then | Hint missing on error, never a raw error | Same | Tabs you can't open are not shown |
| Settings home | Search with no match: `EmptyState` "No setting called …" | `Skeleton` cards | `ErrorState` with retry | Cards still open the pages | Cards with no allowed rows hidden |

## Theme tokens used

Frosted Glass, light and dark. Follow audit pick X1-A: glass only on the rail, top bar, bottom bar and dropdown; cards stay solid.

| Element | Token | Notes |
| --- | --- | --- |
| Rail, top bar, bottom bar | `color.background.header` + `GlassBlur` | navigation layer only |
| Selected rail item / bottom-bar pill (56×32, radius pill) | `accentSubtle` (token_ext) and `color.border.accent` icon | filled icon when selected |
| Tab row track | `AppSegmentedBar` track as today | |
| Selected tab | `color.background.raised` + `elevation.sm`, text `color.background.accent` | |
| "N more" dropdown | `color.background.raised`, `elevation.lg`, `radius.lg` | solid, not glass, for readability |
| Settings cards | `color.background.surface`, `radius.lg` | card header icon on `accentSubtle` |
| Add-on chip on locked section | `color.background.warning` (subtle) + warning content | same as today's Upgrade chip |
| Text | `typography.scale.label` for rail and tab labels, `title` for section name | |

**Proposed new tokens:** none expected. If the rail width (88) or the bottom-bar pill (56×32) has no size token, add `size.navRail` and `size.navIndicator` to the token set instead of hard-coding them, and say so in the PR (Sakthi's rule).

## Components

| Component | Existing or new | Notes |
| --- | --- | --- |
| `SectionRail` | new (replaces side nav + icon rail in `app_shell.dart`) | 48 dp min targets; tooltips on hover (web) |
| `SectionTabs` | new, wraps `AppSegmentedBar` on ≥ 768 | phone mode applies the 3 + N more rules |
| `MobileNavBar` | existing, change to sections | `_personaTabs` becomes sections per role |
| `SettingsHome` | new page at `/settings` | reuses `AppCard`, `AppTextField`, `EmptyState` |
| Command palette | existing | keep it; it must still find every page by name |
| Nav model | change `NavItem.group` to `section` (+ `area` for settings, `shortLabel`) | `navGroups` becomes `navSections` |

## Interactions and flows

- Switch page inside a section: **1 tap** on tablet and web (tab), and 1 tap on phone for the 3 visible pages or **2 taps** for a hidden one (more → page).
- Go to another section: **1 tap** (rail or bottom bar), which lands on the section's first allowed page, or the last page you used in it this session.
- Reach a setting: **2 taps** (Settings → row) or Ctrl K.
- Keyboard (web): Ctrl K as today; Alt+1…7 jumps to sections (nice to have).
- Motion: tab change cross-fades content (150 ms); dropdown scales from the "more" tab (120 ms). Respect reduced motion.

## Accessibility check

- [ ] Rail and tab labels meet WCAG AA on the glass backdrop, light and dark (labels sit on the header token, not bare blur)
- [ ] Every rail item, tab and dropdown row ≥ 48 dp tall
- [ ] Selected state shown by filled icon + pill + weight, not colour alone
- [ ] Bottom bar and tabs reachable with one thumb on phone
- [ ] Short labels used on phone so larger system font sizes still fit 4 slots; at very large sizes show icon only with a tooltip

## Open questions (assumptions used for now)

1. **Pinned pages** in today's side nav: replaced by "Choose my 3 tabs" and Ctrl K. Assumed it's fine to retire the Pinned group.
2. **Label renames** "QR orders" and "Purchasing": assumed OK, because they are shorter and clearer. Revert if Sakthi prefers the old names.
3. **Head office** under Home appears only with the multi-outlet module, so a single-outlet venue's Home section is just the Dashboard (the tab row is hidden).
