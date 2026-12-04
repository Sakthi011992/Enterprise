# H-D report: Staff & shifts screens and HR settings (frontend)

Nothing was compiled or run (no Flutter/Dart toolchain); CI is the first check.

## Built (`frontend/lib/features/hr/`)
- `data/`: `hr_models.dart` (tolerant parsing), `hr_repository.dart` (interface + Http + `HR_MOCK=true`), `mock_hr_repository.dart` (board people, week of `now`, rules: overlap, on-leave, weekly hours + force, locked pool, payroll blockers), `hr_providers.dart`.
- `domain/hr_rules.dart`: week/label/time helpers.
- `presentation/`: `StaffScreen` (`/staff?tab=`, header Copy last week / Publish roster / Add shift), `RosterTab` + `ShiftEditor` (grid with template-coloured pills, hours, labour %, draft/published badge; inline drawer from 1320 px, bottom sheet below; cards on phones), `AttendanceTab`, `LeaveTab` (+ balances, + swaps approval), `ShiftTemplatesTab` (templates, stations, staff profiles), `TipsTab`, `PayrollExportTab`, `HrSettingsScreen` (`/settings/hr`), `hr_l10n.dart` error mapping.
- ARB: ~300 `hr_` keys appended to en/ta/hi (ta/hi `x-untranslated`); no generated files touched.
- Tests: `frontend/test/hr/` (rules, models, roster, staff screen, tabs incl. error mapping).

## Files outside `features/hr/`
- `frontend/lib/core/router/app_router.dart` (imports + `/staff`, `/settings/hr`)
- `frontend/lib/core/shell/nav_registry.dart` (`staff` after accounting, any `hr.*` VIEW; `hr-settings`, `hr.roster`)
- `frontend/lib/l10n/app_{en,ta,hi}.arb`
- `frontend/test/shell/nav_filter_test.dart` (admin matrix, hr footer tabs now `staff, accounting, users, personas`, staff and hr-settings tests)

## Planner message (H-B/H-C shapes)
Applied: `{data:[...]}` lists (repository accepts bare arrays too), leave `cover:{candidates}` parsed, numeric `overHours`, `PIN_AMBIGUOUS`, `TIP_POOL_EMPTY`, `ADJUSTMENT_TOO_LOW` mapped, only `OVER_WEEKLY_HOURS` offers "Save anyway". Balance adjust sends the new total. Not used: publish `skippedWhatsapp`, swap approve `force`, tips `warnings.missingClockOuts`.

## Unsure / assumptions
- Attendance and balances row shapes were guessed (tolerant parsing); check against real responses.
- Find cover "Assign" creates a shift for the candidate via `POST /hr/shifts` (no dedicated endpoint); the absent person's shift is left (Mark leave cancels it).
- Instants are shown in device-local time, not the outlet timezone.
- Mock hours are computed from shifts (Meera 42 h), not the board's 46.
- Payroll outlet select lists the session's outlets (single outlet sent as `outletIds`).
- Widget-test finders (dropdown taps, exact text) are the likely CI failures.
