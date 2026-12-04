# H-B report: staff profiles, roster, leave, swaps, self-service

## Files
New under `backend/src/modules/hr/`: `hr.module.ts`, `hr-common.ts`, `hr-support.repository.ts`, `hr-test-kit.ts`, and per folder:
- `staff/`: controller (`/hr/staff`, `/hr/stations`, `/hr/shift-templates`), `staff.service.ts`, `catalog.service.ts` (stations and templates), repository, dto, types, spec.
- `roster/`: controller, `roster.service.ts`, repository, `roster-math.ts` (pure), `shift-view.service.ts`, dto, types, specs.
- `leave/`, `swaps/`, `me/`: controller, service, repository, dto, types, specs.

Outside `modules/hr/` (all in `// Phase 8 H-B` blocks or marked):
- `backend/src/app.module.ts`: `HrModule` right after `HrConfigModule`.
- `backend/src/modules/queue-messaging/queue-messaging.service.ts`: `enqueueStaff`.
- `backend/src/modules/queue-messaging/queue-templates.ts`: STAFF_ROSTER copy (en; ta/hi are the English copy).
- `queue-messaging.service.spec.ts` and `queue-sender.service.spec.ts`: new describes.

## Exports for H-C (all exported from `HrModule`; import the module)
- `StaffService.profileForUser(userId: string, outletId: string): Promise<StaffRecord | null>` (`modules/hr/staff/staff.service.ts`).
- `StaffService.profilesByOutlet(outletId: string, opts?: { includeInactive?: boolean }): Promise<StaffRecord[]>` (active only by default; pass `includeInactive: true` for payroll).
- `StaffService.profilesByIds(ids: string[]): Promise<StaffRecord[]>`.
- `StaffRecord = StaffProfile & { name; username; phone }` (`staff/staff.types.ts`; phone is unmasked, server side only).
- `RosterRepository.shiftsBetween(outletId: string, fromDate: string, toDate: string): Promise<Shift[]>` (`roster/roster.repository.ts`). Dates are inclusive `YYYY-MM-DD` on `Shift.date`, non-cancelled, ordered by start.
- `LeaveRepository.approvedBetween(outletId: string, fromDate: string, toDate: string): Promise<LeaveRequest[]>` (`leave/leave.repository.ts`). APPROVED requests overlapping the range.
- Also exported: `LeaveService` (`balanceLines`), `ShiftViewService`, `HrSupportRepository`.

`HrModule` imports `HrConfigModule` and `QueueMessagingModule` and never imports H-C's modules.

## Response shapes (where the plan was loose)
- List endpoints return `{ data: [...] }`: `GET /hr/staff`, `/hr/stations`, `/hr/shift-templates`, `/hr/leave`, `/hr/swaps`, `/hr/cover`. `GET /hr/leave/balances` returns `{ year, types, data:[{staff, balances[]}] }`.
- `GET /hr/me/colleagues` is a plain array `[{id (StaffProfile id), userId, name, roleKey, designation}]`. `toStaffId` is a StaffProfile id.
- `GET /hr/me`: `{ staff, today:{ shift, status:{status, lateMinutes}|null, clockedInAt, onBreak }, upcoming (published, tomorrow..+14 days), tipsThisWeek (number), leaveBalances: BalanceLine[], pendingLeave, swaps:{ outgoing, incoming } }`. A swap is `{id, status, note, shift: ShiftView, from:{id,userId,name}, to:{...}, direction, createdAt, updatedAt}`; cancelled swaps are left out.
- Money, days and hours in JSON are numbers (2 dp).
- Roster: `staff[]` rows add `active, maxWeeklyHours`; `overHours` is hours above the person's limit (0 when fine). `published` = at least one non-cancelled PUBLISHED shift in the week; `hasDraftChanges` = at least one DRAFT.
- Roster labour %: cost and forecast are taken over days that have a forecast. `labourCostPercent` is null with no forecast, and `uncostedStaff` counts everyone scheduled without an hourly cost.
- Forecast = same-weekday average of the previous 4 weeks, net = `subtotal - discountTotal` of PAID orders, bucketed by business date (05:00) from `paidAt`.
- Publish returns `{ published, notified, whatsapp, skippedWhatsapp:[{staffId,name,reason: NO_CONSENT|NO_PHONE|WHATSAPP_DISABLED}] }` (`whatsapp` and `skippedWhatsapp` are additive). `notified` = staff notified in the app.
- Leave list items: `{id, staff, typeKey, typeName, fromDate, toDate, days, halfDay, reason, status, decidedAt, createdAt, balanceAfter, clash, cover}`. `balanceAfter` is available-minus-days for PENDING, the current balance for APPROVED, null otherwise. `clash` is `{roleKey, remaining, min, date}`. `cover` is `{shiftId, date, candidates:[{id,name}]}`. Clash and cover are only filled for PENDING in the manager list; the self-service views null them.
- `POST /hr/leave/:id/approve` returns `{ request, cancelledShifts: ShiftView[] }`. A half day does not cancel the shift. There is no balance block at approval (the manager may approve a clash or an overdraft).
- `PATCH /hr/leave/balances/:staffId` body `adjusted` is the new total manual adjustment (set, not add); `year` optional; audited.
- Cover candidates: `{id, userId, name, roleKey, designation, weeklyMinutes, maxWeeklyHours}`.
- Extra route: `POST /hr/me/swaps/:id/cancel` (offerer withdraws). `POST /hr/swaps/:id/approve` accepts `{force?}` for the hours re-check.

## Behaviours worth knowing
- Shift create/patch order of checks: `ON_LEAVE`, `SHIFT_OVERLAP`, `OVER_WEEKLY_HOURS`. Only the hours rule can be forced (`force: true`, needs hr.roster EDIT, audit action `hr.shift.force`). Also `TIME_INVALID`, `BREAK_INVALID`, `TEMPLATE_INVALID`, `STATION_INVALID`, `STAFF_NOT_FOUND`, `STAFF_INACTIVE`, `SHIFT_CANCELLED`.
- Changing a PUBLISHED shift sends it back to DRAFT, so it drops out of the staff app until the next publish (as the plan says). A reassigned or cancelled published shift also sends an immediate in-app notification to the old holder. Time/staff changes and cancels cancel the shift's open swaps.
- An approved swap moves the shift but keeps it PUBLISHED, so both people see the result.
- Copy week requires Mondays; skip reasons are `INACTIVE`, `ON_LEAVE`, `OVERLAP`. Copied shifts are DRAFT, recomputed from outlet-local times for the target date.
- Publish messages every staff member who had a draft, listing their whole week. WhatsApp is only queued with consent, a normalisable phone, `publishViaWhatsapp` and outlet WhatsApp on. `enqueueStaff(tx, { tenantId, toE164, body? | vars?, outletId? })` returns a boolean; it takes an optional `outletId` (not in the plan signature) for the outlet-enabled check and either a rendered `body` or `vars` for the STAFF_ROSTER template. The sender needed no change: a row with no entry/reservation sends the stored body as a session text with `vars: {}` and gets no SMS fallback (spec added, not runnable here, see below).
- Self-service errors: 404 `NOT_STAFF` (also for an inactive profile), `INSUFFICIENT_BALANCE` (paid types only), `LEAVE_OVERLAP`, `LEAVE_TYPE_INVALID`, `HALF_DAY_RANGE`, `DATE_INVALID`, `LEAVE_NOT_PENDING`; swaps: `SHIFT_NOT_FOUND`, `SHIFT_NOT_PUBLISHED`, `SHIFT_PAST`, `COLLEAGUE_NOT_FOUND`, `SWAP_EXISTS`, `SWAP_NOT_OFFERED`, `SWAP_NOT_OPEN`, `SWAP_NOT_ACCEPTED`, `SWAP_STALE`.
- `tipsThisWeek` reads the current week's `tip_pools` DRAFT or LOCKED row and returns the staff line's `amount + adjustment`, else 0. H-C owns pool computation: if the DRAFT pool is only computed on GET and not persisted, this stays 0 until it is saved or locked.
- `today.status` is null when the person has neither a published shift today nor a clocked session. Without a shift but with events it is ON_SHIFT, ON_BREAK, DONE or MISSING_CLOCK_OUT.
- Notifications: manager-facing ones use `permissionKey` `hr.leave` (leave requests) or `hr.roster` (accepted swaps) with `userId` null, type `approval`.
- Route order: no controller declares `GET /hr/:id`; `hr/leave/balances` routes are declared before `:id` actions.

## Verification
No jest/tsc/prisma. A throwaway esbuild + mini jest shim + BigInt Decimal stub (in `/tmp/hb`, not in the repo) ran the specs: staff, roster, leave, swaps, me, roster-math and `queue-messaging.service.spec.ts` pass (72 cases). `tsc` over the module with unresolved Prisma types showed only errors caused by the missing generated client. Not run: `queue-sender.service.spec.ts` (uses `jest.mock`), controllers/DTO validation, repositories (Prisma queries), the module wiring. CI is the compiler.

## Unsure
- `{data}` wrapping and the `me` shapes are my reading of the plan plus the planner's note for H-E; H-D should check against these.
- Create/edit checks run outside the write transaction (a concurrent double-create could slip past the overlap check); acceptable for a manager UI, no row lock.
- Repository types: `Promise.resolve([])` fallbacks in `*ByIds` helpers and `Prisma.*UncheckedCreateInput` for all creates; if CI flags a type, it is in those spots.
