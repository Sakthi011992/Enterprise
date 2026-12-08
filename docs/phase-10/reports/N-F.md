# N-F report: Flutter staff app for online channels

Branch `phase10/n-f`. Everything is under `frontend/` plus this report. Not pushed.

## Verification status
No Flutter or Dart SDK was available in this environment (network blocked), so nothing was compiled, analysed or run. All code and tests were reviewed by hand against the repo's kit and helper sources. CI (`flutter analyze`, `flutter test`, web build) is the first real check; expect a few small compile or key-name fixes.

## What was built
Code lives in `frontend/lib/features/online/` (data, domain, presentation).

Routes (in `app_router.dart` and `nav_registry.dart`):
- `/online` live orders board (perm `online.orders`): five columns at 1000 px and wider, tabs below; countdowns, "needs attention" for unmatched items, order drawer with timeline, map-item, accept/reject/ready/dispatch/complete/cancel dialogs, simulator buttons when a MOCK aggregator exists.
- `/online/menu` channel menu (perm `online.manage`): price overrides, listed toggle, problems filter, publish with force confirmation on MENU_HAS_PROBLEMS, sync log with retry.
- `/online/settlements` (perm `online.settlements`): list, preview, create/edit dialog with live difference, post and void.
- `/settings/online` (perm `online.manage`): Swiggy, Zomato and Own channel cards (hours, pause, markup and rounding, auto-accept; own: pickup, delivery pincodes, fees, public link and QR) and the UrbanPiper credentials card (API key write-only, webhook copy and rotate).

Global: `OnlineAlertBanner` in `app_shell.dart` (sound every 4 s and on increase, mute button) and `OnlineNavBadge` on the nav item.
Other: product editor channels and food type card, modifier group DELIVERY in `showOn`, reports Channels card on the dashboard, orders list channel badge and "Invoice by" text.

Repositories: abstract `OnlineRepository`, `HttpOnlineRepository`, `MockOnlineRepository` (`--dart-define=ONLINE_MOCK=true`).
Strings: 349 `onl_*` ARB keys in en; ta and hi are English copies marked `x-untranslated`. Widget keys use `onl-`.

Tests: `test/online/online_test_helpers.dart`, `online_rules_test.dart`, `online_screens_test.dart`. `test/shell/nav_filter_test.dart` adminMatrix extended with the three online permissions.

## Files touched outside features/online
`core/shell/app_shell.dart`, `core/shell/nav_registry.dart`, `core/router/app_router.dart`, `features/menu/data/menu_repository.dart`, `features/menu/presentation/product_editor_screen.dart`, `features/menu/presentation/modifier_groups_screen.dart`, `features/orders/data/orders_repository.dart`, `features/orders/presentation/orders_screen.dart`, `features/reports/presentation/dashboard_screen.dart`, `test/shell/nav_filter_test.dart`, `lib/l10n/app_{en,ta,hi}.arb`. Edits sit inside `// phase 10 N-F` markers where possible.

## Assumptions about JSON shapes
- Action endpoints (accept, reject, ready, dispatch, complete, cancel, map-line) return no body I depend on; the UI refetches.
- Credentials path uses the uppercase provider (`/online/credentials/URBANPIPER`).
- `/products` (paged) feeds the map-item picker; `/users?limit=100` feeds the auto-accept cashier (needs `admin.users`, else the list is empty).
- `/orders` rows carry `source`; the aggregator is also derived from the SWG-/ZOM- number prefix.
- Settlement dates are cut to `yyyy-mm-dd`; "Done today" is filtered client-side by `createdAt`.
- Simulator buttons send Dispatched, Completed, customer_cancelled; simulate-order uses the default basket or one unknown item.
- Order detail rider comes from `rider{}` or flat `riderName/riderPhone`; address may be an object (joined to text).
- Settlement difference = payout - (expected - commission - gst - tds - other + adjustments), whole paise.

## Requests to other workstreams
1. `modifier-group.dto.ts` has `@ArrayMaxSize(3)` on `showOn`; with four channels, selecting all four returns 400. Raise to 4.
2. Product create/update DTO and service must whitelist `channels` and `foodType`.
3. `/orders` should return `source`.
4. The credentials route must accept the provider path segment in uppercase.
5. `SystemSound.alert` is silent on Flutter web; an audible alarm there needs an audio plugin or WebAudio (the sound is behind `onlineSoundProvider`, so it is a one-provider swap).
6. ta/hi translations are pending (`x-untranslated`).
