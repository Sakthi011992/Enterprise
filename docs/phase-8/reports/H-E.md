# H-E report: staff app (My shifts) and POS clock in/out

Branch `phase8/h-e`. Nothing is pushed. Not compiled or run: no Flutter or Dart toolchain here, so CI (`gen-l10n`, `analyze`, `test`, `build web`) is the first real check. I desk-checked `prefer_const_constructors`, unused imports and finder text by hand.

## Built
All under `frontend/lib/features/hr/` (my paths only):
- `data/my_hr_repository.dart`: models, `MyHrRepository` (interface, Http, Mock) and providers in this one file (so I did not create files in H-D's `data/`). Endpoints: `GET /hr/me`, `GET /hr/me/colleagues`, `POST /hr/me/leave`, `POST /hr/me/leave/:id/cancel`, `POST /hr/me/swaps`, `.../accept`, `.../decline`, `POST /hr/clock`. Mock via `--dart-define=HR_MOCK=true` (`myHrMockEnabled`, distinct from any H-D flag) with Meera's board data, Arun's incoming swap offer, and PINs 1357/2468/3579/4680/5791 (Meera, Arun, Priya, Daniel, Ravi). Mock enforces the clock sequence, PIN errors (attempts left) and lockout after 5 wrong PINs.
- `presentation/me/`: `MyShiftsScreen` (greeting, dark today card with clock status line, Clock in / out button, incoming swap offers with Accept/Decline, next 7 days with Off days and swap badges "Swap requested" / "Swap accepted · manager to approve", tips this week, leave balance per type with pending requests and Cancel, Request leave and Swap a shift buttons); `RequestLeaveSheet` (type, from/to typed `YYYY-MM-DD` plus a date picker, half day, reason, live balance line "This request: N days · M left", client check, INSUFFICIENT_BALANCE and LEAVE_OVERLAP mapped); `SwapShiftSheet` (shift chips, colleague select, note; shifts with an open swap are not offered); `my_hr_rules.dart` (pure rules); `hr_me_l10n.dart` (`context.hrMeL10n`, error and toast text).
- `presentation/clock/clock_dialog.dart`: `showClockDialog`. "For me" (only when `GET /hr/me` works) shows actions by state (not in: Clock in; working: Start break, Clock out; on break: End break). "Someone else (PIN)" shows the four actions as chips plus the kit PIN pad (4 digits); the server picks the person. CLOCK_SEQUENCE shows a banner, PIN_INVALID shows attempts left under the pad, PIN_LOCKED disables the pad and shows minutes left. Result toast: "Arun clocked in · Late 14 min", "... · On time", "Meera clocked out · Worked 6 h 43 m", break lines.
- 108 `hr_me_*` ARB keys appended as one block at the end of `app_en/ta/hi.arb` (ta/hi English copies marked `x-untranslated`).

Outside my paths (all minimal):
- `core/router/app_router.dart`: `/my-shifts` builds `MyShiftsScreen`; one import added, the now-unused `placeholder_screen.dart` import removed (the file itself is left in place).
- `core/shell/nav_registry.dart`: `my-shifts` is no longer `placeholder: true`.
- `features/pos/presentation/pos_screen.dart`: an icon button (`pos-clock`, tooltip "Clock in / out") in the Start an order header, next to Cash in / out; two imports.
- `test/shell/nav_filter_test.dart`: one new test for the nav item.
- `l10n/app_en.arb`, `app_ta.arb`, `app_hi.arb`.

Tests (`frontend/test/hr/`): `my_hr_rules_test.dart` (clock phases, leave validation, formatting, error mapping, lockout minutes, toasts, JSON parsing), `my_shifts_screen_test.dart` (board states, swap badge, Off days, tips, balance, no-profile and server-error states, desktop width, accept/decline offers, leave validation and server error mapping, request then cancel, swap flow and refusal), `clock_dialog_test.dart` (actions by state, self flow without PIN, break/out/in cycle, Late 14 min by PIN, On time, no action picked, CLOCK_SEQUENCE, wrong PIN, lockout, no-profile PIN-only mode).

## Decisions and deviations
- **Nav permission:** the nav model cannot say "has a staff profile", so `my-shifts` keeps `Perm.salesOrdersTake` (VIEW). I did NOT add `hr.*` as `alsoPermissions`: that would put My shifts into the hr persona's footer fill (`mobileTabs`) and break H-A's `hr` footer test. Consequence: Lena (hr persona, no sales keys) does not see My shifts in the nav even though she has a cashier profile. A user without a profile who opens `/my-shifts` sees "No staff profile" (any 404/403 or `STAFF_NOT_FOUND`/`NO_STAFF_PROFILE` from `GET /hr/me`).
- **PIN screen:** not changed. `/pin` is the pre-login staff picker, and clocking needs either a session or a PIN on the POS; there was no natural spot. The POS header action covers both cases (the dialog works for a signed-in cashier acting for a colleague).
- Because `my-shifts` is no longer a placeholder, `mobileTabs` can now fill a free footer slot with it for personas with fewer than four listed pages. No existing test hits that.
- Dates in the leave sheet are typed `YYYY-MM-DD` (calendar icon opens a date picker); this keeps the sheet testable.
- The mock's board dates are 2026 (today Fri 20 Nov, Sat Late, Sun Evening with swap, Mon off), as the weekdays in the board are 2025's.

## Wire shapes I assumed (H-B / H-C please confirm)
- `GET /hr/me`: `staff{id,userId,name,roleKey}`, `today{shift, status, clockedInAt, onBreak}` where `status` may be a word or `{status, lateMinutes}` (also reads a top-level `lateMinutes`); `upcoming[]` ShiftView; `tipsThisWeek` string or number; `leaveBalances[]` `{typeKey, name?, available? or entitled+adjusted, paid?}`; `pendingLeave[]` `{id,typeKey,fromDate,toDate,days}`; `swaps[]` `{id,shiftId,fromStaffId,toStaffId,status,note?}` with optional embedded `shift`, `from.name`/`fromName`, `to.name`/`toName`. Incoming offers are the swaps with `toStaffId == staff.id` and status OFFERED, so the incoming offer needs the embedded `shift` and the sender's name to read well.
- `GET /hr/me/colleagues`: array (or `{items}`) of `{id (StaffProfile id), name, roleKey}`; `toStaffId` in the swap request is that id.
- `POST /hr/clock` answer: `{staff{name}, action, at, status, workedMinutes}` plus `lateMinutes` (top level or inside `status`). "Late N min" needs `status: 'LATE'` and `lateMinutes > 0`; "On time" is anything else. For OUT, `workedMinutes` must be the break-deducted time (D-14) to show "6 h 43 m".
- Error codes read: INSUFFICIENT_BALANCE, LEAVE_OVERLAP, CLOCK_SEQUENCE, PIN_INVALID (`details.attemptsLeft`), PIN_LOCKED (`details.lockedUntil`), same details as `pinLogin`. Other codes show the server message.

## Requests
- Planner: run `flutter gen-l10n` and expect an ARB merge with H-D's `hr_` block at the end of each ARB file (both append; keep both blocks, mind the comma before the first new key).
- Planner: if Lena should see My shifts, add a "has staff profile" rule to the nav (or `alsoPermissions` plus an hr footer test update).

## Unsure
- Finders on kit widgets (dropdown item taps, the `Try again` label, FieldFrame error text) and toast persistence after `pumpAndSettle` are assumptions from other tests.
- The lockout test relies on the real clock (`lockedUntil = now + 15 min`) giving "15 min".
- No POS-level widget test for the new `pos-clock` button (the full POS screen needs heavy fixtures); the dialog is covered on its own.
