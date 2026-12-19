# Architecture decision log

Every architecture choice the owner makes, newest at the bottom. A change of
mind is a **new row** that points to the old one; past rows are never edited
(except to mark them "Superseded by #N").

A recommendation is not a decision: rows are added only after the owner picks.
No pricing, business plans or secrets here (the repo is public).

| # | Date | Decision | Options considered | Why | Note | Status |
| --- | --- | --- | --- | --- | --- | --- |
| — | — | No decisions recorded yet. | | | | |

## Waiting for the owner
Proposals with options on the table. They move to the table above only after
the owner picks.

| Date | Question | Recommended | Note |
| --- | --- | --- | --- |
| 2026-12-19 | How to sell modules separately or together | Option B: products and editions over today's features, outlet venue type | [modular-product-and-hospitality.md](notes/modular-product-and-hospitality.md) |
| 2026-12-19 | How to add hotel and resort | Option H1: hotel modules in the same app, folio behind an interface, buy the channel manager link | [modular-product-and-hospitality.md](notes/modular-product-and-hospitality.md) |
| 2026-12-19 | How to keep reuse from slowing delivery | Kernel / shared modules / product modules; copy first, share on third use; boundary rule for new code | [modular-product-and-hospitality.md](notes/modular-product-and-hospitality.md) |
| 2026-12-19 | What to fix before selling | Ranked list in the first health review | [2026-12-19-health.md](reviews/2026-12-19-health.md) |

## Already in place (before this log)
Choices the app was built on, recorded for context, not re-decided here:

- Flutter (Riverpod, GoRouter, Dio, Hive) for web, Android and iOS from one codebase.
- NestJS + Prisma + PostgreSQL backend, REST under `/api/v1`, one module per feature.
- All money math on the server. (Stored as `Decimal(12,2)` rupees in the schema, not integer paise; see health review 2026-12-19 #8.)
- Multi-tenant with tenant and outlet scoping on every query.
- Print agent polls the cloud for print jobs.
- Hosted demo on Render (free Postgres + Docker API) and GitHub Pages (Flutter web).
