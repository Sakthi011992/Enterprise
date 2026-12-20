# Till screens redesign (Dec 2026): what was built

Built by the Developer agent from the Designer handoff notes Sakthi approved on
19 Dec 2026. One pull request per screen, in this order:

1. POS order screen: `agents/designer/designs/pos-order-screen/HANDOFF.md`
2. Pay screen: `agents/designer/designs/pay-screen/HANDOFF.md`
3. Floor plan: `agents/designer/designs/floor-plan/HANDOFF.md`

## Shared: till tokens (POS PR)

All new UI uses theme tokens only. Two kinds of values were missing, so they
were added to the token set in `frontend/lib/core/theme/pos_tokens.dart`
(exported from `core/ui/ui.dart`, read with `context.pos`):

| Token | What it is | Why it is derived, not a JSON key |
| --- | --- | --- |
| `pos.card` | Solid card colour: the theme's `raised`, made opaque | Glass for chrome only; prices never sit on a blurred background |
| `pos.sunk` | Designer's proposed `color.background.sunk` (totals, qty box) | A new required key in the token JSON would make stored themes fail to parse |
| `pos.cardBorder` | Hairline that shows on an opaque card | Glass themes' borders are see-through white |
| `PosTokens.tillTarget` (56) and the other sizes | Till touch targets: tiles 96, size tiles 72, tender tiles 76, floor tiles 64/110 | Sizes are not in the token contract |

The Designer's proposed `color.background.accentSoft` already exists as
`ext.accentSubtle` / `onAccentSubtle`, so it was reused (new `AppButtonVariant.soft`).

POS density buttons (`AppDensity.pos`, every `/pos` screen) are now 56 px, the
till rule (was 52). `AppButton` labels now shrink with an ellipsis instead of
overflowing in tight rows.

## POS order screen (PR 1)

- Product tiles 96 px: veg / non-veg / egg mark (`foodType`, now in `GET /menu/pos`),
  name, price ("from ₹180" with sizes), "3 sizes ›" tag, category colour edge,
  86 tag with icon.
- Variant sheet (bottom sheet on phone, dialog on tablet/web): 72 px size tiles,
  quantity, seat, one "Add 2 × 60 ml · ₹680" button. Products with modifier
  groups keep the modifier sheet (it has sizes too).
- Qty row (1, 2, 3, 5) next to search; the next tap adds that many, then resets to 1.
- Categories: left list on tablet/web, one scrolling `AppSegmentedBar` on phone.
- Ticket: "Table R1", guests, minutes open, order number, waiter; lines grouped
  by seat; tap a line for the line panel (quantity, seat, note, discount,
  remove/void, repeat); one 56 px row: Print, Send (n), Pay ₹…; Hold, Split,
  Discount, Transfer, Void and Close table in the ⋯ menu.
- Phone: two tile columns and a bottom bar with Order, Send and Pay.
- `OrderView.items[].variantId` added so Repeat adds the same size.

### Known gaps / follow-ups

- Courses are not in the data model (`OrderItem` has `seat` only), so the
  ticket groups by seat. Add `course` to `OrderItem` to group by course and to
  "Fire course".
- The customer button keeps the existing customer chip under the header
  rather than an icon button.
- "Minutes open" updates when the ticket rebuilds (any change), not every minute.

## Pay screen (PR 2)

- One card with the bill, a sunk "To pay" box and a Tip bar (None, 5 %, 10 %,
  Other). Split is one `AppSegmentedBar`: One bill, Equally, By seat, By item.
- Three 76 px tender tiles: UPI, Cash, Card. UPI is chosen first when the outlet
  has a UPI ID; it is greyed out with "Needs internet" when offline.
- UPI: a static UPI QR (`upi://pay?pa=…&pn=…&am=…&cu=INR&tn=…`) for the exact
  amount, the amount in large type, payee name and UPI ID, "Waiting for the
  guest…", and an optional field to type the UPI reference. The cashier
  confirms with "Paid by UPI · ₹…" after seeing the guest's app.
- Cash: quick notes (₹500, ₹1,000, ₹2,000, Exact), keypad, received, change
  and still to pay. Card: amount on the terminal.
- Phone: the confirm button is pinned at the bottom; tablet/web: tender on the right.
- New outlet settings `upiId` and `upiPayeeName` (migration
  `20261228100000_outlet_upi_id`), edited in Settings → Tax, invoice &
  payments → "Invoice & UPI", and sent to the till in `GET /menu/pos` settings.
  A UPI ID must look like `name@bank`; blank clears it.

### Known gaps / follow-ups

- WhatsApp and printed receipts after payment are not built: there is no
  receipt-print or WhatsApp receipt in the backend yet. This needs a decision
  (WhatsApp provider, customer consent) before building.
- "Show on customer screen" is hidden until the Display Control Center exists.
- The QR is static: the app cannot see that the guest paid. A payment-gateway
  dynamic QR with automatic confirmation is phase 2.
- Each outlet must enter its UPI ID before the QR appears; until then the UPI
  panel explains where to set it.

## Floor plan (PR 3)

- Area bar (`AppSegmentedBar`) with seated / total per area ("Indoor 3/4"),
  a legend with counts ("Seated · 2"), and a Map / List switch.
- Map: tables at their floor-setup cell (`posX` / `posY`) on a dotted grid,
  round tables drawn round and bar seats as pills. Pinch or + / − to zoom,
  drag to pan. Tablet tiles are at least 110 px, phone tiles 64 px.
- Tile: name, server initials (same colour for a server everywhere), status
  icon + label, guests, minutes open and spend. Phone tiles show name, icon
  and time; the rest is in the sheet.
- Long stay: a seated table open 90 minutes or more turns red with an alarm
  icon and counts as "Long stay" in the legend.
- Tapping a table opens its panel: beside the map on tablet and web (≥ 900 px),
  a bottom sheet on a phone. A running table shows items, total, Open bill,
  Move (the existing transfer dialog) and Pay (2 taps from the floor). An
  empty table shows bookings, Start order and the status bar.
- List: open checks, longest open first. "+ New order" opens the POS.
- "Occupied" now reads "Seated" (the handoff's word).

### Known gaps / follow-ups

- The 90-minute long-stay limit is a constant; the handoff asks for an outlet
  setting.
- Fixed objects (bar counter, pillars) are not in the data model, so they are
  not drawn.
- The POS quick start (`/pos`, Dine-in and Bar) still has its own table
  picker; moving it onto this map is a follow-up.
- Long-press to move and per-shift server colours (handoff open questions)
  are not built.
