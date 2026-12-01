# R-E report: reservations frontend, floor labels, public booking page

Branch `phase6/r-e`. No flutter/dart toolchain was available, so nothing here was compiled, analysed or run. CI
(`flutter gen-l10n`, `analyze`, `test`, `build web`) is the first real check.

## Files changed

Everything new is under `frontend/lib/features/reservations/` and `frontend/test/reservations/`.

- `data/reservation_models.dart`: `Reservation` (2.5 `ReservationView`), `Availability`/`AvailabilitySlot`, `ReservationDraft`, `DepositInput`, `OrderReservationDeposit`, `ReservationConfig` + `OpeningHours` (2.2 with the contract defaults), status/deposit/method constants, `ReservationRealtimeEvents.updated`.
- `data/reservations_repository.dart`: abstract `ReservationsRepository` (list, availability, create, update, confirm, seat, complete, cancel, noShow, recordDeposit, remind, config, saveConfig, areas, tables, `depositForOrder`), `HttpReservationsRepository`, provider. `--dart-define=RESERVATIONS_MOCK=true` selects the mock. Areas and tables come from the existing `FloorRepository`.
- `data/mock_reservations_repository.dart`: stateful mock with the board's three bookings (20:00 Birthday · Kavya 12 on R7+R8, Rs 5,000 paid, Seated; 21:30 Arjun N 6 on R9, Rs 1,000 paid, Confirmed; 22:00 Match night group 8 Indoor, no deposit, no table, Unconfirmed), a small `fitTables`-like availability, records `log`, `lastCreate`, `lastUpdate`, `lastCancelDeposit`, `lastNoShowDeposit`, `lastSavedConfig`, and `failNext` / `failNextSave`.
- `data/public_booking_repository.dart`: models + abstract/Http/Mock for the four public endpoints (`kPublicBookingMock`, same define).
- `data/reservation_providers.dart`: `reservationsProvider(date)`, `todayReservationsProvider`, `unconfirmedTodayCountProvider` (for R-D's badge), `reservationAvailabilityProvider`, config/areas/tables providers, `reservationsLiveProvider` (refresh on `reservation.updated`, 10 s poll while the socket is down, 1 min refresh).
- `domain/reservation_rules.dart`: actions per status, form validation, date key, floor helpers (`upcomingReservationForTable`, `seatableReservationForTable`, `reservationTableLabel`).
- `presentation/reservations_tab.dart`: **`ReservationsTab`** (public, `const ReservationsTab()`), day picker with prev/next/today, list (table rows from 760 px of list width, cards below), actions, side panel from 1000 px (full-screen form under 720 px).
- `presentation/reservation_panel.dart`: new/edit panel + `ReservationFormScreen` (phones). `presentation/reservation_dialogs.dart`: cancel / no-show dialog with the deposit decision. `presentation/slot_grid.dart`: shared slot chips (full slots struck out). `presentation/reservation_l10n.dart`: error-code and label mapping. `presentation/reservations_page.dart`: `/reservations`. `presentation/reservation_settings_screen.dart`: `/settings/reservations`.
- `presentation/public/`: `public_booking_screen.dart` (`/book/:outletCode`), `public_booking_status_screen.dart` (`/book/s/:publicToken`), `public_booking_controllers.dart`, `public_booking_widgets.dart` (frame; re-exports `PublicCard`, `PublicNotice`, `publicText` from the Phase 5 public widgets, read-only reuse).
- Tests (`frontend/test/reservations/`): rules, models + error mapping, tab (states, actions, dialogs, view-only, phone layout), panel (slots, suggested tables, join, deposit, consent, conflict, edit diff), settings, public booking (slot grid, validation, deposit note, 409, off, too far / too large, load failure) and status (cancel, not found), router exemption.

## Files edited outside `features/reservations/`

- `frontend/lib/core/router/app_router.dart`: one import block (4 lines), `isBookingPublicPath()`, one redirect line, a public route block (`/book/s/:publicToken`, `/book/:outletCode`) right after the Phase 5 queue public routes, and a shell block (`/reservations`, `/settings/reservations`) right after `/settings/queue`.
- `frontend/lib/core/shell/nav_registry.dart`: nav entry `reservation-settings` ("Reservation settings", Settings group, `admin.settings`).
- `frontend/lib/features/floor/presentation/floor_plan_screen.dart` (small diff): a RESERVED tile shows "21:30 · Arjun · 6" from today's bookings (the detail line, ellipsised); the table panel shows the booking label and a **Seat reservation** button (`POST /reservations/:id/seat`) when a booking is assigned to that table and starts within the next hour (or has started). Gated by `reservations` VIEW for the label and EDIT for the button. After seating it refreshes tables and bookings. Realtime refresh comes from `reservationsLiveProvider`.
- `frontend/lib/l10n/app_en.arb`, `app_ta.arb`, `app_hi.arb`: one contiguous block at the end, 232 `res_*` keys (ta/hi are English copies with `x-untranslated`). The generated `app_localizations*.dart` were **not** touched; they are stale until `flutter gen-l10n` runs (CI does it; the planner should commit the regenerated files after merging).

## Decisions and deviations

- **`/reservations`** is a shell route that renders `ReservationsPage` (a header plus `ReservationsTab`). It has no nav entry, so it is not permission-guarded by the router; the tab itself shows "You can't see reservations" without `reservations` VIEW. The planner may redirect it to `/customers` (Reservations tab) once R-D's screen exists.
- **Booking time zone:** dates and times use the device's local zone as the outlet business day (`?date=YYYY-MM-DD` is the local date of the day picker). `startAt` is sent as UTC ISO. If the outlet zone can differ from the device zone, this needs the outlet tz.
- **New/edit panel:** the suggested tables are preselected until the host touches the tables, then the host's choice wins; an empty selection sends no `tableIds` (the booking is flagged "Needs tables"). A deposit section shows when `depositRequired > 0` (and the booking has no paid deposit): switch "Deposit received now" (on by default), amount prefilled, method chips (CASH default), reference. A deposit on an existing booking is recorded with `POST /reservations/:id/deposit` after the PATCH. Consent starts ticked and needs a number (when editing, a booking that already has a phone is fine). Occasion (40) and notes (200) are silently truncated on send rather than blocked.
- **Edit:** the PATCH carries only changed fields. The phone is only sent when typed (the API returns it masked). The booking's own slot stays selectable even though its own table makes it look full.
- **Cancel / no-show dialog:** when a deposit is PAID the host picks refund or keep (cancel defaults to REFUNDED, no-show to FORFEITED, as in 2.5). Cancel also takes an optional reason.
- **Actions per state:** UNCONFIRMED: Confirm, Send reminder, Edit, Cancel. CONFIRMED: Seat, Send reminder, Edit, Cancel, plus No-show once the time has passed or `holdOver`. SEATED: Complete, Edit (the board shows Edit only; Complete is an addition for the `complete` endpoint). Reminder needs a phone and WhatsApp consent.
- **Public page:** one centred 640 px column (not the board's two-column desktop layout; the venue photo/events aside is replaced by a "Good to know" card with the group-size note, since those are not API data). The date is a date picker limited to `maxDaysAhead`; party is a select 1..`maxPartyOnline`. The button says "Request booking" and the deposit note reads "A deposit of Rs X is payable at the venue. It is taken off your bill." The board's "Table kept for 15 min" text is generic ("a short while") because the public API does not return `holdMinutes`. WhatsApp consent is required and always sent as `true`. A 409 `SLOT_UNAVAILABLE` clears the chosen time, shows a warning and reloads the slots. `ONLINE_BOOKING_OFF` is handled both as `onlineBooking: false` in the body and as a 403 on GET or POST.
- **Status page** polls every 15 s while the booking is UNCONFIRMED or CONFIRMED, then stops. Cancel asks first (localised dialog).
- Timeline/day view: skipped (optional in the brief).
- Settings validation ranges (client side): duration 30-360, hold 0-240, auto no-show 0 or >= hold (max 480), reserve-before 0-240, protect 0-480, last-booking 0-360, max party 1-50, days ahead 1-365, deposit from party 0-50, per person 0-100000, reminder 0-72, free cancel 0-72, each open day needs open != close. The server's class-validator ranges may differ slightly; server errors show as the form error.

## Assumptions about the backend (R-C please check)

- `GET /public/reservations/booking/:publicToken` and `.../cancel` body is not in 2.5. The page reads `{outletName, guestName, partySize, startAt, status, area: {name} | areaName, depositRequired, freeCancelHoursBefore}` and tolerates missing keys. Please return at least `outletName`, `status`, `startAt`, `partySize`.
- `TABLE_CONFLICT` / `TABLE_OCCUPIED` details: the table ids are read from `details.tableIds` (list), `details.tables` or `details.tableId`. If R-C uses another key, the message falls back to the generic text without names.
- Online-booking limit error code is not named in 2.5 ("max 2 active online bookings per phone"). The page maps `TOO_MANY_BOOKINGS` and `BOOKING_LIMIT` to a friendly text; any other code shows the server message.
- `GET /reservations?date=` must be allowed for `reservations` VIEW (the floor plan calls it for every user with VIEW).
- `POST /reservations/:id/seat` with an empty body `{}` seats the assigned tables.
- Availability `depositRequired` may be a number or a money string.

## Requests

- Planner: run `flutter gen-l10n` and commit the regenerated `app_localizations*.dart` after merging.
- Planner: the three ARB files will conflict textually at the end with R-D's `crm_` block; keep both blocks.
- R-D: embed `const ReservationsTab()`. The nav badge can use `unconfirmedTodayCountProvider` (watch `reservationsLiveProvider` once so the data stays live). `ReservationsRepository.depositForOrder(orderId)` exists if the payment dialog wants it (the contract is `GET /orders/:id/reservation-deposit`).
- Router/R-D: both of us add lines to `app_router.dart`; mine are in two comment-headed blocks ("Phase 6 (R-E)" / "Table booking (Phase 6, R-E)").

## Untested / unsure

- Everything: no compile, analyze or test run was possible. Likeliest CI failures: generated `AppLocalizations` shape (plural messages `res_summary_*`, `res_pub_party_option`, `res_pub_fix_things`, `res_pub_free_cancel`; I kept one plural per message), `NumberFormat.decimalPattern('en_IN')` grouping in `rupees()`, layout overflow in the wide row and 400 px tests, dropdown interaction in `_pickParty`, `ref.listen` for the deposit prefill, finder counts (`find.text('R9')`, `findsWidgets`).
- There is no widget test for the floor plan change (the screen needs several unrelated providers); the pure helpers are covered in `reservation_rules_test.dart`.
- The mock's availability is simplified (smallest free table that fits, 120-minute bookings, slots 18:00 to 23:30).
- Real-device behaviour of the date and time pickers, the Tamil/Hindi font fallback and the public page on a phone is untested.
