# Q-A report: data model, config, pure logic, seed

## Files changed
- `backend/prisma/schema.prisma`: 5 enums, `QueueEntry`, `QueueMessage`, `QueueConfig` exactly as PLAN 2.1.
- `backend/prisma/migrations/20261130120000_walkin_queue/migration.sql`: hand-written to match.
- `backend/src/common/tenancy/tenant-scope.extension.ts`: `QueueEntry`, `QueueMessage`, `QueueConfig` added to `TENANT_MODELS`.
- `backend/src/modules/queue-config/**`: module, controller, service, repository, DTO, types, service spec.
- `backend/src/modules/queue/queue-math.ts` + `queue-math.spec.ts`.
- `backend/src/app.module.ts`: `QueueConfigModule` only.
- `backend/prisma/seed.ts`: `seedQueueDemo` (config with selfJoin true, W-001..W-004, "Waiting area TV").

## Decisions
- No relations to Outlet/Area/DiningTable/BarTab: all ids are plain columns, so no back-relations were needed.
- `QueueConfigService` caches per outlet for 5 s (invalidated on save). `update` requires the full object; `autoNoShowAfterMinutes` must be 0 or >= `graceMinutes` (400 `QUEUE_CONFIG_INVALID`). Class-validator ranges: grace 1-60, autoNoShow 0-240, minutesPerParty 1-60, minFillRatio 0-1, languages subset of en/ta/hi (min 1, unique), promo max 2 lines of up to 120 chars.
- The config is per outlet using `auth.outletId`.
- `normalisePhone`: also strips dots and brackets; bare 11-15 digits accepted as international; numbers starting with 0 (after the optional +) are rejected since a country code never starts with 0.
- `shortName` of 3+ words uses the first and last word. `parseReply` also accepts `5MINS`.
- `matchTable` ignores `status` other than `WAITING` (string compare, so no Prisma enum import in the pure module).
- Seed: TV device key is random and printed once (devices are not seeded elsewhere); idempotent via find-by-name. Entries are skipped when the (outlet, date, token) exists.

## Requests / notes for other workstreams
- Q-B: `QueueConfigController` owns `GET /queue/config`, `PUT /queue/config`, `POST /queue/pause`. Q-B must not add a `GET /queue/:id` (or `POST /queue/:id`) that shadows `config`/`pause`. Safest: register `QueueConfigModule` before `QueueModule` (done in app.module, Q-B adds its line after), and Q-B routes with `:id` should have a sub-path (`/queue/:id/call`) except `PATCH /queue/:id`, which is a different method.
- `QueueConfigService.get(outletId)` is exported by `QueueConfigModule`; import the module to inject it.
- Q-B/Q-C: `QueueConfigValue` and `DEFAULT_QUEUE_CONFIG` live in `queue-config/queue-config.types.ts` (also exports `withDefaults`, `QueueLocale`).

## Deviations
None from the contracts.

## Untested
Nothing was compiled or run (no toolchain). The migration was written by hand against Prisma's naming conventions; CI's `prisma migrate deploy` plus a schema diff is the check.
