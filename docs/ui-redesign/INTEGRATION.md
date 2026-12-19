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
