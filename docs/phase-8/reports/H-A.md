# H-A report: data model, permissions, hr persona, chart additions, config, pure logic, seed

## Files changed
- `backend/prisma/schema.prisma`: enums `ShiftStatus`, `AttendanceEventType`, `LeaveStatus`, `SwapStatus`, `TipSplitMethod`, `TipPoolStatus`; `QueueMessageKind.STAFF_ROSTER`; `JournalSource.TIP_PAYOUT`; models `StaffProfile`, `Station`, `ShiftTemplate`, `Shift`, `AttendanceEvent`, `LeaveRequest`, `LeaveBalance`, `ShiftSwap`, `TipPool`, `TipPoolLine` (FK to `TipPool`, CASCADE), `HrConfig`, exactly as PLAN 2.1. No other relations.
- `backend/prisma/migrations/20261205100000_staff_hr/migration.sql`: hand-written (see "Migration notes").
- `backend/src/common/permissions/catalog.ts`: keys `hr.roster|attendance|leave|tips|payroll` (group "People & money", sortOrder 22-26; `reports.view` and `admin.*` move to 27-30), new persona `hr`, grants for admin, manager, accountant.
- `backend/src/common/tenancy/tenant-scope.extension.ts`: ten models added to `TENANT_MODELS` (not `TipPoolLine`).
- `backend/src/modules/accounting-config/default-chart.ts`: 2070 Payroll payable (`PAYROLL_PAYABLE`, under 2000), 4970 Service charge income (`SERVICE_CHARGE_INCOME`, under 4000). `ensureChart` needed no change: it adds whatever the list has and the system keys are exported through `SYSTEM_KEYS`.
- `backend/src/modules/hr-config/**`: module, controller (`GET/PUT /hr/config`), service, repository, types + defaults, DTO, spec.
- `backend/src/modules/hr/hr-math.ts` + `hr-math.spec.ts`.
- `backend/src/app.module.ts`: `HrConfigModule` after `ReservationsModule`. H-B must register `HrModule` after this line.
- `backend/prisma/seed.ts`: `seedHrDemo` (after `seedAccountingDemo`) and six users in `DEMO_USERS`.
- `frontend/lib/core/auth/permission_keys.dart`: `Perm.hrRoster|hrAttendance|hrLeave|hrTips|hrPayroll`.
- `frontend/lib/core/shell/mobile_nav.dart`: `'hr': ['staff', 'accounting', 'users', 'personas']`.
- `frontend/test/shell/nav_filter_test.dart`: `hrMatrix()` + a footer-bar test for the hr persona (small addition outside the owned list, to pin the map).

## Seed logins (all on the MAIN outlet, all password + PIN)
| User | Persona | Password | PIN |
|---|---|---|---|
| `lena` (HR, cashier profile) | hr | `Hr@12345` | 6802 |
| `meera` (bartender) | bartender | `Bartender@123` | 1357 |
| `arun` (captain) | captain | `Captain@123` | 2468 |
| `priya` (manager) | manager | `Manager@123` | 3579 |
| `daniel` (chef) | chef | `Chef@123` | 4680 |
| `ravi` (cashier) | cashier | `Cashier@123` | 5791 |

Display names are first names only (matches the board grid and the exit-test wording). Phones `+919876500201`-`206` are set on the users when they have none. WhatsApp consent: everyone except Daniel (so publish shows a skipped person). Hourly cost set for the five board staff (220, 260, 300, 250, 180); Lena has none (shows as uncosted).

## Seed content
- `HrConfig` defaults, stations Main bar / Rooftop bar / Kitchen / Floor, templates Evening 16:00-00:00 and Late 19:00-02:00 (30 min break).
- A `PUBLISHED` roster for the **current outlet-local week** using the Staff.dc.html grid (Fri Meera = Late, Main bar; Meera Sat on Rooftop bar). Lena is not rostered.
- Leave balances (casual 8, sick 6, earned 12) for the leave year of today; two earlier approved requests so Meera casual reads 6 and Ravi sick reads 5; three PENDING requests at the board's offsets from the roster week: Ravi sick Fri, Meera casual Sun of next week (+13 days), Daniel earned Mon-Fri two weeks on (+21..+25).
- Idempotent: upserts on unique keys, `findFirst` for shifts and leave, existing rows are never overwritten.

## hr-math.ts (`modules/hr/hr-math.ts`)
All of PLAN 2.3, plus helpers `mondayOf`, `weekDates`, `datesBetween`, `leaveYearOf`, `labourCost`, `tallyLines`. 78 spec cases; with a throwaway harness every statement and branch is covered (checked with V8 coverage).
Decisions and signature details that H-B/H-C need:
- **Dates are `YYYY-MM-DD` strings, instants `Date`, durations whole minutes, money `Prisma.Decimal`** (inputs accept `Decimal | string | number`).
- `workedFromEvents(events, shift?, now = new Date(), { deductBreaks? })`. **`workedMinutes` is the clocked span and does NOT subtract breaks by default**, because the exit test says 18:52 to 02:05 with a 30 min break is "7 h 13 m worked". `breakMinutes` is reported separately; `{ deductBreaks: true }` gives 6 h 43 m. Please confirm which one payroll and tips want. An open session counts up to `now` until it is "missing"; a missing one contributes 0 minutes. Without a shift the deadline is last clock-in + 12 h + 4 h.
- `attendanceStatus({shift, events, now, lateGrace, absentAfter, onLeave?})` returns `{ status, lateMinutes }`. LATE covers both "not yet clocked in, past the grace" (waiting minutes) and "clocked in late, still on shift"; ABSENT at `waited >= absentAfter`; the grace itself is still on time. DONE keeps `lateMinutes`.
- `overtime` is minutes. `weekHours` takes `{startAt, endAt, breakMinutes, status?}` and skips CANCELLED.
- `leaveDays(from, to, halfDay?)` throws a plain `Error` for from > to or a half day on a multi-day range (callers validate first).
- `clashFor` returns `{ roleKey, remaining, min, date }` (extra `date` = the worst day). Only days on which the requester is rostered count. Cancelled shifts and pending leave do not count.
- `coverCandidates(shift, staff, shifts, leaves, weekly)`: `weekly` is `Record<staffId, scheduled minutes in that week>` (the shift itself excluded); the shift's role is its holder's role; candidates are excluded if rostered on the same date or in an overlapping shift.
- `splitTips`: BigInt largest remainder on paise (weights scaled to 1e-6); EQUAL splits equally among lines with hours > 0; with no weight at all everything is zero (the pool stays unallocated, H-C must handle it); `share` is 4 dp for display.
- `labourCostPercent` returns `number | null`; `labourCost` returns `{ cost, percent, uncostedStaff }`.
- `forecastSales` returns `Record<date, number | null>`: weeks without history are left out of the average, not counted as zero.
- Payroll: `payrollRows({from,to,staff,worked,scheduled,leave,tips})` (per-day inputs) returns `PayrollRow[]` (one `tipsAndService` number); `toCsv(rows, columns)` writes CRLF + trailing CRLF; `PAYROLL_GENERIC_COLUMNS`, `PAYROLL_ZOHO_COLUMNS`, `PAYROLL_TALLY_COLUMNS` + `tallyLines(rows, periodEnd)` (long format Date / Employee Name / Attendance/Production Type / Value, DD-MM-YYYY). **The Tally and Zoho layouts are best-effort guesses** of the vendors' import templates, kept in constants so they are easy to change.
- Times: shifts use `zonedInstant`; specs cover IST (overnight, 16:00-00:00, 19:00-02:00, no DST) and New York (fall-back night = 9 h, spring-forward night = 7 h).

## Migration notes (please double check in CI)
- Order: AlterEnum x2 (`QueueMessageKind` ADD VALUE `STAFF_ROSTER`, `JournalSource` ADD VALUE `TIP_PAYOUT`, neither used in the migration, so fine inside the transaction on PG 12+), CreateEnum x6, CreateTable x11, CreateIndex x14, one AddForeignKey, then data rows.
- Index names are Prisma defaults (e.g. `staff_profiles_outletId_userId_key`, `shifts_outletId_date_idx`, `leave_balances_staffId_typeKey_year_key`, `tip_pool_lines_poolId_staffId_key`). Primary keys: `id`, except `hr_configs_pkey` on `outletId`. `updatedAt` columns have no DB default. Only FK: `tip_pool_lines_poolId_fkey` ON DELETE CASCADE ON UPDATE CASCADE.
- Data: `UPDATE permissions SET sortOrder = sortOrder + 5 WHERE sortOrder >= 22` (before the insert), five permission rows, the `hr` persona for **every** tenant (`ON CONFLICT ("tenantId","key") DO NOTHING`, `PASSWORD`, home `/staff`), grants via `personas JOIN VALUES ... ON CONFLICT DO NOTHING` (admin, manager, hr: five EDIT; hr: `admin.users` VIEW, `accounting.view` VIEW; accountant: `hr.tips` VIEW, `hr.payroll` EDIT).
- Ledger accounts: for every tenant with a group account code `2000` / `4000`, inserts 2070 (`PAYROLL_PAYABLE`, LIABILITY, parent = the 2000 group) and 4970 (`SERVICE_CHARGE_INCOME`, INCOME, parent = the 4000 group), skipped when the tenant already has that code or that systemKey. Tenants without a chart get them from `ensureChart` on first access.
- Risk: the `hr` persona gets `accounting.view` VIEW but `GET /accounting/config` etc. call `ensureChart` lazily; fine. If a tenant renumbered the 2000 group the insert is skipped and `ensureChart` (matches by systemKey / code) fills it in later.

## Deviations and things to know
- The plan's exit test dates (week 17-23 Nov, "Sun 30 Nov") are 2025 weekdays; in 2026 17 Nov is a Tuesday. The seed and the specs use the real Mondays (16 Nov 2026) and the seed roster follows the current week, not fixed dates.
- `ensureChart` is unchanged; the spec `accounting-setup.service.spec.ts` derives counts from `DEFAULT_CHART`, so it adapts.
- `hr` mobile tabs: only `accounting`, `users`, `personas` are openable with the hr grants today (`my-shifts` is a placeholder needing `sales.orders.take`; `dashboard` needs `reports.view`). `staff` is listed first and is skipped until H-D adds the `staff` nav item.

## Requests
- H-B: register `HrModule` after `HrConfigModule` in `app.module.ts`; `HrConfigService.get(outletId)` is the accessor (5 s cache); the whole `HrConfigValue` is required on PUT; error code `HR_CONFIG_INVALID` (400).
- H-C: `TIP_PAYOUT` and the two chart accounts (`PAYROLL_PAYABLE`, `SERVICE_CHARGE_INCOME`) exist; `LOCK_EXEMPT_SOURCES` is yours. Decide `deductBreaks` (above). Create `TipPoolLine` rows only through `TipPool` (not tenant-scoped); pass `tenantId` explicitly on creates (none of the new models are in `TenantScopedDelegate`).
- H-D: add the `staff` nav item (visible with any `hr.*` VIEW, `alsoPermissions`); `Perm.hr*` exist; the hr persona's home route is `/staff`.

## Untested
No toolchain: not compiled by the repo's `tsc`, not run by jest, `prisma validate`, `migrate diff` or `prisma db seed`. Throwaway Node 22 harness in `/tmp` (BigInt `Decimal` stub, jest shim, transpile-only): `hr-math.spec.ts` 78/78 passed; `hr-config.service.spec.ts` passed except one `expect.any` call my shim lacks. A `tsc --strict` pass over `hr-math.ts`, its spec and `hr-config` showed no errors beyond missing third-party types (so `Prisma.Decimal` typing was not exercised). The migration SQL, seed, controller, repository and the Dart test were not executed.
