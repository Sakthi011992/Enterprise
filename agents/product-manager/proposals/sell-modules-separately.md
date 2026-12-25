# Proposal: Sell modules separately (module catalog and bundles)

| | |
| --- | --- |
| Status | Proposed |
| Market tag | Both |
| Effort (first guess) | S–M (Architect to confirm) |
| Rank | #3 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
The owner's goal is an ERP for pubs and restaurants whose parts can be **sold individually or
together**. Today the plans are size tiers (Starter / Growth / Pro / Enterprise) where each tier
includes the one below, so a restaurant that wants only POS + inventory + accounting must buy
Pro. This proposal regroups the existing feature keys into **modules** a customer can buy on
their own, plus **bundles** for "Restaurant" and "Pub & bar", and a future "Stay" (hotel)
module. No prices here: the pricing review is in the project files.

## User problem
"I only need billing and stock. Why am I paying for HR and signage?" / "I already use Tally;
let me buy just the POS."

## Who benefits
- Owner: pays for what they use; can add modules as they grow.
- Sales: can quote a single module to win a first foothold, then upsell.

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Petpooja | Yes | POS base + two tracks (Operations, Marketing) + many add-ons | [petpooja.com/pricing](https://petpooja.com/pricing), 2026-12-19 | Confirmed (names) |
| Toast | Yes | POS plus priced add-ons; "Build your own" | [pos.toasttab.com/pricing](https://pos.toasttab.com/pricing), 2026-12-19 | Confirmed |
| Square | Partly | Per-location tiers with per-device KDS and kiosk add-ons | [squareup.com pricing](https://squareup.com/us/en/point-of-sale/restaurants/pricing), 2026-12-19 | Confirmed |

## What we have today
Level on mechanics, Behind on packaging. The entitlement system already supports plans,
add-ons that grant feature keys, limits and dependencies (`backend/src/modules/saas/saas-catalog.ts`).
What's missing is the module grouping, a "POS optional" path, and bundle presentation.

## Proposed scope
- Must have:
  - Module catalog built from existing feature keys:
    **POS** (pos, kds, qr_ordering) · **Bar** (tabs, peg/bottle, happy hour, excise when built) ·
    **Stock** (inventory, procurement) · **Guests** (crm, reservations, queue) ·
    **Online** (online_ordering, aggregators) · **Finance** (accounting) · **People** (hr) ·
    **Chains** (multi_outlet) · **AI** (ai_assistant) · **Displays** (signage, campaigns) ·
    later **Stay** (hotel and resort).
  - Bundles: Restaurant, Pub & bar, Chain; each is a set of modules at a bundle price.
  - Rule: POS is the base for every bundle, but Finance, People and Stock can run with
    "POS lite" (no billing) for a customer that keeps another POS (needs an import of sales).
  - Subscription page shows modules owned and modules available.
- Nice to have: per-outlet module choice (bar module only at the outlet with a bar licence).
- Not in scope: changing real prices (owner decides, outside this repo).

## Effort
S if modules are add-ons on a small base plan; M if "POS lite" and sales import are included.

## Expected value
Sales unblocker; matches how Indian owners buy; makes the hotel module a clean add-on later.

## India notes
Indian owners compare against Petpooja's base, which already includes inventory and aggregator
links; keep the base strong.

## Global notes
Per-location pricing with per-device add-ons is the norm (Square, Lightspeed).

## Success looks like
- A tenant can be set up with POS + Stock only, or Finance only, without hand-editing
  entitlements.
- The subscription page explains in one screen what each module adds.

## Risks and open questions
- Owner: should POS always be required? (Recommend yes at launch, "POS lite" later.)
- Architect: dependency rules (procurement needs inventory; multi_outlet needs inventory).

## Decision
_Pending._
