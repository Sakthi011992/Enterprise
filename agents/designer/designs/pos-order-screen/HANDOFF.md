# Handoff: POS order screen

- **Status:** Option picked
- **Option picked:** B, action bar + line panel + variant sheet (Sakthi, 19 Dec 2026)
- **Design images:** project files `design-review/2026-12-19/pos-*-today-vs-recommended.png` and `all-sizes/new-pos*` (not in the public repo)
- **Spec reference:** `docs/ERP_REQUIREMENTS.md` § 1.1 POS
- **Audit:** [`../../audits/2026-12-19-all-screens/01-till-and-kitchen.md`](../../audits/2026-12-19-all-screens/01-till-and-kitchen.md#2-pos-order-workspace)
- **Users and context:** cashier, captain, bartender; till tablet landscape first, captain phone, web

## What changes

| Area | Today | New |
| --- | --- | --- |
| Product tile | Tall card (about 170 dp), variant chips 36 dp inside | One tap target 96 dp high: veg / non-veg mark, name, price ("from ₹180" when it has sizes), "3 sizes ›" tag, coloured left edge = category colour, 86 badge with icon |
| Variants | Chips on the card | Tap opens a sheet: size tiles 72 dp (name + price), quantity stepper, seat `AppSegmentedBar`, one "Add 2 × 60 ml · ₹680" button |
| Quantity | Tap the card again | Qty row next to search (1, 2, 3, 5); the next tap adds that many, then resets to 1 |
| Categories | Left list (tablet), chips (phone) | Same left list on tablet and web; one scrolling row on phone that never wraps |
| Ticket header | "Order A-1", customer button | "Table R1", guests, minutes open, order number, waiter; customer and ⋯ icon buttons 48 dp |
| Ticket lines | Flat list with + / − on every line | Grouped by course (or by seat until courses exist); qty box, name, variant · seat, status badge with icon (Sent, New, Held); tap a line to select it and open the line panel |
| Line panel | Separate dialogs | One panel on tap: qty, seat, course, note, discount, void, repeat |
| Bottom actions | 6 ghost buttons in 2 rows + Send + Pay | One row, 56 dp: Print (icon), Send (n), Pay ₹… ; Hold, Split, Discount, Transfer, Void, Close table move to the ⋯ menu |
| Phone | Large cards, "View order" bar | Two-column small tiles, bottom bar with Send and Pay |

## Screen list

| # | Screen | Phone | Tablet | Web |
| --- | --- | --- | --- | --- |
| 1 | Order workspace | ✓ | ✓ | ✓ |
| 2 | Variant sheet | ✓ | ✓ (centred sheet) | ✓ (dialog) |
| 3 | Line panel | ✓ | ✓ | ✓ |
| 4 | ⋯ overflow menu | ✓ | ✓ | ✓ |

## States

Empty ticket ("Tap an item to start"), adding (pending line with spinner, exists today), offline (banner, queue exists today), 86 item (disabled tile with icon), no permission (actions hidden, not disabled).

## Theme tokens (Frosted Glass)

| Element | Token |
| --- | --- |
| Top bar, rail, phone tab bar | glass (`header`, blur): chrome only |
| Product tiles, ticket, sheets | `color.background.raised`, solid (no blur) |
| Totals box, qty box | a sunk tint of `surface` (propose token `color.background.sunk`) |
| Pay | `background.accent` / `content.onAccent` |
| Send | accent-soft (propose `color.background.accentSoft`) |
| Status badges | success / info / warning with icon |

**Proposed new tokens:** `color.background.sunk` and `color.background.accentSoft` (light and dark), used in all three picked screens.

## Components

| Component | Existing or new |
| --- | --- |
| Category row on phone | `AppSegmentedBar` (scrolling) |
| Seat picker in sheet | `AppSegmentedBar` |
| Product tile | new `PosProductTile` (replaces `_ProductCard`) |
| Variant sheet | new, built on `dialog_frame.dart` |
| Status badge | `StatusBadge` |
| Buttons | `AppButton` with POS density raised to 56 dp |

## Taps

Three items, one with a size, then send: **6 taps** (today 5, but today's size chips are 36 dp and miss often). Repeat order of 3 × Kingfisher: qty 3, tile = **2 taps** (today 3).

## Open questions for engineering

1. Courses are not in the data model yet (`OrderItem` has `seat` only). Ship seat grouping first; add a `course` field later.
2. Veg mark needs `foodType` on the POS menu payload (`Product.foodType` exists in the schema).

## Accessibility check

- [x] Till actions 56 dp, tiles 96 dp, size tiles 72 dp
- [x] Status with icon + label
- [x] Prices on solid surfaces, tabular figures, `formatRupees`
- [x] Phone Send and Pay in thumb reach
