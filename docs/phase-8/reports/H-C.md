# H-C report: attendance, clock, tips pool + ledger, payroll export, absent job

## Files (all under `backend/src` unless noted)
New, `modules/hr/attendance/`: `attendance-calc.ts` (pure: shift matching, clock state machine, day grouping, overtime allocation, day status), `attendance.repository.ts`, `attendance.service.ts`, `attendance.controller.ts`, `attendance.dto.ts`, `attendance-jobs.service.ts`, `hr-attendance.module.ts` (`HrAttendanceModule`), `attendance-test-kit.ts` (fakes, no jest API), specs.
New, `modules/hr/tips/`: `tips-math.ts`, `tips.repository.ts`, `tips.service.ts`, `tips.controller.ts`, `tips.dto.ts`, `hr-tips.module.ts` (`HrTipsModule`), specs.
New, `modules/hr/payroll/`: `payroll.service.ts`, `payroll.repository.ts`, `payroll.controller.ts`, `payroll.dto.ts`, `payroll-export.ts`, `hr-payroll.module.ts` (`HrPayrollModule`), spec.

Edited outside my folders:
- `modules/accounting/ledger.service.ts`: `TIP_PAYOUT` added to `LOCK_EXEMPT_SOURCES` (+ doc comments); `ledger.service.spec.ts`: the exempt-source test now includes it.
- `modules/auth/auth.service.ts`: new public `verifyPinAmong(actorId, pin, candidateIds)` in a `// Phase 8 H-C` block (same 3 tries / 5 min lockout and error shapes as `pinLogin`).
- `app.module.ts`: the three modules registered right after `HrConfigModule` (H-B's `HrModule` should follow).

## Endpoints (contract 2.5, all literal paths)
`POST /hr/clock` (no `@Can`, any signed-in user), `GET /hr/attendance/today`, `GET /hr/attendance`, `POST /hr/attendance/events`, `PATCH /hr/attendance/events/:id`, `POST /hr/attendance/mark-leave`, `GET /hr/tips`, `PUT /hr/tips/:weekStart`, `POST /hr/tips/:weekStart/lock`, `GET /hr/payroll/preview`, `GET /hr/payroll/export`.

## Clock (for H-E)
- Result: `{ staff:{id,userId,name,roleKey,designation}, action, at, status, lateMinutes, workedMinutes }`. `status` is `ON_SHIFT | LATE | ON_BREAK | DONE | ...`; on IN after the grace it is `LATE` with `lateMinutes > 0`. `workedMinutes` deducts breaks taken (D-14).
- With `pin`: the PIN is matched among the active StaffProfile users of the outlet (`AuthService.verifyPinAmong`). Wrong tries count against the signed-in POS user's own PIN record. Errors `PIN_INVALID` 401 (`details.attemptsLeft`), `PIN_LOCKED` 423 (`details.lockedUntil`), wrong order 409 `CLOCK_SEQUENCE` (`details.state/action`). No staff profile: 404 `STAFF_PROFILE_NOT_FOUND`.
- Shift: IN matches the nearest non-cancelled shift by start within +-4 h (instants, so across midnight); break/out events inherit the session's shift. A session left open past shift end + 4 h ("missing") no longer blocks a new IN.

## Decisions
- **D-14 everywhere**: all callers use `workedFromEvents(..., {deductBreaks:true})` (via `buildDays`): attendance, overtime, tips hours, payroll.
- Day key: shift date when matched, else the 05:00 business date, so 02:05 clock-outs stay on the evening. Overtime = `overtime()` per staff per Mon-Sun week, allocated to days (daily excess per day, any extra weekly excess on the last worked day); payroll/attendance fetch whole weeks so a period edge does not cut a week.
- Tips: week = Mon-Sun business dates (05:00 cut-over). Tips from PAID payments by `createdAt`; cash excluded unless `includeCashTips`. Service charge from orders with status PAID or CLOSED (paidAt, else createdAt, in the window). House share = percent of service (2 dp half up). DRAFT is recomputed on every GET; `PUT` persists method + adjustments (adjustments list replaces all when given). LOCKED is a snapshot.
- Lock: refuses `TIP_POOL_UNALLOCATED` (pool not fully split, e.g. nobody has hours), `TIP_POOL_EMPTY` (no tips and no service), `TIP_POOL_LOCKED`; negative payout `ADJUSTMENT_TOO_LOW` 400. Journal TIP_PAYOUT dated the week's Sunday, sourceId = pool id: Dr TIPS_PAYABLE, Dr SERVICE_CHARGE, Dr SERVICE_CHARGE_INCOME (positive adjustments), Cr PAYROLL_PAYABLE (pool + net adjustments), Cr SERVICE_CHARGE_INCOME (house share and negative adjustments). Zero lines omitted. Advisory lock per outlet-week.
- Missing clock-outs in a tips week are returned as `warnings.missingClockOuts`, not blocking.
- Payroll: a LOCKED pool counts in the period that contains the pool's last day (Sunday). There is no export-tracking table, so "a later lock only affects later exports" holds in the sense that files already downloaded are never changed; re-running a period after a late lock will include it.
- Payroll preview excludes inactive staff with no data in the period; absent days only for shifts that already ended; `outletIds` limited to outlets the user is assigned to (`NO_OUTLET_ACCESS` 403).
- Blockers carry `name` and `outletId` besides `{staffId, date, kind}`; `PAYROLL_BLOCKED` message e.g. "2 staff have missing clock-outs (Arun 14 Nov, Lena 18 Nov)" with `details.blockers`.
- Absent job: every 5 min (off in test), `runAsSystem`; shifts started in the last 6 h; one Notification per shift (`type 'alert'`, `data.kind = 'HR_ABSENT'`, `shiftId`) to `hr.attendance` EDIT holders of the outlet via `GuestNotificationsService.notify`; dedup by querying that JSON.
- Manager edits: `POST events` and `PATCH events/:id` (void + insert, source MANAGER, `editedById`, `editReason`, AuditTrail rows `attendance.event.add|edit`); reason >= 3 chars (`REASON_REQUIRED`), no future times (`EVENT_IN_FUTURE`), `EVENT_VOIDED`, `EVENT_NOT_FOUND`. Sequence validity of manager events is not enforced (worked time ignores stray events).
- Mark leave: approved 1-day `LeaveRequest` + cancels that day's shifts; `INSUFFICIENT_BALANCE` for paid types (entitled from the balance row else config, + adjusted, - approved in the leave year), `LEAVE_OVERLAP`, `LEAVE_TYPE_UNKNOWN`, `STAFF_NOT_FOUND`.

## xlsx decision
`exceljs` is already a dependency (used by product import), so the generic export is a real `.xlsx` (sheet "Payroll", `PAYROLL_GENERIC_COLUMNS`, bold frozen header). Tally and Zoho are CSV from H-A's best-effort layouts (still unconfirmed against the vendors' templates).

## Where I would prefer H-B's code
I read Prisma directly (no H-B imports, so no compile coupling) in `AttendanceRepository`: `profileByUser`/`profilesByOutlets` (H-B `StaffService`), `shiftsByDate` (`RosterRepository.shiftsBetween`), `approvedLeave` (`LeaveRepository.approvedBetween`). Mark-leave duplicates H-B's balance rule in `AttendanceService.markLeave`; a shared leave-balance helper would be better.

## Unsure / please check in CI
- No toolchain: nothing compiled or run. Specs were traced by hand.
- Prisma JSON path filter on `Notification.data` (absent-alert dedup) and `tipPool.upsert` with the composite key `outletId_weekStart`.
- `deviceId` on events is never set (JWT carries no device id).
- PIN lookup matches among all active staff of the outlet; two staff with the same PIN resolve to the first match.
- Tips lock `TipPoolLine` rows are written through `tipPoolLine.createMany` after `deleteMany` (replace on each save).
- ICU narrow no-break space in `localTimeLabel` is normalised.
