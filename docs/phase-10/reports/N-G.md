# N-G report: public own-ordering web (Flutter)

Nothing was compiled or run (no toolchain in the sandbox). CI is the first compile, gen-l10n and test run.

## What was built (`frontend/lib/features/online_order/**`)
- `data/online_order_models.dart`: wire models, tolerant `fromJson`, `ordMoney`, `ordClockText`, `ordMobileDigits`.
- `data/online_order_repository.dart`: abstract `OnlineOrderRepository`, `HttpOnlineOrderRepository` (own Dio, no auth, errors as `ApiError`), `MockOnlineOrderRepository` (`--dart-define=ONLINE_MOCK=true`).
  - Mock: outlet code `OFF` gives `ONLINE_ORDERING_OFF`, `CLOSED` is closed. Phone 9999999999 gets `RATE_LIMITED`. OTP is `123456`. Pincodes 641001, 641002 and 641004 are served.
  - Mock prices follow the exit test (2 x Paneer Butter Masala gives 680 + 20 + 40 + 37 = 777).
- `application/online_order_controllers.dart`:
  - menu `FutureProvider`;
  - cart controller with a debounced quote (400 ms, `onlineOrderQuoteDebounceProvider`);
  - tracking controller that polls every 15 s (`onlineOrderTrackPollProvider`, timer cancelled in `dispose`, stops once the order is Delivered/Picked up/Cancelled).
- `presentation/`:
  - `online_order_screen.dart` (menu, header, mode toggle, category chips, 2 columns at 900 px or more, floating cart bar);
  - `online_order_item_sheet.dart` (variants, modifier groups with min/max);
  - `online_order_cart_sheet.dart` (steppers, live quote, blocking errors);
  - `online_order_checkout.dart` (name, phone and OTP with a resend lock, address and pincode, slot, payment, note, consent unticked, place);
  - `online_order_tracking_screen.dart` (stepper, ready-by, rider, items and totals, `tel:` call button, cancel with a confirm dialog while Placed);
  - `online_order_widgets.dart` (frame, FoodDot, pills, stepper).
- Checkout is a pushed `MaterialPageRoute` that pops the `publicToken`. The menu screen then calls `onPlaced`, which defaults to `context.go('/o/s/<token>')`.

## Routes (`frontend/lib/core/router/app_router.dart`, marked `// phase 10 N-G`)
- `/o/s/:publicToken` then `/o/:outletCode`, outside the shell.
- `isOrderPublicPath` is exempt from the login redirect.
- The router edits are in four small places (import, helper function, redirect exemption, routes) rather than one block. Each is marked.

## Strings
- `ord_*` keys (126) in `app_en.arb`, with ta/hi English copies marked `x-untranslated`.
- Generated `app_localizations*.dart` was not touched. CI gen-l10n must regenerate it.
- Widget keys use the `ord-` prefix.

## Tests (`frontend/test/online_order/`)
- `order_test_helpers.dart` (committed; has `pumpOrder`, `tapKey`, `pressedOf`, `fieldOf`, `enter`, `textOf`, `settleOrder`).
- `online_order_menu_test.dart`: categories, 86d items shown disabled, closed state, off page, 2 columns versus 1, modifier min/max, variant, quote 777, steppers, minimum-order error.
- `online_order_checkout_test.dart`: pincode error, problem list, OTP then place then the `onPlaced` token, pay-at-pickup, rate limit, resend lock, `QUOTE_INVALID`.
- `online_order_tracking_test.dart`: every stepper state, cancel only while Placed, cancel flow, not found, polling stops on dispose.
- `online_order_routes_test.dart`: path helper and small pure helpers.

## JSON assumptions (the plan leaves these open; please check against N-E)
1. Menu:
   - `pickup` and `delivery` are booleans.
   - Money fields are strings or numbers.
   - `freeDeliveryAbove` may be null.
   - `open.opensAt` is an ISO date-time or an `HH:mm` string.
   - `foodType` is `VEG`, `NON_VEG` or `EGG`.
   - A variant `price` is the full price (it replaces the item price).
   - A modifier option `price` is added.
   - Modifier `max` of 0 or less means unlimited.
   - The variant id key is `variantId` (falls back to `id`).
2. `slots` is a list of strings. An `ASAP` entry is ignored (the page always shows "As soon as possible", which sends `slot: null`). Other entries are shown as a clock text (ISO or `HH:mm`) and sent back unchanged as `slot`.
3. Quote `errors` are the codes from section 2.2: `MIN_ORDER`, `PINCODE`, `DELIVERY_OFF`, `PICKUP_OFF`. `lineErrors[].index` is the index in the sent `items` (any code means "not available"). A `PINCODE` error is ignored until the pincode has 6 digits.
4. Phone is sent as 10 digits (`+91`, `91` and `0` prefixes stripped), as the booking page does. The OTP `code` is a string.
5. `QUOTE_INVALID` carries `details.errors` as a list of the same codes. If it is missing the page shows a generic "your order changed" message and re-quotes.
6. OTP verify failures: `RATE_LIMITED` and `OTP_EXPIRED` are named. Any other failure is shown as "that code didn't work". A 401/403 on place means the order token expired, so the page asks to verify again.
7. Tracking `GET`:
   - `status` is the `OnlineOrderStatus` enum and `fulfilment` is `DELIVERY` or `PICKUP`.
   - `items[]` is `{name, qty, lineTotal|total, variantName?, modifiers?[]}`.
   - `totals` is `{subtotal, packaging, deliveryFee, tax, total}`.
   - `readyBy` is an ISO time.
   - `rider` is `{name}` or null.
   - `outlet` is `{name, phone}`.
   - The cancel reason is read from `cancelReason`, then `reason`, then the last CANCELLED `timeline` entry's `reason` or `note`.
8. `POST .../cancel` body is ignored. The page re-fetches tracking afterwards.
9. Delivery steps are Placed, Accepted, On the way, Delivered, and a `FOOD_READY` delivery order sits on "Accepted". Pickup steps are Placed, Accepted, Ready, Picked up.
10. Place sends `slot: null`, `marketingConsent`, and `address` only for delivery. `line2` and `landmark` are omitted when empty.

## Deviations
- Item cards without variants or modifiers add straight to the cart. Items with variants or modifiers open the sheet.
- The cart sheet's Checkout button is blocked by `MIN_ORDER`, `DELIVERY_OFF`, `PICKUP_OFF` and line errors, but not by `PINCODE`, because the pincode is entered in checkout. Place is blocked by all of them.
- Pickup/delivery toggle lives in the menu header. Checkout has no mode switch (go back to change it).
- Customer is not asked for language. English only on these pages for now (ta/hi are copies).
- No images are bundled. A missing `imageUrl` shows a letter tile.

## Requests
- N-E: confirm the assumptions above, mainly `details.errors` on `QUOTE_INVALID`, the tracking item shape, `cancelReason`, and the `slots` format.
- N-E: CORS for the web origin on `/public/order/**` including the `Authorization` header.
- Planner: after the merge, confirm the staff "public link" in N-F points at `/o/<code>`.
