# Phase 8 — integration notes and pilot test script

Plan: `docs/phase-8/PLAN.md`. Workstream reports: `docs/phase-8/reports/H-A..E.md`. Built by five Sonnet agents
(H-A…H-E) and integrated by the planner.

Final CI on PR #13: backend 116 suites / 1,527 tests, Flutter 855 tests, web build OK. Nobody has run it end to
end on devices yet; the pilot script below is that run.

## What landed

| Area | Backend | Frontend |
|---|---|---|
| Data model | `staff_profiles`, `stations`, `shift_templates`, `shifts`, `attendance_events`, `leave_requests`, `leave_balances`, `shift_swaps`, `tip_pools`, `tip_pool_lines`, `hr_configs`; `JournalSource.TIP_PAYOUT`; `QueueMessageKind.STAFF_ROSTER`; ledger accounts 2070 Payroll payable and 4970 Service charge income (migration `20261205100000_staff_hr`) | — |
| Permissions | `hr.roster/attendance/leave/tips/payroll`; new **hr** persona; accountant gets tips VIEW and payroll EDIT | nav: Staff & shifts, My shifts, HR settings; hr phone footer |
| Config | `GET/PUT /hr/config` (roles with tip points and minimum per day, leave types, late/absent minutes, overtime limits, tips method and house share, WhatsApp publish) | `/settings/hr` |
| Pure logic | `hr-math.ts`: shift instants across midnight/DST, worked time (D-14 breaks deducted), statuses, overtime (daily vs weekly), leave days and balances, clash, cover ranking, exact tips split, labour cost %, forecast, export layouts | — |
| Roster (H-B) | staff profiles, stations, templates; week roster with labour %; create/edit/cancel with overlap / on-leave / weekly-hours checks (only the hours check can be forced, audited); copy week; publish (WhatsApp + in-app); cover; leave approve/decline (cancels shifts), balances; swaps; `/hr/me/**` self-service | `/staff` tabs: Roster (week grid, drawer, phone cards), Leave (requests, balances, swap approvals), Shift templates (+ stations, staff) |
| Attendance, tips, payroll (H-C) | `POST /hr/clock` (self or POS PIN with lockout); today/range views; manager add/edit (void + insert, audited); mark leave; 5-minute absent alerts; weekly tips pool from payment tips + service charge, split, adjust, lock → TIP_PAYOUT journal (lock-exempt); payroll preview, blockers, export (.xlsx / Tally CSV / Zoho CSV) | Attendance tab (today, range, edit with reason, mark leave, find cover → assign), Tips tab, Payroll export tab |
| Staff app (H-E) | — | `/my-shifts`: today with clock status, upcoming with swap badges, tips this week, leave balance, request leave, swap a shift, incoming offers; POS **Clock in/out** (self or PIN for a colleague) |

## Integration decisions and fixes made by the planner

- **Worked time deducts breaks taken (D-14).** Payroll hours, overtime and the tips split all use worked time; the
  plan's example was corrected to 6 h 43 m.
- **Shared PINs.** Staff PINs are hashed and not unique, so matching a PIN against all staff could clock in the
  wrong person. Two matches now give `PIN_AMBIGUOUS` with the candidates, the till asks "pick your name", and the
  retry carries `staffId`. Spec plus widget test.
- **Plan arithmetic.** The tips example was off by ₹2,500 (the correct pool is ₹41,232). The code was right; the
  plan and four specs that copied the plan were corrected.
- **Toasts replace each other** (UI kit, app-wide). Two actions in a row used to queue messages for up to 4 s each,
  so the second result showed late. Now a new toast replaces the one on screen.
- **Response shapes.** The staff app's and the HR screens' expected shapes were sent to the backend agents while
  they were still building (`/hr/me` status object and swaps, colleagues, clock result, PIN errors, `{data}` list
  wrappers).
- **Type fixes:**
  - a missing `STAFF_ROSTER` template entry;
  - six `Promise.resolve([])` fallbacks typed;
  - the exceljs Buffer typing in a spec;
  - a missing `AccessLevel` import in a test.
- **Test fixes:**
  - a dialog test host that never opened the dialog (`results?.add(await …)` skips the await when `results` is
    null);
  - a wrong copy count;
  - tips money format aligned with the app helper (no ".00").
- **Merging:** the ARB files were merged as JSON (`hr_*` + `hr_me_*`, no clashing keys).

## Decisions taken during the build (on top of PLAN section 6)

- Only `OVER_WEEKLY_HOURS` can be forced (audited `hr.shift.force`). `ON_LEAVE` and `SHIFT_OVERLAP` can't.
- A changed published shift goes back to draft and disappears from the staff app until the next publish. An
  approved swap keeps the shift published so both people see it.
- Approving leave doesn't block on balance or clash (the manager sees both). A half day doesn't cancel the shift.
- `PATCH /hr/leave/balances/:staffId` sets the total adjustment, not an increment.
- **Tips lock refusals:**
  - `TIP_POOL_UNALLOCATED` when nobody has worked hours;
  - `TIP_POOL_EMPTY` when there are no tips and no service charge;
  - `ADJUSTMENT_TOO_LOW` when an adjustment would make a payout negative.
  Missing clock-outs in the week are warnings, not blockers. Payroll export is blocked by them.
- A locked pool counts in the payroll period containing its Sunday. There is no export-tracking table, so
  re-running a period after a late lock includes it.
- Payroll's generic export is a real `.xlsx` (exceljs was already a dependency). The Tally and Zoho layouts are
  best-effort column sets, kept as constants in `hr-math.ts`; check them with your payroll vendor.
- My shifts stays visible to roles with `sales.orders.take` (the nav can't express "has a staff profile"); others
  open it from the URL. The hr persona (Lena) doesn't see My shifts in the nav.
- Cover "Assign" creates a shift for the candidate. The absent person's shift stays until Mark leave cancels it.

## Before running

```bash
cd backend && npx prisma migrate deploy && npx prisma generate && npm run seed
```

The seed adds:
- HR config, 4 stations, the Evening and Late templates;
- staff profiles for the board's staff + Lena;
- a published roster for the current week;
- leave balances and three pending leave requests.

Logins (MAIN outlet, password / PIN):

| User | Persona | Password | PIN |
|---|---|---|---|
| `lena` | hr | `Hr@12345` | 6802 |
| `meera` | bartender | `Bartender@123` | 1357 |
| `arun` | captain | `Captain@123` | 2468 |
| `priya` | manager | `Manager@123` | 3579 |
| `daniel` | chef | `Chef@123` | 4680 |
| `ravi` | cashier | `Cashier@123` | 5791 |

Daniel has no WhatsApp consent, so publishing shows one person who gets the roster in the app only.

## Pilot test script

The exit test from PLAN.md, with the WhatsApp driver on `log`:

1. Lena → Staff & shifts → Shift templates: check the templates, stations and staff profiles. Set hourly costs.
   HR settings: role points and the minimum per day (bartender 2).
2. Roster:
   - Copy last week, then edit Meera's Fri to Late · Main bar, 30 min break.
   - A shift for someone on approved leave → refused; an overlapping shift → refused; over 48 h → "Save anyway".
   - Hours and labour % update.
   - Publish: the confirm lists who gets WhatsApp; the log driver records the messages; Meera's My shifts shows
     the week.
3. POS → Clock in/out:
   - Meera clocks in with her PIN → "On time"; Arun after the grace → "Late N min".
   - Someone rostered who doesn't clock in → an absence alert 15 min after their start.
   - Find cover for them → Lena → Assign.
   - Two staff sharing a PIN → "pick your name".
4. Meera takes a 30 min break and clocks out. Worked time = time on site − break.
5. Leave: Meera asks for Sun off → the manager sees the clash ("1 bartender left"), approves anyway, and her
   balance drops by 1. Approving leave on a rostered day cancels that shift and offers cover.
6. Swap: Meera offers a shift to Arun → Arun accepts in his app → the manager approves → the roster updates.
7. Tips: open this week → pool = tips + service charge − 20 % house share; split by hours × points; adjust a line
   +₹100 with a reason; Lock & add to payroll → a balanced TIP_PAYOUT journal in Accounting → Ledger.
8. Payroll export for the month: blocked while clock-outs are missing → fix them in Attendance (with a reason) →
   download .xlsx, then the Tally and Zoho CSVs; check the columns with your payroll vendor.
9. Meera's phone: My shifts shows today, the next shifts, tips this week and her leave balance; request leave and a
   swap from there.

## Known gaps

- Shift overlap and hours checks run outside the write transaction, so a concurrent double-create can slip
  through.
- Manager-added attendance events aren't checked against the clock sequence; worked time ignores stray events.
- `deviceId` isn't recorded on clock events (the JWT carries no device id).
- Mark-leave in attendance duplicates the leave balance rule from the leave service (same behaviour, two places).
- Times in the HR screens show in the device's local time, not the outlet timezone. Fine while the device and the
  outlet share a timezone.
- Tally and Zoho payroll layouts are unverified against the vendors' current templates.
- No statutory payroll, biometric clock-in, performance reviews or multi-outlet rosters (PLAN D-13).
- Tamil and Hindi strings are English copies.
