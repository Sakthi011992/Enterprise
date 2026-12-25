# Proposal: Excise and liquor compliance registers

| | |
| --- | --- |
| Status | Proposed |
| Market tag | India |
| Effort (first guess) | M (Architect to confirm) |
| Rank | #1 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
Produce the state excise records a licensed bar must keep (daily stock register per label,
receipts against transport permits, monthly or weekly returns), straight from the stock data
we already track, with a layout per state. It is the first thing a pub owner in India asks
about and none of the POS rivals we checked advertises it.

## User problem
"The excise inspector wants the daily register in their format. Every month my manager
re-types it from the POS and the stock book, and the numbers never match."

## Who benefits
- Owner: less licence risk, inspections are a printout away.
- Manager / storekeeper: no manual register; mismatches show up daily, not at month end.
- Accountant: returns match the books.

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Petpooja | Not on its bar page | Liquor stock and pilferage only | [petpooja.com bar & brewery](https://www.petpooja.com/bar-and-brewery-pos-software), 2026-12-19 | Confirmed (absence on page) |
| Specialist e-excise tools | Yes | Separate software, not linked to the POS | [Bill Trace listing](https://m.indiamart.com/billtrace-solutions/e-excise-software.html), 2026-12-19 | Unconfirmed |
| Toast / Square | No | Not relevant outside India | — | — |

## What we have today
Missing. The data exists: liquor stock per location in ml, receipts via GRN, sales via recipes,
counts and wastage (`inventory`, `procurement` modules; Phase 3 variance report).

## Proposed scope
- Must have: licence profile per outlet (state, licence class and number); bottle-unit daily
  stock register per label (opening, received, sold, wasted, closing); transport permit number
  on GRNs; monthly return export (PDF + Excel) in a per-state layout; day-lock aligned with Z.
- Nice to have: dry-day and permitted-hours enforcement on POS; age prompt rules per state;
  alert when variance exceeds a set % before the register is printed.
- Not in scope: filing directly on state portals (formats and logins differ; later).

## Effort
M: the register is a report over existing stock movements. The work is the per-state layout
table and bottle-unit rounding rules. Start with the owner's first state.

## Expected value
Compliance risk removed; a sales unblocker for pubs and resto-bars; differentiator against
Petpooja.

## India notes
State rules differ and change (Karnataka moved to an alcohol-in-beverage duty structure on
11 May 2026, [Business Standard](https://www.business-standard.com/india-news/karnataka-introduces-aib-based-excise-system-revises-liquor-rates-126051700225_1.html), Unconfirmed). Daily stock register in bottle units per label; returns usually monthly, weekly in some states ([Terra Insight, May 2026](https://www.terra-insight.com/insights/restaurant-liquor-bar-sales-reconciliation-india/), Unconfirmed). Layouts must be data, not code.

## Global notes
Not needed yet. Outside India, licensed-hours and age-check rules may reuse the outlet
licence profile.

## Success looks like
- A manager prints yesterday's register for one state in under a minute, and it matches the
  physical count within the variance shown.
- The monthly return export opens in the state's format without re-typing.

## Risks and open questions
- Owner: which state(s) first? We need one real register sample from a customer or the state
  excise site.
- Architect: bottle-unit conversion when pegs are sold from an open bottle.

## Decision
_Pending._
