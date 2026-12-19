# Handoff: Floor plan

- **Status:** Option picked
- **Option picked:** B, spatial map with list toggle (Sakthi, 19 Dec 2026)
- **Design images:** project files `design-review/2026-12-19/floor-*-today-vs-recommended.png` and `all-sizes/new-floor*`
- **Audit:** [`../../audits/2026-12-19-all-screens/01-till-and-kitchen.md`](../../audits/2026-12-19-all-screens/01-till-and-kitchen.md#4-floor-plan)
- **Users and context:** captain and manager; tablet and phone on the floor, web for the manager

## What changes

| Area | Today | New |
| --- | --- | --- |
| Areas | `ChoiceChip`s that wrap | `AppSegmentedBar` with seated/total count per area ("Indoor 5/8") |
| Layout | Tiles in a wrap, 4 per row | Tables at their saved `posX` / `posY` with their `shape` (square, round, long), on a dotted grid; bar counter and fixed objects drawn as dashed blocks |
| Table tile | Name, status, covers · total | Name, status icon + label, guests, minutes open, spend (`formatRupees`), server initials in a coloured circle |
| Long stay | — | Red with alarm icon after a set time (setting, default 90 min) |
| Legend | Status chips without counts | Status chips with counts ("Seated · 3") |
| Selected table | Side panel | Same panel on tablet and web (items, total, Open bill, Move, Pay); bottom sheet on phone |
| Zoom | — | + / − buttons and pinch; phone shows a compact tile (name, icon, time) |
| View | Map only | Map / List `AppSegmentedBar`; list = open checks sorted by time |
| New order | From POS | "+ New order" button on the floor |

The POS quick start (`/pos`, Dine-in and Bar) uses this same map.

## Taps

Open a running table's bill: **2 taps** (table, Open bill). Pay a table from the floor: 2 (table, Pay).

## Open questions

1. Long-press to move an order to another table (Toast does this): add in the same PR or later?
2. Server colour: from the staff profile or picked per shift.

## Accessibility check

- [x] Status = colour + icon + label (round tiles on phone show icon only, the label is in the sheet)
- [x] Tiles at least 64 dp on phone, 110 dp on tablet
- [x] Spend in tabular figures with Indian grouping
