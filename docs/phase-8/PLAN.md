# Phase 8 — Staff & HR: implementation plan

Branch: `phase-8-staff-hr`, stacked on `phase-7-accounting` (PR #12). The PR targets `main` and shows only Phase 8
once #12 is merged. Builds on Phases 1–7.
ERP spec: `docs/ERP_REQUIREMENTS.md` §1.10 (Staff & HR: rosters, clock-in, attendance, tip pooling, payroll
inputs) and the HR persona listed in §0.

**UI source of truth:**
- `docs/ui-design/project/Staff.dc.html` — "Staff & shifts":
  - header actions Copy last week · Publish roster · Add shift;
  - tabs Roster · Attendance · Leave · Shift templates · Tips & service charge · Payroll export;
  - the week grid with hours, labour cost % of sales, today's attendance and the Edit shift drawer.
- `HRScreens.dc.html`: leave requests with balance and clash, the tips & service charge pool and split, payroll
  export.
- `MobileStaff.dc.html` → "Staff app · My shifts & swaps": today's shift and clock-in status, upcoming shifts,
  swap, tips this week, leave balance, request leave.

**Status: READY TO BUILD.** All decisions are in section 6. Nothing blocks the build.

**Boundary, from the board:** "Bank account and salary details stay in your payroll software. This app sends
hours, overtime and tips only." We do **not** compute salaries.

---

## What we are building

**Roster.**
- Managers build the week from **shift templates** (Evening 4 pm–12 am, Late 7 pm–2 am) or custom times, per
  staff member, date and station, with break and overtime rules.
- **Copy last week**; clash checks (overlap, approved leave, weekly hours over the limit).
- A live **labour cost %** estimate: scheduled hours × hourly cost, against the sales forecast for those days.
- **Publish** sends each person their week on WhatsApp (with consent) and in the app.

**Attendance.**
- Staff **clock in / out by PIN on the POS** (the existing staff PIN login), with breaks.
- Today's view against the roster: on shift, late N min, absent, on break, missing clock-out.
- Managers fix entries with a reason (audited), mark leave, or **find cover**: same role, not rostered, not on
  leave, under the hours limit.

**Leave.**
- Types (casual, sick, earned) with yearly entitlements and balances.
- Staff request leave from the app; managers approve or decline.
- A **clash** warning when approval would leave too few people of that role on a day ("Match night · 1 bartender
  left") and a cover hint.

**Shift swaps.** A staff member offers a shift to a colleague, the colleague accepts, and the manager approves;
the roster updates.

**Tips & service charge.**
- For each week, the **pool** = card/UPI/cash tips recorded on payments + the staff share of service charge
  collected.
- Split by **hours × role points** (default), equal shares, or hours only; the house keeps a configurable share of
  the service charge.
- Adjust lines, then **Lock & add to payroll**: payout lines plus a ledger journal that moves the money from
  tips/service-charge payable to payroll payable.

**Payroll export.** For a period and outlets: per staff, days present/absent/leave, hours, overtime, tips and
service share. Generic Excel (.xlsx), Tally payroll (CSV in Tally's attendance-import layout) or Zoho Payroll CSV.
Blocked, with a "Fix attendance" link, while clock-outs are missing.

**Staff app.** My shifts:
- today's shift and clock status;
- the next shifts, with swap status;
- tips this week;
- leave balance;
- request leave and swap a shift.

**Exit test (pilot gate):**
1. HR persona Lena adds shift templates Evening 16:00–24:00 and Late 19:00–02:00 (next day), stations Main bar /
   Rooftop bar / Kitchen / Floor, and role points: Bartender 1.2, Captain 1.3, Chef 1.2, Cashier 1.0,
   Manager 1.0, Waiter 1.0. Hourly cost is set for 5 staff.
2. Roster, week 17–23 Nov:
   - **Copy last week**, then edit Meera's Fri to Late · Main bar with a 30 min break.
   - Assigning Ravi a shift on a day he has approved leave is refused (`ON_LEAVE`).
   - Overlapping shifts are refused.
   - The hours column and "Labour cost 18.2% of sales" update.
   - **Publish**: each staff member with WhatsApp consent gets their week (log driver), and the staff app shows
     it.
3. Fri 7 pm: Meera clocks in at 6:52 pm by PIN on the POS → "On shift". Arun at 7:14 pm → "Late 14 min". Ravi
   doesn't → "Absent" at 4:15 pm (shift start + 15 min grace). Find cover for Ravi suggests Lena (cashier, not
   rostered, under 48 h) → assign.
4. Meera starts and ends a 30 min break. She clocks out at 2:05 am: 7 h 13 m on site, **6 h 43 m worked**
   (breaks taken are not paid time; D-14), 0 overtime (daily limit 9 h).
5. Leave:
   - Meera requests casual leave Sun 30 Nov. The manager sees "Match night · 1 bartender left" (fewer than the
     configured minimum of 2 bartenders) and approves anyway. Balance 6 → 5.
   - Ravi's sick leave on 21 Nov shows "Cover found: Lena".
6. Swap: Meera offers Sun 23 Evening to Arun → Arun accepts → the manager approves → the roster shows Arun on that
   shift.
7. Tips, week 17–23 Nov:
   - pool = tips ₹31,200 + service charge ₹12,540 − house 20 % of service (₹2,508) = ₹41,232;
   - split by hours × role points (Meera 1.2 × 46 h, …);
   - adjust one line by +₹100 with a reason;
   - **Lock & add to payroll** → payout lines plus a journal: Dr Tips payable 31,200, Dr Service charge payable
     12,540 / Cr Payroll payable 41,232, Cr Service charge income 2,508. It balances.
8. Payroll export, November: blocked by "2 staff have missing clock-outs (Arun 14 Nov, Lena 18 Nov)". Fix both in
   Attendance (with a reason) → export Excel: 15 staff, hours, overtime, tips. Tally CSV and Zoho CSV download.
9. Staff app (Meera, phone): today 7:00 pm – 2:00 am · Main bar, clocked in 6:52 pm · on time; next shifts; tips
   this week ₹3,420; leave balance 5 days; request leave and swap from there.

---

## 0. Ground rules (as in Phases 5–7)

1. Edit only the files your workstream owns (section 3). Put cross-workstream needs in your report under
   "Requests".
2. Contracts in section 2 are exact (names, paths, JSON keys, methods, error codes).
3. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can`,
   `@CurrentUser()`, `apiError`, `TenantContext`. Mutations run in `repo.transaction`.
   - Background jobs use `setInterval` (off when `NODE_ENV=test`) + `runAsSystem`.
   - Cross-module calls go through `@Optional()` hooks in a `@Global()` module (pattern: `crm-hooks.ts`,
     `accounting-hooks.ts`), bound on init.
   - Pass `tenantId` explicitly on creates of models outside `TenantScopedDelegate`.
4. Time: shifts are stored as UTC instants (`startAt`, `endAt`) plus the outlet-local `date` they belong to.
   Overnight shifts end the next calendar day but belong to the start date. Use the outlet timezone helpers
   (`businessDateFor`, `zonedInstant` from `reservation-math.ts`).
5. Money: `Decimal`; journals via `LedgerService.post` (balanced, idempotent on (source, sourceId)).
6. Frontend:
   - kit `core/ui/ui.dart`; colours from tokens;
   - repositories: abstract + Http + Mock (`--dart-define=HR_MOCK=true`);
   - every string through ARB with snake_case keys, prefix `hr_` (H-D) or `hr_me_` (H-E); ta/hi = English copies
     marked `x-untranslated`; don't edit the generated `app_localizations*.dart`.
7. **Frontend traps (these failed CI in earlier phases):**
   - `AppButton` never shrinks its label, so never give it a width it can't fit (prefer Wrap or full width; no
     narrow fixed columns for action buttons);
   - wrap `ListTile` family widgets on decorated cards in `Material(type: MaterialType.transparency)`;
   - wide tables need ~1000 px, so use cards below that;
   - horizontally scrolling tab bars need `ensureVisible` before tapping in tests;
   - tests: `tester.pump()` after `enterText`;
   - helper files import `flutter_test`;
   - don't mutate `const` mock lists;
   - importing riverpod with `show AsyncValue` hides `.when`, so import the whole package;
   - key prefixes must be unique per widget (tab-bar keys ≠ tab-body keys);
   - when a screen depends on data loaded by another provider, react with `ref.listen` when it arrives.
8. **Git:** each agent works only in its own worktree on its own `phase8/h-<letter>` branch (created by the
   planner), commits as it goes, never pushes, and writes `docs/phase-8/reports/H-<letter>.md`.
9. **No toolchain in the agent sandbox:** CI is the compiler (drift check included). Read every type you use; write
   specs and tests anyway. **Commit early and often:** a usage limit can stop you mid-task, and your work is only
   safe once committed.

---

## 1. Reuse map

| Need | Reuse | New |
|---|---|---|
| Staff = users | `User` (displayName, phone), `UserOutlet` (persona per outlet), `StaffPin` + PIN login (`AuthService.pinLogin`, device context) | `StaffProfile` (1:1 per user + outlet) |
| Clock in by PIN on the POS | the device + staff-PIN flow and lockout | `POST /hr/clock` (PIN or the signed-in staff member) |
| WhatsApp to staff | Phase 5 outbox (`queue_messages`, `QueueMessagingService`, log/meta drivers) | kind `STAFF_ROSTER`, plain-text session/utility message |
| Staff alerts | `Notification` + `userEvent` | late, absent, leave and swap requests |
| Tips | `Payment.tipAmount` | weekly pool |
| Service charge | `Order.serviceCharge`, the DAY_CLOSE journal (Cr `SERVICE_CHARGE`) | the payout journal |
| Ledger | `LedgerService.post`, chart system keys (`TIPS_PAYABLE`, `SERVICE_CHARGE`) | new `PAYROLL_PAYABLE`, `SERVICE_CHARGE_INCOME` accounts |
| Sales forecast | day totals / orders | average net sales of the same weekday over the last 4 weeks |
| Spreadsheet export | the existing xlsx/CSV export helpers (`modules/reports`, or `exceljs` if already a dependency) | — |

---

## 2. Shared contracts

### 2.1 Data model (owned by H-A) — migration `20261205100000_staff_hr`

```prisma
enum ShiftStatus { DRAFT PUBLISHED CANCELLED }
enum AttendanceEventType { CLOCK_IN BREAK_START BREAK_END CLOCK_OUT }
enum LeaveStatus { PENDING APPROVED DECLINED CANCELLED }
enum SwapStatus { OFFERED ACCEPTED APPROVED DECLINED CANCELLED }
enum TipSplitMethod { HOURS_X_POINTS EQUAL HOURS }
enum TipPoolStatus { DRAFT LOCKED }
// QueueMessageKind gains: STAFF_ROSTER

model StaffProfile {
  id               String   @id @default(uuid())
  tenantId         String
  outletId         String
  userId           String
  roleKey          String   // "bartender" | "captain" | "chef" | "cashier" | "manager" | "waiter" | … (config roles)
  designation      String?  // free text shown on the roster ("Bartender")
  defaultStationId String?
  hourlyCost       Decimal? @db.Decimal(10, 2)   // for the labour-cost estimate only; not salary
  maxWeeklyHours   Int      @default(48)
  joinedOn         DateTime? @db.Date
  whatsappConsent  Boolean  @default(false)
  active           Boolean  @default(true)
  createdAt        DateTime @default(now())
  updatedAt        DateTime @updatedAt
  @@unique([outletId, userId])
  @@index([tenantId])
  @@map("staff_profiles")
}

model Station {
  id       String  @id @default(uuid())
  tenantId String
  outletId String
  name     String  // "Main bar"
  active   Boolean @default(true)
  @@unique([outletId, name])
  @@map("stations")
}

model ShiftTemplate {
  id           String  @id @default(uuid())
  tenantId     String
  outletId     String
  name         String  // "Evening"
  startTime    String  // "16:00" outlet-local
  endTime      String  // "00:00"; end ≤ start = next day
  breakMinutes Int     @default(30)
  color        String? // token name, e.g. "accent" | "info"
  active       Boolean @default(true)
  @@unique([outletId, name])
  @@map("shift_templates")
}

model Shift {
  id           String      @id @default(uuid())
  tenantId     String
  outletId     String
  staffId      String      // StaffProfile.id
  date         DateTime    @db.Date              // outlet-local day the shift belongs to
  startAt      DateTime
  endAt        DateTime
  templateId   String?
  stationId    String?
  breakMinutes Int         @default(30)
  note         String?     // ≤ 140, shown to the staff member
  status       ShiftStatus @default(DRAFT)
  publishedAt  DateTime?
  createdById  String?
  createdAt    DateTime    @default(now())
  updatedAt    DateTime    @updatedAt
  @@index([outletId, date])
  @@index([staffId, date])
  @@map("shifts")
}

model AttendanceEvent {
  id          String              @id @default(uuid())
  tenantId    String
  outletId    String
  staffId     String
  shiftId     String?             // matched roster shift (nearest by start within ±4 h)
  type        AttendanceEventType
  at          DateTime
  source      String              // "PIN" | "APP" | "MANAGER"
  deviceId    String?
  editedById  String?             // manager edits
  editReason  String?
  voidedAt    DateTime?           // edits void the old event and insert a new one (audit trail)
  createdAt   DateTime            @default(now())
  @@index([outletId, at])
  @@index([staffId, at])
  @@map("attendance_events")
}

model LeaveRequest {
  id          String      @id @default(uuid())
  tenantId    String
  outletId    String
  staffId     String
  typeKey     String      // "casual" | "sick" | "earned" (config)
  fromDate    DateTime    @db.Date
  toDate      DateTime    @db.Date
  days        Decimal     @db.Decimal(4, 1)   // half days allowed
  reason      String?
  status      LeaveStatus @default(PENDING)
  decidedById String?
  decidedAt   DateTime?
  createdAt   DateTime    @default(now())
  @@index([outletId, status])
  @@index([staffId, fromDate])
  @@map("leave_requests")
}

model LeaveBalance {
  id        String  @id @default(uuid())
  tenantId  String
  staffId   String
  typeKey   String
  year      Int     // leave year (config start month)
  entitled  Decimal @db.Decimal(5, 1)
  adjusted  Decimal @db.Decimal(5, 1) @default(0)  // manual +/-
  @@unique([staffId, typeKey, year])
  @@map("leave_balances")
}

model ShiftSwap {
  id          String     @id @default(uuid())
  tenantId    String
  outletId    String
  shiftId     String
  fromStaffId String
  toStaffId   String
  status      SwapStatus @default(OFFERED)
  note        String?
  decidedById String?
  createdAt   DateTime   @default(now())
  updatedAt   DateTime   @updatedAt
  @@index([outletId, status])
  @@map("shift_swaps")
}

model TipPool {
  id                String         @id @default(uuid())
  tenantId          String
  outletId          String
  weekStart         DateTime       @db.Date   // Monday
  tips              Decimal        @db.Decimal(12, 2)
  serviceCharge     Decimal        @db.Decimal(12, 2)
  houseShare        Decimal        @db.Decimal(12, 2)
  pool              Decimal        @db.Decimal(12, 2)   // tips + serviceCharge − houseShare
  method            TipSplitMethod @default(HOURS_X_POINTS)
  status            TipPoolStatus  @default(DRAFT)
  journalId         String?
  lockedById        String?
  lockedAt          DateTime?
  createdAt         DateTime       @default(now())
  updatedAt         DateTime       @updatedAt
  lines             TipPoolLine[]
  @@unique([outletId, weekStart])
  @@map("tip_pools")
}

model TipPoolLine {
  id         String  @id @default(uuid())
  poolId     String
  pool       TipPool @relation(fields: [poolId], references: [id], onDelete: Cascade)
  staffId    String
  points     Decimal @db.Decimal(4, 2)
  hours      Decimal @db.Decimal(6, 2)
  share      Decimal @db.Decimal(7, 4)     // fraction 0–1
  amount     Decimal @db.Decimal(12, 2)
  adjustment Decimal @db.Decimal(12, 2) @default(0)
  adjustNote String?
  @@unique([poolId, staffId])
  @@map("tip_pool_lines")
}

model HrConfig {           // per outlet
  outletId    String   @id
  tenantId    String
  config      Json     // HrConfigValue (2.2)
  updatedById String?
  updatedAt   DateTime @updatedAt
  @@map("hr_configs")
}
```
- All models go in the tenant-scoped list except `TipPoolLine` (no `tenantId`; reached through `TipPool`).
- **Chart additions** (`AccountingSetupService.ensureChart` default chart, H-A edits it; migration inserts for
  existing tenants):
  - 2070 "Payroll payable" LIABILITY `PAYROLL_PAYABLE`;
  - 4970 "Service charge income" INCOME `SERVICE_CHARGE_INCOME`;
  - `JournalSource` gains `TIP_PAYOUT`.
- **Permissions** (catalog + migration grants):
  - `hr.roster` ("Roster & shift templates"), `hr.attendance` ("Attendance"), `hr.leave` ("Leave"), `hr.tips`
    ("Tips & service charge"), `hr.payroll` ("Payroll export"), in the People & money group;
  - new **hr** persona: all five EDIT, `admin.users` VIEW, `accounting.view` VIEW;
  - admin/manager: all five EDIT;
  - accountant: `hr.tips` VIEW, `hr.payroll` EDIT;
  - other staff personas: none (self-service needs only a signed-in staff member with a StaffProfile).

### 2.2 Config (H-A) — `modules/hr-config`

```ts
export interface HrRole { key: string; name: string; points: number; minPerDay: number }  // minPerDay: clash threshold
export interface LeaveType { key: string; name: string; perYear: number; paid: boolean }
export interface HrConfigValue {
  roles: HrRole[];               // default bartender 1.2/2, captain 1.3/1, chef 1.2/1, cashier 1.0/1, manager 1.0/1, waiter 1.0/2
  leaveTypes: LeaveType[];       // default casual 8, sick 6, earned 12
  leaveYearStartMonth: number;   // 1 (January)
  weekStartsOn: 1;               // Monday (fixed)
  lateGraceMinutes: number;      // 5: after this a clock-in is "Late N min"
  absentAfterMinutes: number;    // 15: no clock-in by start + this → Absent (alert)
  dailyOvertimeAfterHours: number; // 9
  weeklyOvertimeAfterHours: number; // 48
  tips: { method: 'HOURS_X_POINTS' | 'EQUAL' | 'HOURS'; houseSharePercentOfService: number /* 20 */; includeCashTips: boolean /* true */ };
  publishViaWhatsapp: boolean;   // true
}
```
- `GET /hr/config` (hr.roster VIEW) and `PUT /hr/config` (hr.roster EDIT).

### 2.3 Pure logic (H-A) — `modules/hr/hr-math.ts`, 100 % spec coverage

- `shiftInstants(date, startTime, endTime, tz) → {startAt, endAt}`: end ≤ start means the next day.
- `overlaps(a, b)`: half-open intervals.
- `workedFromEvents(events, shift?) → { workedMinutes, breakMinutes, firstIn, lastOut, missingClockOut, onBreak }`:
  - voided events are ignored;
  - unmatched BREAK_START/END pairs are handled;
  - a CLOCK_IN without a CLOCK_OUT is `missingClockOut` once the shift end + 4 h has passed.
- `attendanceStatus({shift, events, now, lateGrace, absentAfter}) → 'SCHEDULED' | 'ON_SHIFT' | 'ON_BREAK' | 'LATE'
  (with minutes) | 'ABSENT' | 'DONE' | 'MISSING_CLOCK_OUT' | 'ON_LEAVE'`.
- `overtime({dailyMinutes: number[], dailyLimitH, weeklyLimitH}) → minutes`: the greater of the daily-sum overtime
  and the weekly excess (no double counting).
- `weekHours(shifts) → minutes` of scheduled time minus breaks.
- `leaveDays(from, to, halfDay?) → Decimal`, inclusive.
- `leaveBalance(entitled, adjusted, approvedDays, pendingDays) → {available, afterPending}`.
- `roleCoverage(date, shifts, leaves, staff) → {roleKey: count}` and `clashFor(request, …, roles) → {roleKey,
  remaining, min} | null`.
- `coverCandidates(shift, staff, shifts, leaves, weekly) → staff[]` ranked:
  - same role; then not rostered that day; not on leave; under `maxWeeklyHours` after the shift;
  - then fewest hours this week.
- `splitTips({ pool, lines: {staffId, hours, points}[], method }) → {staffId, share, amount}[]`: amounts sum to the
  pool exactly (largest-remainder rounding to the paisa); zero hours → zero share.
- `labourCostPercent({ scheduled: {minutes, hourlyCost|null}[], forecastSales }) → number | null` (null with no
  forecast); staff without an hourly cost are excluded and counted in `uncostedStaff`.
- `forecastSales(history: {date, net}[], dates) → per-date average of the same weekday over the last 4 weeks`.
- Export formatters: `payrollRows(...)`, `toCsv(rows, columns)`, plus the Tally and Zoho column layouts as
  constants.

### 2.4 Roster, templates, leave, swaps (H-B) — `modules/hr/roster/**`, `leave/**`, `swaps/**`, `staff/**`

`ShiftView`: `{id, staff:{id, userId, name, roleKey, designation}, date, startAt, endAt, startTime, endTime,
overnight, template:{id,name}|null, station:{id,name}|null, breakMinutes, note, status, minutes}`.

| Method & path | Perm | Notes |
|---|---|---|
| `GET /hr/staff` | hr.roster VIEW | profiles with user name, phone (masked), role, hourly cost (EDIT only), active |
| `POST /hr/staff` · `PATCH /hr/staff/:id` | hr.roster EDIT | `{userId, roleKey, designation?, defaultStationId?, hourlyCost?, maxWeeklyHours?, joinedOn?, whatsappConsent?, active?}`; `STAFF_EXISTS` |
| `GET/POST/PATCH /hr/stations` · `/hr/shift-templates` | hr.roster VIEW/EDIT | CRUD (no hard delete: `active:false`) |
| `GET /hr/roster` | hr.roster VIEW | `?weekStart=YYYY-MM-DD` → `{weekStart, staff:[{…, shifts:ShiftView[], minutes, overHours}], days:[{date, forecastSales, scheduledCost}], labourCostPercent, uncostedStaff, published: boolean, hasDraftChanges: boolean}` |
| `POST /hr/shifts` | hr.roster EDIT | `{staffId, date, templateId? \| startTime+endTime, stationId?, breakMinutes?, note?}` → `ShiftView`; errors `SHIFT_OVERLAP` 409, `ON_LEAVE` 409 (approved leave that day), `OVER_WEEKLY_HOURS` 409 (unless `force: true`, which needs EDIT and is audited) |
| `PATCH /hr/shifts/:id` · `DELETE /hr/shifts/:id` | hr.roster EDIT | a published shift that changes goes back to DRAFT-changed (the staff member is notified on the next publish); delete = `CANCELLED` |
| `POST /hr/roster/copy-week` | hr.roster EDIT | `{fromWeekStart, toWeekStart}` → copies non-cancelled shifts (skips staff now on leave or inactive) → `{created, skipped:[{staffId,date,reason}]}` |
| `POST /hr/roster/publish` | hr.roster EDIT | `{weekStart}` → every DRAFT shift of the week becomes PUBLISHED; per staff, a STAFF_ROSTER WhatsApp (consent + phone) + a Notification → `{published, notified}` |
| `GET /hr/cover` | hr.roster VIEW | `?shiftId=` → `coverCandidates` |
| `GET /hr/leave` | hr.leave VIEW | `?status=&from=&to=` → requests with `balanceAfter` and `clash` |
| `POST /hr/leave/:id/approve` · `/decline` | hr.leave EDIT | approving with shifts on those days cancels them (returned so the UI can offer cover) |
| `GET /hr/leave/balances` | hr.leave VIEW | per staff per type |
| `PATCH /hr/leave/balances/:staffId` | hr.leave EDIT | `{typeKey, adjusted, reason}` |
| `GET /hr/swaps` · `POST /hr/swaps/:id/approve` · `/decline` | hr.roster VIEW/EDIT | approve moves the shift to `toStaffId` (re-checks overlap, leave and hours) |

**Self-service (signed-in staff member with a StaffProfile at the current outlet; H-B):**
- `GET /hr/me` → `{staff, today:{shift, status, clockedInAt, onBreak}, upcoming: ShiftView[] (14 days, published
  only), tipsThisWeek, leaveBalances, pendingLeave, swaps}`.
- `POST /hr/me/leave` `{typeKey, fromDate, toDate, halfDay?, reason?}` → `INSUFFICIENT_BALANCE` (except unpaid
  types), `LEAVE_OVERLAP`.
- `POST /hr/me/leave/:id/cancel` (PENDING only).
- `POST /hr/me/swaps` `{shiftId, toStaffId, note?}`; `POST /hr/me/swaps/:id/accept` · `/decline` (by
  `toStaffId`).
- `GET /hr/me/colleagues` (same outlet, active, for the swap picker).

### 2.5 Attendance, tips, payroll export (H-C) — `modules/hr/attendance/**`, `tips/**`, `payroll/**`

| Method & path | Perm | Notes |
|---|---|---|
| `POST /hr/clock` | signed-in staff (self) **or** device + PIN | `{action: 'IN' \| 'OUT' \| 'BREAK_START' \| 'BREAK_END', pin?}`. With `pin` (POS device context, the same verification and lockout as `pinLogin`), it acts for the staff member who owns that PIN. Valid order: IN → (BREAK_START → BREAK_END)* → OUT; otherwise `CLOCK_SEQUENCE` 409. Matches the nearest roster shift. Returns `{staff, action, at, status, workedMinutes}` |
| `GET /hr/attendance/today` | hr.attendance VIEW | rows per staff rostered today, plus anyone clocked in without a shift: `{staff, shift, firstIn, breakMinutes, status, lateMinutes}` |
| `GET /hr/attendance` | hr.attendance VIEW | `?from=&to=&staffId=` → days with events, worked, overtime, flags (`missingClockOut`, `late`, `absent`, `edited`) |
| `POST /hr/attendance/events` | hr.attendance EDIT | add a manager event `{staffId, type, at, reason}` (e.g. a missing clock-out) |
| `PATCH /hr/attendance/events/:id` | hr.attendance EDIT | `{at, reason}` → voids the old event, inserts a new one (source MANAGER) |
| `POST /hr/attendance/mark-leave` | hr.attendance EDIT | `{staffId, date, typeKey}` → an approved leave request for that day (balance checked) and cancels the shift |
| `GET /hr/tips` | hr.tips VIEW | `?weekStart=` → the computed DRAFT pool (or the LOCKED one) with lines: tips from `Payment.tipAmount` (PAID payments in the week's business dates; cash tips only if `includeCashTips`), service charge from `Order.serviceCharge` of PAID orders, house share, method, lines from worked hours (attendance, not roster) × role points |
| `PUT /hr/tips/:weekStart` | hr.tips EDIT | `{method?, adjustments?: [{staffId, adjustment, note}]}` (DRAFT only) |
| `POST /hr/tips/:weekStart/lock` | hr.tips EDIT | → LOCKED + journal `TIP_PAYOUT` (sourceId pool id): Dr `TIPS_PAYABLE` tips, Dr `SERVICE_CHARGE` service / Cr `PAYROLL_PAYABLE` pool + adjustments, Cr `SERVICE_CHARGE_INCOME` house share (adjustments come from house income: Dr `SERVICE_CHARGE_INCOME` for positive adjustments). `TIP_POOL_LOCKED` if already locked; `DAY_LOCKED` never applies (TIP_PAYOUT is dated the week's last day, so add it to the ledger's lock-exempt list — H-C edits `LOCK_EXEMPT_SOURCES`) |
| `GET /hr/payroll/preview` | hr.payroll VIEW | `?from=&to=&outletIds=` → `{staffCount, hours, overtime, tipsAndService, rows:[…], blockers:[{staffId, date, kind:'MISSING_CLOCK_OUT'}]}` |
| `GET /hr/payroll/export` | hr.payroll EDIT | `?from=&to=&outletIds=&format=xlsx\|tally\|zoho` → attachment; `PAYROLL_BLOCKED` 409 (with the blockers) while blockers exist |

- **Absent alerts and missing clock-outs:** a 5-minute job (runAsSystem).
  - At `start + absentAfterMinutes` with no clock-in: a Notification to managers/HR ("Ravi absent · 4:00 pm
    shift").
  - At `end + 4 h` with no clock-out: a flag (computed in reads; no auto clock-out).
- Tips that already went to a payroll export stay in that export; a later lock only affects later exports.

### 2.6 Frontend (H-D staff/manager screens, H-E staff app + POS clock)

- **Route `/staff`** "Staff & shifts" under People & money (visible with any `hr.*` VIEW; it replaces the
  `my-shifts` placeholder's group position). Tabs per the board, each a public const widget:
  - `RosterTab`, `AttendanceTab`, `LeaveTab`, `ShiftTemplatesTab` (+ stations + staff profiles), `TipsTab`,
    `PayrollExportTab` — all **H-D**;
  - header actions Copy last week · Publish roster · Add shift (H-D).
- **Route `/my-shifts`** (the existing placeholder nav item becomes real; visible to every staff persona with a
  StaffProfile) — **H-E**: the My shifts staff app per MobileStaff (phone-first, also fine on desktop): today,
  upcoming, swaps, tips this week, leave balance, request leave, swap a shift.
- **POS (H-E):** a **Clock in / out** action on the POS screen (and the PIN screen):
  - choose IN / break / OUT, enter the PIN (or the signed-in user acts for themselves);
  - the result toast shows "On time" or "Late 14 min" and worked time.
- **Settings `/settings/hr` (H-D):** HrConfigValue (roles with points and minimum per day, leave types,
  late/absent minutes, overtime limits, tips method and house share, WhatsApp publish).
- Repositories:
  - H-D: `features/hr/data/hr_repository.dart` (staff, stations, templates, roster, shifts, cover, leave, swaps,
    attendance, tips, payroll, config);
  - H-E: `features/hr/data/my_hr_repository.dart` (me endpoints + clock).
- Mocks: `HR_MOCK=true` with the board's data (Meera, Arun, Priya, Daniel, Ravi; week 17–23 Nov; 18.2 %; today's
  attendance; leave requests; the tips split).

---

## 3. Workstreams

### H-A — Data model, permissions, persona, chart additions, config, pure logic, seed (backend)
- Owns:
  - `schema.prisma` + migration `20261205100000_staff_hr`;
  - the permission catalog, the **hr** persona and grants (+ frontend `permission_keys.dart` and the
    `mobile_nav.dart` persona map for `hr`);
  - the tenancy list;
  - the chart additions in `accounting-config` (`ensureChart` default list) and the migration insert for existing
    tenants;
  - `JournalSource.TIP_PAYOUT`;
  - `modules/hr-config/**`;
  - `modules/hr/hr-math.ts` + spec;
  - the seed.
- Seed:
  - HR user Lena (persona hr);
  - StaffProfiles for the board's staff (Meera bartender, Arun captain, Priya manager, Daniel chef, Ravi cashier)
    + Lena (cashier role for cover);
  - stations; templates;
  - a published roster for the current week matching the board's grid;
  - leave balances;
  - three pending leave requests as on the board;
  - idempotent.

### H-B — Roster, staff profiles, templates, leave, swaps, self-service (backend)
- Owns `modules/hr/{staff,roster,leave,swaps,me}/**` + the `HrModule` root (`modules/hr/hr.module.ts`,
  registered in `app.module.ts` after `HrConfigModule`) and the STAFF_ROSTER messaging:
  - add `enqueueStaff(tx, {tenantId, toE164, body})` to `QueueMessagingService`;
  - add the kind's template;
  - keep edits in `// Phase 8 H-B` blocks.
- Exports for H-C: the `StaffService` lookups (`profileForUser(userId, outletId)`, `profilesByOutlet`), `RosterRepository.shiftsBetween(outletId, from, to)` and `LeaveRepository.approvedBetween(...)` — document their signatures.
- Specs: overlap/leave/hours errors (+ force); copy week with skips; publish (messages only with consent);
  labour % with uncosted staff; leave approve cancels shifts and the balance changes; clash; cover ranking; swap
  flow and re-checks; self-service errors.

### H-C — Attendance, clock, tips pool + ledger, payroll export, jobs (backend)
- Owns:
  - `modules/hr/{attendance,tips,payroll}/**` and their modules (imported by `HrModule` — tell H-B their class
    names; or register them in `app.module.ts` yourself after `HrModule`);
  - the `LOCK_EXEMPT_SOURCES` edit in `modules/accounting/ledger.service.ts`;
  - the PIN-verification reuse (call the auth service's PIN check; if it's private, expose a small method in
    `auth.service.ts` in a `// Phase 8 H-C` block).
- Uses H-B's lookups (code against the signatures in this plan and list the import paths).
- Specs:
  - clock sequence rules, PIN with lockout, shift matching across midnight;
  - statuses (late/absent/missing clock-out);
  - manager edits void + insert;
  - overtime daily vs weekly;
  - the tips pool from payments/orders (cash tips toggle) and split rounding exact;
  - lock journal balanced, incl. adjustments;
  - payroll preview/blockers and the three export layouts;
  - the absent job.

### H-D — Staff & shifts screens + settings (frontend)
- Owns:
  - `features/hr/**` except `features/hr/presentation/me/**`, `features/hr/presentation/clock/**` and
    `features/hr/data/my_hr_repository.dart` (H-E);
  - the `/staff` and `/settings/hr` routes + nav entries;
  - the `hr_` ARB keys.
- Screens per the boards:
  - Roster week grid (staff rows × days, shift pills by template colour, hours column, labour cost %, a
    draft/published indicator; Add/Edit shift drawer with staff, date, template or custom times, station, break,
    overtime note, note for staff, delete; Copy last week; Publish with a confirmation of who gets notified);
  - Attendance (today's table + the date-range view with flags; Edit event with a reason; Mark leave; Find cover
    → assign);
  - Leave (requests with balance after and clash, approve/decline, balances with adjust);
  - Shift templates (+ stations + staff profiles management);
  - Tips & service charge (week picker, pool breakdown, split method, lines, adjust, Lock & add to payroll);
  - Payroll export (period, format, outlets, summary, blockers with Fix attendance, Export download — reuse the
    Phase 7 save helper `FilePicker.platform.saveFile`).
- Phone layout: cards instead of the grid (one staff member per card with the week's pills).
- Widget tests for each tab's main flows + an error mapping test.

### H-E — Staff app (My shifts) + POS clock in/out (frontend)
- Owns:
  - `features/hr/presentation/me/**`, `features/hr/presentation/clock/**`, `features/hr/data/my_hr_repository.dart`;
  - the `/my-shifts` route (replaces the placeholder; update the nav item: not a placeholder, permission rule =
    signed in with a staff profile — if nav items can't express that, keep `Perm.salesOrdersTake` and also allow
    `hr.*`, and say so);
  - the POS Clock in/out action (minimal edits in `features/pos/presentation/pos_screen.dart` and the PIN screen);
  - the `hr_me_` ARB keys;
  - `frontend/test/shell/nav_filter_test.dart` updates for the changed nav item.
- Screens per MobileStaff "My shifts & swaps":
  - today's card with clock status;
  - upcoming list with swap badges;
  - tips this week;
  - leave balance;
  - Request leave sheet (type, dates, half day, reason, balance check);
  - Swap a shift sheet (pick shift → colleague → note);
  - incoming swap offers (accept/decline).
- Clock dialog: action buttons by the current state, PIN pad when the device isn't the staff member's own
  session, result toast.
- Widget tests: states from the me fixture, leave validation, swap flow, clock sequence and PIN error.

### Planner (integration & QA)
- Merge order: A → B → C → D → E. Fix the seams (HrModule wiring, messaging, ledger exemption, nav), get CI
  green, write `docs/phase-8/INTEGRATION.md` with the pilot script.

---

## 4. Build order
1. **Wave 1:** H-A alone; merged and green (drift check).
2. **Wave 2 (parallel):** H-B, H-C, H-D, H-E.
3. **Wave 3:** the planner integrates; failures go back to the owners.

## 5. Non-functional requirements
- Attendance is append-only: edits void and insert, with who/why. Never silently change worked time.
- All times are shown in the outlet timezone. Overnight shifts belong to their start date everywhere (roster,
  attendance, payroll).
- Tip splits sum exactly to the pool. Lock journals balance.
- Staff see only their own data in self-service. Hourly cost is visible only with `hr.roster` EDIT.
- Privacy: phones are masked; no salary or bank data is stored (D-1).

## 6. Decisions (taken by the planner)

| # | Decision |
|---|---|
| D-1 | No salary computation and no bank details: the app sends hours, overtime, leave and tips to the payroll software (board rule). `hourlyCost` exists only for the labour-cost estimate. |
| D-2 | Staff are existing users with a per-outlet `StaffProfile`. Clock-in reuses the staff PIN and its lockout. |
| D-3 | Overnight shifts belong to the start date. Shift times are stored as instants. |
| D-4 | Late after 5 min grace; Absent after 15 min with an alert; missing clock-out flagged at end + 4 h; no automatic clock-outs. |
| D-5 | Overtime = the greater of daily overtime (over 9 h a day) and weekly overtime (over 48 h a week), never both. |
| D-6 | Tips pool weekly (Mon–Sun) from actual **worked** hours (attendance), split by hours × role points by default; the house keeps 20 % of the service charge; amounts are exact to the paisa (largest remainder). |
| D-7 | Locking the pool posts Dr tips/service-charge payable → Cr payroll payable (+ house share to service charge income). Paying staff happens in payroll and is recorded there or by the accountant with a manual journal (Dr payroll payable / Cr bank). |
| D-8 | Leave: casual 8, sick 6, earned 12 per calendar year by default; half days allowed; clash = remaining people of that role below the role's minimum for that day; approval cancels that day's shifts. |
| D-9 | Swaps need the colleague's acceptance and then a manager's approval; all rules are re-checked on approval. |
| D-10 | The roster is published per week; staff are notified on WhatsApp (consent) through the Phase 5 outbox, and in the app. Changes after publishing are re-sent on the next publish. |
| D-11 | Labour cost % = scheduled hours × hourly cost ÷ forecast net sales (same weekday average over the last 4 weeks). Staff without a cost are excluded and counted. |
| D-12 | New **hr** persona. Self-service needs only a staff profile at the outlet. |
| D-14 | **Worked time = clocked span minus breaks actually taken** (`workedFromEvents(..., {deductBreaks: true})`). Payroll hours, overtime and the tips split all use worked time. |
| D-13 | Out of scope: salary/statutory payroll (PF, ESI, PT, TDS), biometric or face clock-in (the Pegs & Bottles face-detection door is separate), performance reviews, recruitment, multi-outlet rosters (Multi-outlet phase). |
