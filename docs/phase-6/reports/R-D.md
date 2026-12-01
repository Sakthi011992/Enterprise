# R-D report: CRM frontend, POS customer chip, payment extras

Branch `phase6/r-d`. No flutter/dart toolchain was available, so nothing was compiled, analysed or run. CI (`flutter gen-l10n`, `analyze`, `test`, `build web`) is the first real check.

## What was built

All new code is under `frontend/lib/features/crm/` and `frontend/test/crm/`.

- `data/crm_models.dart`: `CrmCustomer` (2.4 `CustomerView`), detail, ledger, page, query (value equality, keys a provider), input body, import result, `CrmConfig` (2.2 `CrmConfigValue`), `OrderLoyalty`, `ReservationDeposit`.
- `data/crm_repository.dart`: abstract `CrmRepository`, `HttpCrmRepository`, `crmRepositoryProvider`. `--dart-define=CRM_MOCK=true` selects the mock. It also holds the two order GETs (`orderLoyalty`, `reservationDeposit`), `setOrderCustomer` (PUT /orders/:id/customer) and `unconfirmedToday` (GET /reservations?date=<today>&status=UNCONFIRMED, count only), so there is no dependency on R-E.
- `data/mock_crm_repository.dart`: Vikram S (Gold, 4,820 pts), Anita P (Silver, 1,240, birthday 22 Nov, last visit 2 Nov), Rahul S (Member, 320), an erased profile. Filters, search, CUSTOMER_EXISTS, adjust (negative refused), erase, CSV import (bad mobile becomes a row error), config, order customer. Records `log`, `lastCreate`, `lastUpdate`, `lastAdjust`, `lastQuery`, `lastOrderCustomer`; `failNext` throws once.
- `data/crm_providers.dart`: customers (family by query), detail, ledger, config, `orderLoyaltyProvider`, `reservationDepositProvider`, nav badge count, `crmLiveProvider` (refresh on `reservation.updated`, 30 s poll while the socket is down).
- `domain/crm_rules.dart`: form validation, birthday `DD-MM` <-> `YYYY-MM-DD` (year 2000 when unknown), adjust validation, erase word, `redeemCap`, `pointsValue`, tier validation, short dates. `domain/pay_extras.dart`: `resolvePayExtras` (points then deposit, both capped by the share's due).
- `presentation/customers_screen.dart` (`/customers`): tabs Customers | Reservations | Loyalty tiers, each shown only with its permission (`crm.customers` VIEW for Customers and Loyalty tiers, `reservations` VIEW for Reservations). Events & tickets, Marketing campaigns, Feedback and House accounts are not rendered. `?tab=customers|reservations|tiers` and the `initialTab` constructor argument choose the first tab.
- `presentation/customers_tab.dart`: search (250 ms debounce), tier and segment filters (Birthday this week, Not visited N days from the config), paged list, edit drawer at 1000 px and wider (full page below), Import and New customer buttons.
- `presentation/customer_form.dart`: name, mobile (empty keeps the saved one; the API never returns it), email, birthday, tier and points read-only, preferences, consent toggles, Visit history, Adjust points, Erase data. A PATCH sends only changed fields.
- `presentation/customer_dialogs.dart`: adjust points (reason 3 to 120, refuses a negative balance), erase (type ERASE), CSV import (file picker plus paste box, result summary with row errors).
- `presentation/customer_detail_screen.dart` (`/customers/:id`): stats, contact, recent visits, upcoming bookings, points ledger, actions.
- `presentation/loyalty_tiers_tab.dart`: every field of `CrmConfigValue.loyalty` plus `segments.lapsedDays`, tier editor (add, remove, rename, spend, multiplier). Client checks mirror the server (first tier 0, strictly ascending, multiplier 1 to 10). Read-only without `crm.loyalty` EDIT.
- `presentation/pos_customer_chip.dart`: Customer chip for the POS ticket, a picker (search by name or last digits via `GET /crm/customers?q=`; a full mobile number goes to `GET /crm/customers/lookup`), quick-create (name, optional birthday, WhatsApp offers), remove.
- `presentation/pay_crm_extras.dart`: the Redeem points and Reservation deposit chips on the Pay screen.
- `presentation/crm_nav_badge.dart`, `crm_l10n.dart` (`context.crmL10n`, API error code mapping for all 2.4 codes and the LOYALTY codes), `crm_widgets.dart`.

## Files edited outside `features/crm/`

- `frontend/lib/core/shell/nav_registry.dart`: `NavItem.alsoPermissions` plus `allows(Session?)`; new item `customers` ("Customers & bookings", `/customers`, Guests & displays, `crm.customers` or `reservations` VIEW); `visibleNavItems` uses `allows`.
- `frontend/lib/core/router/app_router.dart`: imports and one contiguous block (`/customers`, `/customers/:id`) after the queue routes; `_isForbidden` uses `item.allows(session)`; the now-unused `permissions.dart` import was removed.
- `frontend/lib/core/shell/app_shell.dart`: `CrmNavBadge` as the trailing widget of the `customers` nav tile (two imports).
- `frontend/lib/features/pos/data/pos_models.dart`: `PaymentMethods.loyalty` and `reservationDepositReference`; `PaymentInput.points`; `OrderView.customer` (`OrderCustomerInfo`).
- `frontend/lib/features/pos/presentation/pay_math.dart`: `planTender` gains `loyalty` and `deposit` (both optional), `TenderPlan` gains `loyaltyApplied`, `depositApplied`; `applied` includes them.
- `frontend/lib/features/pos/presentation/pay_screen.dart`: toggles, extras between Tip and Payments, the two payment lines, "Exact" cash accounts for them, provider refresh after a payment, LOYALTY error mapping.
- `frontend/lib/features/pos/presentation/pos_ticket_panel.dart`: `PosCustomerChip` under the header.
- `frontend/lib/l10n/app_en.arb`, `app_ta.arb`, `app_hi.arb`: one appended block of 176 `crm_*` keys (ta and hi are English with `x-untranslated`).
- `frontend/test/shell/nav_filter_test.dart`: bartender 13 items and waiter gain `customers` (both have `crm.customers` and `reservations` VIEW in the default grants); admin matrix lists the three new keys; new test for the item; `navItemForPath` checks.

## Decisions and deviations

- **There is no payment dialog.** Payment is the full screen `PayScreen` (`/pos/:orderId/pay`); the extras sit there. The tab deposit line (`TAB_DEPOSIT`) is built server-side (tabs service), not by the client, so there was no client model to copy; I extended `PaymentInput` with `points` (and used its existing `reference`).
- **Line order and amounts.** Lines go out as LOYALTY, deposit, cash, UPI, card. Points and deposit come off the share's due before the tenders; the tip is still worked out on the full due. Redeemable points are capped by the server's `redeemable.points` and by `floor(share due / pointValue)`, so a split share cannot over-redeem. `points = amount / pointValue` holds by construction. The deposit is capped at what is still due after the points.
- **Deposit method.** Contract 2.5 returns only `{reservationId, amount}` for `GET /orders/:id/reservation-deposit`, but the line needs the deposit's method. The client reads `method` if present and **falls back to CASH**. See Requests.
- **Nav item with two permissions.** Added `alsoPermissions` to `NavItem` rather than a second item. The route guard and the palette both go through `allows`.
- **Reservations tab placeholder.** `_ReservationsPlaceholder` in `customers_screen.dart`, marked `// TODO(planner): replace with ReservationsTab from R-E`. The key `crm-reservations-placeholder` is used by a test; the planner should update that test when swapping.
- **Header buttons.** Import and New customer sit in the Customers tab toolbar, not in the page header, because the tab owns the drawer state.
- **Erase** (and not the board's "Delete") everywhere; after erasing from the drawer the drawer closes (it would still show the old name).
- **Birthday** is typed as `DD-MM` (or `DD-MM-YYYY`) and sent as `YYYY-MM-DD` with year 2000 when unknown.
- **Edit mobile.** Same as the queue form: the API never returns the full phone, so the field starts empty with "Leave empty to keep 98•••••20".
- **Search** uses `GET /crm/customers?q=` for names and digit fragments; a number that normalises to a full mobile is looked up with `/crm/customers/lookup` (404 `CUSTOMER_NOT_FOUND` becomes "not found", which offers quick-create).
- **Fixtures** mask phones with the contract format (`98•••••20`), not the board's `+91 ••••• •7720`.
- Read-only users can still type into the drawer fields (no kit field has `enabled`); Save, Adjust and Erase are hidden, so nothing can be sent.

## Requests

1. **R-C / planner:** add `method` (the deposit's `PaymentMethod`) to the `GET /orders/:id/reservation-deposit` response, or confirm CASH is acceptable. Without it a UPI or card deposit is sent as a CASH line.
2. **Planner:** swap `_ReservationsPlaceholder` for `ReservationsTab` (`features/reservations/presentation/reservations_tab.dart`). R-E's `/reservations` route can render `CustomersScreen(initialTab: CrmTab.reservations)` or redirect to `/customers?tab=reservations`.
3. **Planner:** run `flutter gen-l10n` and commit the regenerated `app_localizations*.dart` after merging (as in Phase 5). They are stale on this branch.
4. **R-B:** `PUT /orders/:id/customer` must return the full order view (the POS replaces its order with it) with `customer: {id, name, tier, pointsBalance}`; `tier` may be a string or `{key, name}`.

## Tests (`frontend/test/crm/`)

`crm_rules_test`, `crm_models_test`, `pay_math_crm_test` (pure); `customers_tab_test` (filters, search, drawer, validation, save sends only changes, create, duplicate, adjust, negative refused, erase confirm, import with a bad row, view-only, error retry, phone layout); `customers_screen_test` (tabs, hidden board tabs, placeholder, permissions, loyalty tiers edit, validation, add and remove tier); `pos_customer_chip_test` (search, lookup, quick-create, bad birthday, no create permission, remove, closed order, API error); `pay_screen_crm_test` (the real `PayScreen` with a fake POS repository: redeem 40 points plus cash, cap at 48, deposit line with method and `RESERVATION_DEPOSIT`, points then deposit); `customer_detail_and_badge_test`. `nav_filter_test` updated.

## Untested / unsure

- Everything is uncompiled. Likeliest CI trouble: the generated `AppLocalizations` method shapes (placeholders are declared in order of appearance; all are `String` or `int` as called); `find.text` also matching `EditableText` (I used `findsWidgets` where a drawer field repeats a name); opening `AppSelect` in tests via its `DropdownButtonFormField<String>`; `ensureVisible` on the horizontally scrolling table in the 430 px test; the `PayScreen` test (first test of that screen) depends on a `PosRepository` subclass with `super(Dio())`.
- The drawer is 380 px wide and the Customers table needs about 1,000 px beside it; below 1,000 px the edit form opens as its own page.
- Sorting and paging are server-side; the mock mirrors the contract (lastVisitAt desc, nulls last).
- The nav badge calls `GET /reservations` for every user who sees the item; a user with only `crm.customers` gets a 403 and no badge (errors are swallowed).
