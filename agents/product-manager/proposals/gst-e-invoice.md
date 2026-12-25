# Proposal: GST e-invoice (IRN) for B2B bills, HSN/SAC on items

| | |
| --- | --- |
| Status | Proposed |
| Market tag | India |
| Effort (first guess) | M (Architect to confirm) |
| Rank | #5 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
Let a cashier capture a guest's GSTIN on a bill, and for tenants above the e-invoice threshold,
generate the IRN and signed QR through a GST Suvidha Provider (GSP) and print them on the
invoice. Add HSN/SAC codes on menu items and a GSTR-1 export from accounting.

## User problem
"Corporate parties and banquet clients ask for a GST invoice with IRN. We make it by hand in
Tally the next day."

## Who benefits
Accountant, owner (compliance), corporate guests (can claim input credit).

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Petpooja | Yes | E-invoice credits included in Operations Scale | [DineOpen summary of Petpooja pricing](https://www.dineopen.com/blog/petpooja-pricing-plans-2026.html), 2026-12-19 | Unconfirmed |

## What we have today
Behind. GST tax classes, invoice series and PDFs exist; no GSTIN-on-bill B2B flow, no IRN, no
HSN/SAC on items.

## Proposed scope
- Must have: B2B bill (guest GSTIN, legal name, place of supply); HSN/SAC per item; GSP driver
  for IRN + QR; cancel within the allowed window; GSTR-1 export.
- Nice to have: e-invoice for banquet and catering bills from reservations.
- Not in scope: filing returns on the portal.

## Effort
M: GSP integration and invoice changes.

## Expected value
Compliance for bigger outlets and chains; sales unblocker for corporate/banquet-heavy venues.

## India notes
Mandatory for B2B once PAN turnover crossed ₹5 crore in any year since 2017-18; dine-in B2C
bills don't need it; ₹10 crore+ must report within 30 days from 1 Apr 2025 ([Petpooja blog](https://blog.petpooja.com/finance-compliance/e-invoice-for-restaurants-most-bills-do-not-need/), [Tally](https://tallysolutions.com/gst/e-invoicing-threshold/), Unconfirmed). B2C e-invoicing is being discussed by the GST Council with no date.

## Global notes
Not needed yet; other countries have their own e-receipt rules.

## Success looks like
- A B2B bill prints with IRN and signed QR in under 5 seconds.

## Risks and open questions
- Owner: which GSP? (fees per IRN vary).

## Decision
_Pending._
