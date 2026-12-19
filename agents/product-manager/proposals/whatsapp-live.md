# Proposal: Live WhatsApp (e-bill, feedback, campaigns)

| | |
| --- | --- |
| Status | Proposed |
| Market tag | India |
| Effort (first guess) | S–M (Architect to confirm) |
| Rank | #6 in the 2026-12-19 market review |
| Date | 2026-12-19 |

## Summary
Switch the WhatsApp driver from log-only to the Meta Cloud API, then use it for e-bills,
a one-tap feedback request after payment, and simple CRM campaigns (birthday, win-back,
event night). Count marketing and utility messages separately in plan limits.

## User problem
"Guests want the bill on WhatsApp, and I want to bring back regulars without paying an agency."

## Who benefits
Owner and manager (repeat visits, reviews), guest (paperless bill), cashier (no printing).

## Competitor comparison

| Competitor | Has it? | How well | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| Petpooja | Yes | Marketing Manager: CRM, loyalty, feedback, reputation, e-bill, WhatsApp credits, AI marketing agent | [DineOpen summary](https://www.dineopen.com/blog/petpooja-pricing-plans-2026.html), 2026-12-19 | Unconfirmed |
| Toast | Yes | Email/SMS marketing and loyalty add-ons | [pos.toasttab.com/pricing](https://pos.toasttab.com/pricing), 2026-12-19 | Confirmed |

## What we have today
Behind. Queue and reservation messages are built but use the `log` driver; Meta driver tested
only against a mock (Phase 5 gaps). No feedback, campaigns or birthday offers (Phase 6 gaps).

## Proposed scope
- Must have: Meta driver live with approved templates; e-bill after payment; feedback request
  with 1–5 rating and a Google review link for 4–5; birthday and win-back campaigns to
  consented customers; delivery and opt-out tracking.
- Nice to have: AI-written campaign drafts (owner approves).
- Not in scope: SMS marketing.

## Effort
S to switch on; M with campaigns and feedback.

## Expected value
Retention and repeat visits; closes the biggest CRM gap against Petpooja.

## India notes
Per-message pricing since 1 Jul 2025; utility templates in an open service window are free;
INR billing from Jan 2026 ([Meta](https://developers.facebook.com/docs/whatsapp/pricing), Confirmed). DPDP consent already captured in CRM.

## Global notes
Same API; template approval per language.

## Success looks like
- A guest gets the bill and a feedback request on WhatsApp within a minute of paying.

## Risks and open questions
- Owner: WhatsApp Business account and display name approval are needed.

## Decision
_Pending._
