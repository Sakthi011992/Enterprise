# Proposal: Hotel F&B bridge (room charge, PMS link, in-room QR dining)

| | |
| --- | --- |
| Status | Proposed |
| Market tag | Both |
| Effort (first guess) | M (Architect to confirm) |
| Rank | #7 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
The first, low-risk step into hotels and resorts: let our restaurant and bar POS work **inside a
hotel**. Staff look up an in-house guest and post the bill to their room; guests order from a
QR in the room; the outlet uses the hotel's GST rule. Works with the hotel's existing PMS first,
and with our own "Stay" module later. See the
[hotel and resort scan](../reviews/2026-12-19-hotel-resort-scan.md).

## User problem
"Our resort's bar and restaurant use one system and the front desk another. Room charges are
written on paper and the folio is wrong at checkout."

## Who benefits
F&B manager and cashier (no paper chits), front desk (correct folio), guest (sign to room,
order from the room), owner (no revenue leak).

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Toast | Yes | Guest lookup + room charge to 12 PMSs (Opera Cloud, Mews, Cloudbeds…), paid subscription, not offline | [Toast support](https://support.toasttab.com/en/article/Hotel-Property-Management-Systems-PMS-Integrations-with-Toast), 2026-12-19 | Confirmed |
| DineOpen | Yes | Room charge posting, QR room service | [dineopen.com/for/hotels](https://www.dineopen.com/for/hotels), 2026-12-19 | Unconfirmed (marketing page) |
| eZee | Partly | POS is a separate product (eZee BurrP) | [Codingclave ranking, Oct 2026](https://codingclave.com/blog/best-hotel-management-software-india-2026), 2026-12-19 | Unconfirmed |

## What we have today
Missing. Building blocks exist: house accounts (AR), QR ordering per table, outlets, tax classes.

## Proposed scope
- Must have: "Room" as a table type with QR in-room dining; room-charge payment method that posts
  to a folio; guest lookup by room number; one PMS integration (start with the most common PMS in
  the first customer's region: eZee or Hotelogix in India, Mews or Opera Cloud for Global);
  outlet setting for "specified premises" GST (18% with ITC vs 5%).
- Nice to have: middleware partner (e.g. Omniboost, used by Toast) for many PMSs at once.
- Not in scope: rooms, rates and front desk (that's the Stay module, later).

## Effort
M: payment method + folio posting + one PMS driver.

## Expected value
Opens hotels and resorts as buyers of our F&B modules now, before we build a PMS; learn the
market with real customers.

## India notes
GST 2.0: a restaurant in a hotel with any room above ₹7,500/day last year charges 18% with ITC,
otherwise 5% without ITC ([Taxscan](https://www.taxscan.in/gst/gst-on-the-hospitality-industry-in-india-everything-you-need-to-know-about-gst-20-2), Unconfirmed).

## Global notes
Opera Cloud and Mews dominate many markets; integrate rather than compete at first.

## Success looks like
- A waiter closes a bar bill to Room 204, and it shows on the guest's folio in the PMS within
  a minute.

## Risks and open questions
- Owner: do you have a first hotel or resort customer in mind? Its PMS decides the first
  integration.
- Architect: PMS APIs need partner sign-up; check each vendor's partner terms.

## Decision
_Pending._
