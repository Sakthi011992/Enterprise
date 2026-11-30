# Q-D report: host desk and settings (Flutter)

Branch `phase5/q-d`. No flutter/dart toolchain was available, so nothing here was compiled or run. CI
(`flutter gen-l10n`, `analyze`, `test`, `build web`) is the first real check.

## What was built

All under `frontend/lib/features/queue/` unless noted.

- `data/queue_models.dart`: `QueueEntry` (2.4 `QueueEntryView`), message, stats, suggestion, `QueueConfig` (2.2), `NewQueueToken`, wire-value holders, `QueueRealtimeEvents`.
- `data/queue_repository.dart`: abstract `QueueRepository`, `HttpQueueRepository` (Dio + the existing `TabsRepository`), `queueRepositoryProvider`. `--dart-define=QUEUE_MOCK=true` selects the mock.
- `data/mock_queue_repository.dart`: stateful mock with the board rows W-008 to W-013, free tables R5 and I3, open tabs T-08/T-09/T-11, config with the two promo lines. Records `log`, `lastCreate`, `lastSeat`, `lastLink`, `lastUpdate`, `lastPrintedId`; `failNext` throws once.
- `data/queue_providers.dart`: entries (family by `?status=`), stats, suggestions, config, areas, tables, linkable tabs, messages, active count, and `queueLiveProvider` (refresh on `queue.updated` / `queue.suggestion` / `queue.reply`, 5 s poll while the socket is down, 30 s refresh so "waited" stays current).
- `domain/queue_rules.dart`: pure rules (actions per status, token form validation, phone normalising, wait severity).
- `presentation/queue_host_screen.dart`: `/queue`. Stats strip, suggestion banner (Call / Pick another), group and status filters, search, table with WhatsApp column and actions, row menu (Seat, Hold, Link tab, Print, Messages, plus Edit and Cancel for called rows), side panel with the new-token form, WhatsApp replies feed, Pause/Resume toggle, paused banner. Under 720 px wide it switches to phone cards and a "New token" button that opens a full-screen form. From 1100 px the form sits beside the list.
- `presentation/token_form.dart`, `new_token_screen.dart`: the form (create and edit), including the three `MobileQueue` errors, the error summary, consent box, 6+ party size, "Print paper token".
- `presentation/queue_dialogs.dart`: seat dialog (free tables that fit, suggested first and preselected), link-tab picker, pick-another dialog, messages sheet.
- `presentation/queue_settings_screen.dart`: `/settings/queue`, every field of 2.2.
- `presentation/queue_nav_badge.dart`: active-count badge on the nav entry.
- `presentation/queue_l10n.dart`: `context.queueL10n`, API error code to message mapping (all 11 codes in 2.4), label helpers.
- Tests in `frontend/test/queue/`: form validation (the 3 errors, paper token path, 6+), suggestion banner to call, pick another, status actions per state, seat and link-tab dialogs, view-only behaviour, pause, edit, phone layout, settings, rules, models, error mapping.

## Files edited outside `features/queue/`

- `frontend/lib/core/shell/nav_registry.dart`: two entries, `queue` (Guests & displays, `guests.queue` VIEW) and `queue-settings` (Settings, `admin.settings`).
- `frontend/lib/core/router/app_router.dart`: two imports and one contiguous block with the `/queue` and `/settings/queue` routes.
- `frontend/lib/core/shell/app_shell.dart`: `_NavTile` shows `QueueNavBadge` as the trailing widget of the `queue` item when it is not hovered or pinned. Two imports.
- `frontend/lib/l10n/app_en.arb`, `app_ta.arb`, `app_hi.arb`: one appended block of 205 `queue_*` keys.
- `frontend/test/shell/nav_filter_test.dart`: bartender now sees 12 items and waiter gets `queue` (both have `guests.queue` VIEW); added a test for the two new nav entries.

## Localisation

The mechanism is the ARB + `flutter gen-l10n` layer (`AppLocalizations`). Existing screens do not use it (only `main.dart` wires the delegate), so this is the first feature to read strings through it.

- Every user-facing string in my screens goes through `AppLocalizations`, via `context.queueL10n`. Keys are snake_case with the `queue_` prefix (ARB keys are Dart identifiers, so dotted `queue.` is not possible).
- ta and hi hold the English copy, each marked `"x-untranslated": true`, like the existing entries.
- Placeholders are declared in the order they appear in the message, so parameter order is the same however the generator orders them. Apostrophes are curly (’), because the ICU format treats `'` as an escape.
- The generated `app_localizations*.dart` are committed in the repo, but CI runs `flutter gen-l10n` before analyze, so it regenerates them. I did NOT hand-edit them (205 keys x 4 files would be error-prone and would conflict with Q-E's block). They are stale on this branch until someone runs `flutter gen-l10n` and commits. The planner should do that after merging Q-D and Q-E.
- Not localised (kit or registry limits): nav labels in `nav_registry.dart` are plain strings for every item, so "Walk-in queue" and "Queue settings" follow that. `ErrorState` ("Couldn't load this", "Try again") and the "Cancel" button of `showConfirmDialog` are hard-coded in the kit.

## Decisions and deviations

- Token form rules: name required; with consent a valid number is required; a number without consent is an error (server `CONSENT_REQUIRED`); no number and no consent is a paper token. Consent starts ticked (as in the wide board). Errors show only after the form is touched; "Create token" stays disabled while anything is wrong.
- "Print paper token" creates the entry first (phone sent only when consent is ticked and the number is valid), then calls `POST /queue/:id/print`.
- The board's rooftop/indoor wait helper text and the "Token W-014 · position 7 · About 25 min" preview need data there is no API for (per-area waits, next token). The form shows "Group A · 2 parties ahead" instead, computed from the active list. The real position and ETA show in the toast after creating.
- Edit cannot prefill the phone (the API only returns it masked). The field is empty with "Leave empty to keep 98•••••10". Only changed fields go in the PATCH.
- "Pick another" opens a list of waiting parties that fit the free table and calls the one chosen.
- Up to three suggestion banners are stacked (one per free table with a match).
- The list reloads the whole list on any realtime event, and the group filter and search run on the client.
- "Replies" feed is derived from `lastReply` of today's active and closed entries (no separate endpoint).
- Seat dialog and tables: the repository has `tables()` (GET /tables and /areas), and `areas()`, which are not in 2.4 but are existing endpoints.
- Link-tab picker: `HttpQueueRepository.linkableTabs()` calls `TabsRepository.tabs(status: 'OPEN')` and keeps tabs that have no table; the dialog also hides tabs already linked to another active entry.

## Requests (for other workstreams or the planner)

1. Run `flutter gen-l10n` and commit the regenerated `app_localizations*.dart` after merging D and E.
2. `app_router.dart` `redirect`: `/queue/monitor`, `/q/:outletCode` and `/q/s/:publicToken` need an exemption from the login redirect (Q-E). Note `navItemForPath('/queue/monitor')` resolves to my `queue` nav item (prefix match), so a signed-in user without `guests.queue` VIEW would be redirected from the monitor route. Q-E may want to check the monitor path before `_isForbidden`.
3. "Open monitor view" pushes `/queue/monitor` with `context.push`. That route comes from Q-E.
4. Q-B: the realtime gateway must emit `queue.updated`, `queue.suggestion` and `queue.reply` to the outlet room. `GET /queue/:id/messages` rows are assumed to carry `{id, direction, channel, kind, body, status, createdAt}`. `table` on the entry view is read as `{id, name}`.

## Untested / unsure

- Everything. No compile, analyze or test run was possible. Likeliest CI failures: the generated `AppLocalizations` shape if gen-l10n orders method parameters differently from my assumption (I kept appearance order to avoid this), `find.text` behaviour on `Text.rich` in tests, and layout overflow in the 390 px phone tests.
- The wide table needs 1060 px and scrolls sideways below that.
- Widget tests rely on `testTokens` from `test/ui/test_harness.dart` and `FakeSessionStore` from `test/guest_requests/guest_test_helpers.dart`.
