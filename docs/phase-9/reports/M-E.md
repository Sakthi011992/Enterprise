# M-E report: Flutter multi-outlet screens

Branch `phase9/m-e`. No Flutter toolchain was available: nothing was compiled or run, CI is the first compiler.

## What was built

- **Outlets admin** (`/settings/outlets`, extended): card per outlet with kind, ownership, GSTIN, counts and franchise terms; edit dialog; new-outlet wizard (details, type, franchise terms only for franchise, copy setup from an outlet with the ten parts, review). The create toast reads "Copied: Floor: 3 areas, 24 tables, ..." using the `areas` key.
- **Menu > Outlet prices** (`/menu/outlet-prices`): matrix (products, variants, combos x outlets) at 1000 px and wider, outlet pick + cards below. Inline cell edit, listed toggle, 86 badge, pending bar with Save/Discard (one PUT), bulk adjust dialog (percent/clear, rounding, dry-run preview, apply). Without `menu.central` only the current outlet is loaded.
- **Outlet picker**: "All outlets (head office)" card when an outlet is HO-capable; optional live line per outlet.
- **Header switcher**: `OutletSwitcher` with "All outlets" (needs `ho.view`) leading to `/ho`.
- **Head office** (`/ho`): period and outlet filters, KPI tiles, comparison table (>= 1000 px) or cards, sales by hour, top products, day close, alerts, cross-outlet approvals (approve/decline), xlsx export.
- **Dashboard**: outlet chips and an inline "All outlets" panel.

Routes added (block marked `// phase 9 M-E` in `app_router.dart`): `/ho`, `/menu/outlet-prices`. Nav item `ho` (Perm.hoView) in `nav_registry.dart`.

## Files

- `lib/features/outlets/{data,presentation}/**`, `lib/features/ho/{data,presentation}/**`, `lib/features/menu/data/outlet_prices_*`, `mock_outlet_prices_repository.dart`, `lib/features/menu/presentation/outlet_prices_screen.dart`, `outlet_prices_adjust_dialog.dart`, `lib/core/shell/outlet_switcher.dart`.
- Modified: `core/auth/session.dart`, `session_controller.dart` (`headOfficeProvider`), `core/router/app_router.dart`, `core/shell/{app_shell,nav_registry}.dart`, `features/auth/presentation/outlet_picker_screen.dart`, `features/reports/presentation/dashboard_screen.dart`, `features/products/presentation/products_screen.dart` (Outlet prices button), `l10n/app_{en,ta,hi}.arb` (`mo_*` keys; ta/hi are untranslated English copies), `test/shell/nav_filter_test.dart`.
- Tests: `test/mo/*` (wizard, matrix, HO screen, picker/switcher/dashboard, models). Mock mode: `--dart-define=MO_MOCK=true`.

## Deviations

- Head office is a client-side view flag (`headOfficeProvider`), not a session; `/ho` sends `outletIds` to `/ho/*`.
- Nav label "Head office" is an English const string (nav registry is not ARB).
- Picker live lines come only from an optional `live` field on session outlets (calling `/ho/outlets` before a session would 401 and expire it).
- The HO card uses `hoView` when sent, else falls back to the admin/accountant persona.
- Matrix filtering (search, category) is client-side; the "Outlet prices" button shows only with more than one outlet; the dashboard "All" panel is inline.
- Franchise outlets are not excluded from HO totals (M-D includes them if the user has access); the UI passes the outlet filter as chosen.
- Several backend 400 codes (dates, percent, change, state code) map to one generic "check your input" message.

## Requests

- Backend (login/choice and session outlets): add `hoView` and `live` `{ dayStatus, occupiedTables, openOrders }` per outlet, and make `hoView` false for franchise outlets so they do not show the HO card.
- Bulk: no `categoryIds` means every product; the UI always sends explicit category ids.
- `franchise` is null for callers without outlets.manage/franchise.manage VIEW; models tolerate it.

## Risk

Never compiled. Likely CI issues: widget-test finders, ARB placeholder types, unused-import warnings (non-fatal).
