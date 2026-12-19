# Proposal: Offline POS, stage A

| | |
| --- | --- |
| Status | Proposed |
| Market tag | Both |
| Effort (first guess) | L (Architect to confirm) |
| Rank | #4 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
Keep billing, KOT/BOT printing and cash/UPI recording working when the internet drops, and sync
when it returns. Stage A covers one terminal per outlet acting as the local hub; multi-terminal
offline comes later. Already in the spec (non-functional requirements) and the Dec 9 remaining
features plan.

## User problem
"On a Saturday night the internet went for 20 minutes. We couldn't print a single bill or KOT."

## Who benefits
Cashier, captain, kitchen and bar (tickets keep flowing); owner (no lost sales).

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Toast | Yes | Offline mode on the POS; its PMS room charge doesn't work offline | [Toast support](https://support.toasttab.com/en/article/Hotel-Property-Management-Systems-PMS-Integrations-with-Toast), 2026-12-19 | Confirmed (mentions offline mode) |
| Petpooja | Likely | Commonly sold as working offline | — | Unconfirmed (not on pages read) |

## What we have today
Behind. Stock counts work offline on phones; billing needs the server; the print agent polls the
cloud, so tickets stop when the link drops.

## Proposed scope
- Must have: local order queue with idempotent sync (round keys exist for QR); offline invoice
  numbers from a reserved block; local print path for KOT/BOT and bills; clear offline banner.
- Nice to have: LAN hub so captains' phones keep working.
- Not in scope: offline card payments.

## Effort
L: touches orders, invoice numbering, printing and sync.

## Expected value
Retention; removes a common objection in Indian tier 2/3 cities.

## India notes
Unreliable broadband is common; low-end Android devices must hold the queue.

## Global notes
Same need; Toast sets the expectation.

## Success looks like
- With the network unplugged, a cashier bills and prints 10 orders; on reconnect, all 10 appear
  once in reports with correct invoice numbers.

## Risks and open questions
- Architect: conflict rules (item 86'd while offline), invoice-number blocks per device.

## Decision
_Pending._
