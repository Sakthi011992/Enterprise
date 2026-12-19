# Architecture decision log

Every architecture choice the owner makes, newest at the bottom. A change of
mind is a **new row** that points to the old one; past rows are never edited
(except to mark them "Superseded by #N").

A recommendation is not a decision: rows are added only after the owner picks.
No pricing, business plans or secrets here (the repo is public).

| # | Date | Decision | Options considered | Why | Note | Status |
| --- | --- | --- | --- | --- | --- | --- |
| — | — | No decisions recorded yet. | | | | |

## Already in place (before this log)
Choices the app was built on, recorded for context, not re-decided here:

- Flutter (Riverpod, GoRouter, Dio, Hive) for web, Android and iOS from one codebase.
- NestJS + Prisma + PostgreSQL backend, REST under `/api/v1`, one module per feature.
- All money math on the server, in paise.
- Multi-tenant with tenant and outlet scoping on every query.
- Print agent polls the cloud for print jobs.
- Hosted demo on Render (free Postgres + Docker API) and GitHub Pages (Flutter web).
