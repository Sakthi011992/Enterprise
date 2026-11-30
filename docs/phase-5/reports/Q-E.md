# Q-E report: waiting-area monitor and public join/status pages

## Files changed
Owned paths:
- `frontend/lib/features/queue/data/monitor_repository.dart`: `MonitorView` model (PLAN 2.7), `MonitorRepository` (abstract + Http + Mock), `monitorDioProvider`.
- `frontend/lib/features/queue/data/public_queue_repository.dart`: models, `PublicQueueRepository` (abstract + Http + Mock) for the four public endpoints of PLAN 2.4.
- `frontend/lib/features/queue/presentation/monitor/{monitor_controller,monitor_screen}.dart`
- `frontend/lib/features/queue/presentation/public/{public_controllers,public_validation,public_widgets,public_join_screen,public_status_screen}.dart`
- `frontend/test/queue/{queue_test_utils,monitor_test,public_queue_test}.dart`

Outside owned paths (all additive):
- `frontend/lib/core/router/app_router.dart`: one import block (3 lines), `isQueuePublicPath()`, one redirect line, one contiguous route block (`/queue/monitor`, `/q/s/:publicToken`, `/q/:outletCode`), all top-level before the `ShellRoute`.
- `frontend/lib/l10n/app_{en,ta,hi}.arb` and the four generated `app_localizations*.dart`: 67 keys appended at the end of each file in one block.
- `frontend/pubspec.yaml`: **added `qr_flutter: ^4.1.0`** (no QR package existed). The QR is drawn in Dart; no external service.

## Localisation
The app uses ARB + gen-l10n (`l10n.yaml`), and the generated `app_localizations*.dart` are committed (CI also runs `flutter gen-l10n`, which overwrites them). Keys are camelCase like the existing ones, prefixed `queuePublic*` (50) and `queueMonitor*` (17). en has the real copy; ta and hi repeat the English with `"x-untranslated": true`. I appended the generated Dart by hand in gen-l10n's shape (abstract getters/methods plus three implementations, one ICU plural for `queuePublicFixThings`), so the next `gen-l10n` run should produce an equivalent file. Public pages use `AppLocalizations.of(context)`. The monitor does not switch the app locale: `_MonitorL10n` holds `lookupAppLocalizations(locale)` for the language on screen. `Localizations.override` would reload Material's ta/hi data asynchronously and flash a blank frame on every 15 s rotation; this resolves synchronously.

## Behaviour
- Monitor (`/queue/monitor`): drawn on the 1920x1080 board canvas and scaled with `FittedBox`, so any TV resolution matches the board. Polls every 3 s. A failed poll keeps the last data and shows a small "Reconnecting…" pill in the header; before the first load it shows "Connecting…", or "not paired" with an "Enter device key" button to `/pin` on `DEVICE_INVALID`/401. Clock from the device time, pulsing "Now calling" ring (off with reduced motion), up to 3 simultaneous calls (smaller type when more than one), up to 12 waiting cards, promo panel, QR of `selfJoinUrl` (hidden when null), footer copy. Colours come from the outlet's light tokens through `GuestThemeScope`: `inverse` as the screen, `onInverse` text, `accent` for the call highlight, `ext.statusAmber` for up-next numbers.
- Device key: `monitorDioProvider` sends `X-Device-Key` from `SessionStore.deviceKey` (the key the PIN screen stores for the kiosk). With no key but a staff session it sends the bearer token (the endpoint also accepts JWT with VIEW). It has no refresh flow, so a TV never bounces to login.
- Join page (`/q/:outletCode`): paused, self-join-off and open states; name, 10-digit mobile (accepts +91/spaces), party size chips 1-5 and 6+ stepper (6-30), optional area, WhatsApp consent. Errors appear after the first tap on Join, with a "Fix N things" summary and the board copy ("Enter a 10-digit mobile number (8 digits entered)"), and Join stays disabled until they are fixed. `ALREADY_IN_QUEUE` shows an alert linking to `/q/s/<details.publicToken>`. `QUEUE_PAUSED`/`SELF_JOIN_OFF` during submit swap to the matching page.
- Status page (`/q/s/:publicToken`): position, "about N min", on-hold badge, CALLED card ("Your table is ready" + "Please come to the host desk." + "We will hold your table until h:mm pm"), SEATED / CANCELLED / NO_SHOW end states, Leave queue with confirm dialog, 5 s poll that stops once the entry is closed, last data kept while offline, not-found page.
- Mock: `--dart-define=QUEUE_MOCK=true` (read by `kMonitorMock` and `kPublicQueueMock`; separate constants so they cannot clash with Q-D's). Outlet code `PAUSED` / `OFF` give the paused / off pages; phone `9999999999` triggers ALREADY_IN_QUEUE; status token `mock-token` is W-014.

## Decisions and deviations
- Router: `/queue/monitor` is top-level, so it cannot match Q-D's shell `/queue`. The redirect exemption is a path check (like `isGuestPath`) that runs before the login and permission redirects.
- The monitor reuses `GuestThemeScope` from `features/guest` for token loading on an unauthenticated page (light tokens, falls back to the default Pegs theme). Read-only reuse.
- The footer keeps the board's "21+ only" line verbatim. The guest app says 25+, so someone should confirm the legal age copy.
- Join form sends `phone` as the 10 digits, `whatsappConsent: true` always (the form requires it, as the public API does).
- Public pages deliberately do not use `showConfirmDialog` (hard-coded English "Cancel"); they use a localised dialog.

## Requests
- Q-D / planner: if Q-D's keys use a `queue` prefix, mine (`queuePublic*`, `queueMonitor*`) don't overlap. The ARB/generated files will conflict textually at the end of each file; keep both blocks and let `gen-l10n` regenerate.
- Backend (Q-B): the `GET /public/queue/:outletCode` response must include `areas` and `waitByGroup` as in 2.4; the page tolerates missing ones.

## Untested
No Flutter toolchain here: nothing was analysed, compiled or run. Not verified: the hand-written generated l10n files against real gen-l10n output, the `qr_flutter` 4.1 constructor params (`eyeStyle`/`dataModuleStyle`), `MediaQuery.maybeDisableAnimationsOf` on the minimum Flutter version, and every widget test (finder counts such as the duplicated error text, and layout overflow at the 1920x1080 canvas). Real-device behaviour (TV fullscreen, Tamil/Hindi font fallback with the theme's body font) is also untested.
