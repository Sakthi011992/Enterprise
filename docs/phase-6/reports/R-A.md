# R-A report: data model, permissions, configs, pure logic, seed

## Files changed
- `backend/prisma/schema.prisma`: enums `CustomerSource`, `LoyaltyEntryType`, `ReservationStatus`, `ReservationSource`, `DepositStatus`; models `Customer`, `LoyaltyEntry`, `Reservation`, `ReservationTable`, `CrmConfig`, `ReservationConfig` exactly as PLAN 2.1; `PaymentMethod.LOYALTY`; `QueueMessageKind.RES_*` (5 values); `Order.customerId` + `customer` relation (SetNull) + index; `QueueMessage.reservationId` + index (no FK); `Customer.orders` back-relation.
- `backend/prisma/migrations/20261201100000_reservations_crm/migration.sql`: hand-written (see "Migration notes").
- `backend/src/common/permissions/catalog.ts`: keys `crm.customers`, `crm.loyalty`, `reservations` and persona grants per 2.1.
- `frontend/lib/core/auth/permission_keys.dart`: `Perm.crmCustomers`, `Perm.crmLoyalty`, `Perm.reservations`.
- `backend/src/common/tenancy/tenant-scope.extension.ts`: `Customer`, `LoyaltyEntry`, `Reservation`, `CrmConfig`, `ReservationConfig` added.
- `backend/src/modules/crm-config/**`, `backend/src/modules/reservation-config/**` (module, controller, service, repository, DTO, types, service spec).
- `backend/src/modules/crm/loyalty-math.ts` + spec; `backend/src/modules/reservations/reservation-math.ts` + spec.
- `backend/src/app.module.ts`: `CrmConfigModule`, `ReservationConfigModule`.
- `backend/prisma/seed.ts`: `seedCrmDemo`, called after `seedQueueDemo`.

## Decisions
- **Permission sort order.** The new keys sit right after `guests.orders.confirm` (sortOrder 14, 15, 16); `reports.view`, `admin.*` shift by 3 in both `catalog.ts` and the migration (`UPDATE ... SET sortOrder = sortOrder + 3 WHERE sortOrder >= 14`, same trick as the Phase 4 migration). NONE grants are absent rows (waiter/bartender get no `crm.loyalty` row). Grants are inserted for every tenant via `personas JOIN VALUES` with `ON CONFLICT DO NOTHING`.
- **Tenancy.** `ReservationTable` has no `tenantId`, so it is NOT in `TENANT_MODELS` (the extension would inject `where.tenantId` and Prisma would reject it). It is only reached through `Reservation` (scoped), like the Phase 3 line models. R-C must always filter by reservation / table ids that came from a scoped query.
- **CrmConfig per tenant** (`get(tenantId)`), **ReservationConfig per outlet** (`get(outletId)`); both cache 5 s, invalidated on save, merge defaults. Validation errors: `CRM_CONFIG_INVALID` (first tier 0, unique keys, strictly ascending spend) and `RESERVATION_CONFIG_INVALID` (autoNoShow 0 or >= hold; each weekday once; open != close). `openingHours` may be empty (closed). Class-validator ranges: tier multiplier 1..10, pointValue 0.01..10, maxRedeemPercent 1..100, durationMinutes 30..360, etc.
- **Route order.** `GET /crm/config` and `GET /reservations/config` are literal paths. The config modules are registered after Phase 5 modules; R-B/R-C must not add `GET /crm/:id` or `GET /reservations/:id` before them (R-B's contract has `/crm/customers/...`, so fine). Planner: when adding the `CrmModule`/`ReservationsModule` lines, put them after the two config modules.
- **Tier/earn maths** work in paise to avoid float drift (`990 x 2 / 100 = 19.8 -> 19`).
- **`reverseFor`** returns `{ takeBack, giveBack }` (the contract only described the meaning): `takeBack` = earned x ratio (rounded half up), `giveBack` = redeemed x ratio. Ratio clamped 0..1.
- **`birthdayInWeek(birthday: Date | 'YYYY-MM-DD', today: Date, tz)`**: week = Mon-Sun of the *calendar* date of `today` in `tz` (not the 05:00 business day).
- **`isLapsed`**: a customer who never visited (`lastVisitAt` null) is NOT lapsed (R-B decides whether to list them under the segment). Lapsed means `>= days x 24 h` ago.
- **`slotsFor(date: 'YYYY-MM-DD', cfg, tz)`**: `date` is the service day; slots anchor at the opening time; the weekday of `date` picks the hours (0 = Sunday); close <= open means after midnight; no hours for the day = no slots. Extra export `zonedInstant(isoDate, minutesSinceMidnight, tz)` (wall clock to UTC, DST-safe) for R-C.
- **`slotAvailability`** returns `{start, available, suggestedTableIds}`; `suggestedTableIds` is an addition to the contract (the table `fitTables` chose) so R-C can build `suggestedTables` without a second pass. Reservations passed in are `{status, startAt, endAt, tableIds}`; only UNCONFIRMED / CONFIRMED / SEATED block; bookings without tables block nothing. Also exports `ACTIVE_RESERVATION_STATUSES`, `FitTable`, `ReservationSlice`.
- **`fitTables`**: in-area smallest fit wins over a closer fit in another area.
- **`parseReservationReply`** reuses `parseReply` for CANCEL/STATUS; the queue-only `LATE` maps to UNKNOWN.
- **Liquor identification (for R-B):** `TaxClass.isLiquor`; order-item pricing snapshots it as `tax.snapshot.isLiquor` (see `orders/order-view.ts` line ~83). No product-level flag.
- **Seed:** CrmConfig defaults and ReservationConfig (`onlineBooking: true`) are created only when absent. Customers Vikram S (Gold, 3120 pts), Anita P (Silver, 1240), Rahul S (Member, 280, last visit 75 days ago), Meera K (Member, birthday = today, so "this week"); ledger lines are EARN x2 + REDEEM/ADJUST, the last EARN absorbs the remainder and the seed throws if the sum differs from the balance. Customers are created only when `(tenant, phoneHash)` is absent. Reservations today: 20:00 Kavya R x12 Birthday on R7+R8 (deposit REQUIRED 3000), 21:30 Arjun N x6 on R9 (UPI 1500 PAID, customer profile created with source RESERVATION, consent off), 22:00 Match night group x8 UNCONFIRMED online, no tables (deposit REQUIRED 2000). Keyed by a deterministic sha256 `publicToken` per outlet and business date. Rooftop R7-R9 are bumped from 4 to 6 seats when they still have 4 (the board shows R9 as a 6-seater).

## Migration notes (please double check in CI)
- Written in Prisma's emit order: CreateEnum x5, AlterEnum (`PaymentMethod` ADD VALUE 'LOYALTY'; `QueueMessageKind` x5), AlterTable (orders.customerId, queue_messages.reservationId), CreateTable x6, CreateIndex, AddForeignKey, then the permission rows. The new enum values are not used in the migration.
- Default names: `customers_tenantId_phoneHash_key`, `customers_tenantId_lastVisitAt_idx`, `customers_tenantId_tierKey_idx`, `loyalty_entries_customerId_createdAt_idx`, `loyalty_entries_orderId_idx`, `reservations_publicToken_key`, `reservations_outletId_startAt_idx`, `..._outletId_status_idx`, `..._phoneHash_idx`, `..._tenantId_idx`, `reservation_tables_pkey` (composite), `reservation_tables_tableId_idx`, `orders_customerId_idx`, `queue_messages_reservationId_idx`.
- FKs: orders.customerId SET NULL; loyalty_entries.customerId CASCADE; reservations.customerId SET NULL; reservation_tables.reservationId CASCADE (all ON UPDATE CASCADE).
- `birthday` is `DATE`; `lifetimeSpend` `DECIMAL(12,2) NOT NULL DEFAULT 0`; `updatedAt` has no DB default (Prisma `@updatedAt`).
- Risk: the `ALTER TYPE ... ADD VALUE` statements run inside the migration transaction. That is fine on PG 12+ as long as the values are unused in the same migration (they are).

## Deviations
None from the contracts, apart from the additive `suggestedTableIds` and `zonedInstant` export.

## Requests
- R-B: use `crmWithDefaults` / `CrmConfigService.get(tenantId)`; import `CrmConfigModule`. Liquor flag as noted above.
- R-C: import `ReservationConfigModule` for `ReservationConfigService.get(outletId)`; use `slotAvailability`, `zonedInstant`, `depositFor`, `parseReservationReply`. Never put `ReservationTable` in a tenant-filtered `where`.
- Planner: put `CrmModule` / `ReservationsModule` after the config modules in `app.module.ts`.

## Untested
No toolchain: nothing compiled or run under jest, `prisma validate`, or `migrate diff`. The two pure-logic specs (54 tests) were executed once with a throwaway Node 22 type-stripping harness (not committed) and passed; the config service specs, seed and migration were not executed.
