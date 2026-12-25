# Proposal: Gateway UPI with dynamic QR and auto-confirm

| | |
| --- | --- |
| Status | Proposed |
| Market tag | India |
| Effort (first guess) | M (Architect to confirm) |
| Rank | #2 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
Show a dynamic UPI QR with the exact bill amount on the POS, the customer display and the
printed bill, and mark the bill paid only when the payment gateway confirms it. Add card/UPI
EDC terminals from one Indian provider. The same rail gives online deposits for reservations
and prepaid QR orders.

## User problem
"Cashiers tick 'UPI paid' after glancing at a customer's phone. At month end the bank and the
POS don't match, and sometimes the money never came."

## Who benefits
- Owner / accountant: payments reconcile automatically; fewer fake-screenshot losses.
- Cashier / captain: no waiting for a soundbox, no manual tick.
- Guest: pays the exact amount, can tap to pay where the terminal supports it.

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Toast / Square | Yes | Own payments built into the POS | [Toast pricing](https://pos.toasttab.com/pricing), [Square pricing](https://squareup.com/us/en/point-of-sale/restaurants/pricing), 2026-12-19 | Confirmed |
| Pine Labs | Yes | UPI on its POS terminals | [pinelabs.com UPI](https://www.pinelabs.com/pos-products/upi), 2026-12-19 | Unconfirmed (not read in full) |
| Petpooja | Partly | Payment integrations not listed on the pricing page | [petpooja.com/pricing](https://petpooja.com/pricing), 2026-12-19 | Unconfirmed |

## What we have today
Behind. UPI, card and cash are recorded by staff (`payments`, `payment-config`). Card pre-auth on
tabs and reservation deposits are recorded only (Phase 3 and 6 known gaps).

## Proposed scope
- Must have: one gateway (Razorpay, PhonePe PG, Paytm or Cashfree; pick on fees and EDC
  support); dynamic QR per bill or split; webhook confirms and closes the payment; failed or
  late payments shown to the cashier; daily settlement report for reconciliation.
- Nice to have: card EDC integration; online deposits for reservations; prepay on QR and own
  online ordering; real tab pre-auth hold and release.
- Not in scope: becoming a payment aggregator ourselves.

## Effort
M: gateway driver, webhook, payment states, settlement import. EDC integration adds vendor SDK
work.

## Expected value
Retention and trust (money matches), time saved at close, unblocks online deposits and prepaid
orders; possible revenue share from the gateway later.

## India notes
NPCI launched UPI Tap & Pay at POS terminals on 10 Sep 2026 ([Business Today](https://www.businesstoday.in/technology/news/story/upi-gets-easier-npci-introduces-nfc-based-tap-pay-and-ai-powered-myupi-554950-2026-09-11), Unconfirmed) and is building a common soundbox ([Inc42, May 2026](https://inc42.com/buzz/npci-to-roll-out-unified-soundbox-infrastructure-for-merchants-report/), Unconfirmed). Pick a provider whose terminals support both.

## Global notes
Later: Stripe or Adyen per country; the payment driver interface should allow more than one.

## Success looks like
- A UPI bill closes itself within seconds of the guest paying, without the cashier touching it.
- The day's UPI total in the POS equals the gateway settlement.

## Risks and open questions
- Owner: which provider do you already have an account or relationship with?
- Architect: offline behaviour (QR shown but confirmation arrives later).

## Decision
_Pending._
