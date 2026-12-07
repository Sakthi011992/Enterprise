# N-E report: own online ordering (public API) and WhatsApp notifier

Branch `phase10/n-e`. Nothing could be compiled or run here (no toolchain); CI is the first compile. Every Prisma
name, helper signature and DI token was read from source before use.

## Built
- `modules/online/public/**`: controller `public/order`, service, repository, DTOs, pure menu/cart/quote logic
  (`online-menu.ts`), in-memory rate limiter, OTP store, order-token service, module. Registered in
  `online.module.ts` on the `// phase 10 N-E` line.
- `modules/online/notifier/**`: `OnlineNotifierService` (binds itself with `OnlineHooks.bindNotifier` on init),
  `OnlineMessenger` (outbox writes for OTP and updates), plain-words copy (`online-messages.ts`), module.
- `queue-templates.ts`: `ONLINE_OTP` and `ONLINE_UPDATE` replaced (neither is a Meta template kind: both go out as
  session text, like `STAFF_ROSTER`).
- Specs: menu filtering, quote exit numbers, OTP limits and expiry, place, closed/paused, track, cancel, token,
  notifier messages.

## Endpoints (all `@Public()`, base `/public/order`)
Errors are the usual `{ statusCode, message, error, code, details? }`. All money is a string with 2 decimals. Times
are ISO instants (UTC) except `open.opensAt`, which is outlet-local text.

### GET `/public/order/:outletCode` -> 200
```json
{
  "outlet": { "name": "", "code": "MAIN", "phone": "string|null", "address": "string|null", "timezone": "Asia/Kolkata" },
  "open": { "open": true, "reason": null, "opensAt": null },
  "pickup": true, "delivery": true,
  "minOrder": "200.00", "deliveryFee": "40.00", "freeDeliveryAbove": "1000.00|null", "packaging": "20.00",
  "prepMinutes": 20, "deliveryMinutes": 30,
  "slots": ["2026-12-05T14:30:00.000Z"],
  "categories": [{ "id": "", "name": "", "items": [{
    "productId": "", "name": "", "description": "string|null", "foodType": "VEG|NON_VEG|EGG|null",
    "imageUrl": "string|null", "price": "375.00",
    "variants": [{ "variantId": "", "name": "", "price": "" }],
    "modifierGroups": [{ "id": "", "name": "", "min": 0, "max": 1, "options": [{ "id": "", "name": "", "price": "30.00" }] }],
    "available": true }] }]
}
```
- `open.reason` is `"PAUSED" | "CLOSED" | null`. `opensAt` is outlet-local `"HH:MM"`, prefixed with the weekday
  (`"Fri 18:00"`) when not today; for PAUSED it is when the pause ends.
- `slots` is `[]` when the channel is ASAP only (`scheduleDays` 0). Otherwise 15-minute ISO instants inside the hours,
  starting at now + prep + delivery time (delivery time only when delivery is enabled). A slot from this list is valid
  for both pickup and delivery. Send one back as `slot`; `null`/absent means ASAP.
- `price` on an item with variants is the default variant's price; show "from" or the default as you like. A product
  with variants must be sent with a `variantId`.
- `max` 0 on a modifier group means "no upper limit"; `min` > 0 means a choice is required.
- Only the OWN channel's listed non-liquor `DELIVERY` products, at the channel price. 86'd items are in the list with
  `available: false`. Categories and items are in menu order; empty categories are left out.
- Channel missing or disabled: 404 `ONLINE_ORDERING_OFF`. Unknown outlet: 404 `OUTLET_NOT_FOUND`.

### POST `/public/order/:outletCode/quote` -> 200
Body `{ mode: "PICKUP"|"DELIVERY", pincode?: string|null, items: [{ productId, variantId?, qty (1..50), modifierOptionIds?: string[] }] }`
```json
{ "subtotal": "680.00", "packaging": "20.00", "deliveryFee": "40.00", "tax": "37.00", "total": "777.00",
  "errors": ["MIN_ORDER"], "lineErrors": [{ "index": 1, "code": "ITEM_86" }] }
```
- `errors` (cart-level): `MIN_ORDER`, `PINCODE` (delivery to a pincode we do not serve, or none given: show "We don't
  deliver there yet"), `DELIVERY_OFF`, `PICKUP_OFF`, `EMPTY_CART`.
- `lineErrors[].code` (`index` = position in `items`): `ITEM_UNAVAILABLE` (unknown, unlisted, liquor, not on delivery,
  or a bad qty), `ITEM_86`, `VARIANT_REQUIRED`, `VARIANT_INVALID`, `OPTION_INVALID`, `OPTION_REQUIRED`,
  `OPTION_TOO_MANY`. Lines with an error are left out of the totals.
- Exit test: 2 x Paneer Butter Masala, DELIVERY, 641004 -> 680.00 / 20.00 / 40.00 / 37.00 / 777.00. Delivery is 0.00
  from a subtotal of 1,000. Packaging applies to pickup too.

### POST `/public/order/:outletCode/otp/start` -> 200 `{ "ttlSec": 300 }`
Body `{ phone }` (10 digits or +country). Errors: 400 `PHONE_INVALID`; 429 `RATE_LIMITED` `{ details: { retryAfter } }`
(3 per phone per 15 min, 20 per IP per hour).

### POST `/public/order/:outletCode/otp/verify` -> 200 `{ "orderToken": "<jwt>" }`
Body `{ phone, code }`. Errors: 400 `OTP_INVALID` (wrong code), 400 `OTP_EXPIRED` (no code, used, older than 5 min, or
five wrong tries), 400 `PHONE_INVALID`, 429 `RATE_LIMITED` (30 per IP per hour). The token lasts 30 minutes and is
bound to that phone and outlet.

### POST `/public/order/:outletCode` -> 201 `{ "publicToken": "", "displayNumber": "W-0012" }`
Header `Authorization: Bearer <orderToken>`. Body:
```json
{ "mode": "PICKUP|DELIVERY", "name": "", "address": { "line1": "", "line2": "?", "landmark": "?", "pincode": "641004", "city": "?" },
  "slot": "ISO|null", "items": [ /* as in quote */ ],
  "paymentMode": "PAY_AT_PICKUP|CASH_ON_DELIVERY|UPI_ON_DELIVERY", "note": "?", "marketingConsent": false }
```
- PICKUP takes only `PAY_AT_PICKUP`; DELIVERY takes `CASH_ON_DELIVERY` or `UPI_ON_DELIVERY` (else 400
  `PAYMENT_MODE_INVALID`). `address` is needed for DELIVERY and ignored for PICKUP.
- Errors: 401 `ORDER_TOKEN_INVALID` (missing, expired, other outlet: restart the OTP step); 409
  `ONLINE_ORDERING_CLOSED` `{ details: { reason: "CLOSED"|"PAUSED", opensAt } }`; 409 `QUOTE_INVALID`
  `{ details: { errors, lineErrors, quote: { subtotal, packaging, deliveryFee, tax, total } } }` (any quote error,
  including a changed price or an item that went 86 since the page loaded: re-fetch the menu); 409 `SLOT_UNAVAILABLE`;
  400 `NAME_REQUIRED`, `ADDRESS_REQUIRED`, `PINCODE_INVALID` (not 6 digits), `PAYMENT_MODE_INVALID`; 404
  `ONLINE_ORDERING_OFF`; 429 `RATE_LIMITED` (10 per IP per minute, 5 per phone per hour).
- The order is `OnlineOrder` kind OWN, status PLACED, `ecoTax` false, `deliveredBy` SELF, `externalId` =
  `displayNumber` = `W-` + 4-digit per-outlet sequence, `customerPhone` E.164, `publicToken` (24 chars, base64url).

### GET `/public/order/s/:publicToken` -> 200
```json
{ "displayNumber": "W-0012", "status": "PLACED|ACKNOWLEDGED|FOOD_READY|DISPATCHED|COMPLETED|CANCELLED",
  "fulfilment": "PICKUP|DELIVERY",
  "items": [{ "name": "Dosa (Masala)", "qty": 2, "unitPrice": "140.00", "total": "340.00", "modifiers": ["Cheese"] }],
  "totals": { "subtotal": "", "packaging": "", "deliveryFee": "", "tax": "", "total": "" },
  "paymentMode": "PAY_AT_PICKUP|CASH_ON_DELIVERY|UPI_ON_DELIVERY",
  "slot": "ISO|null", "readyBy": "ISO|null", "rider": { "name": "Ravi" },
  "outlet": { "name": "", "phone": "string|null" },
  "timeline": [{ "status": "PLACED", "at": "ISO" }],
  "canCancel": true, "cancelReason": "string|null" }
```
- Beyond the contract, additive: `paymentMode`, `canCancel` (true only while PLACED), `cancelReason` (a plain-words
  sentence when CANCELLED, else null) and `items[].unitPrice`. `rider` is `null` until a rider name is set; the rider's
  phone is never returned. `timeline` has PLACED first, then one entry per later status (from the order's events).
- Unknown link: 404 `ORDER_NOT_FOUND`. Poll every 15 s (limit 120 per IP per minute).

### POST `/public/order/s/:publicToken/cancel` -> 200 (same shape as the GET)
PLACED only; otherwise 409 `ORDER_NOT_CANCELLABLE` `{ details: { status } }`. Cancelling twice returns the cancelled
order. Sets CANCELLED by CUSTOMER, adds a STATUS event, emits `online.order`, and sends the customer a WhatsApp
"cancelled, as you asked".

## Notifier
`OnlineHooks.notify(order, event)` -> `OnlineNotifierService.notify`. Only `kind === 'OWN'` orders with a
`customerPhone` are messaged; aggregator orders are skipped. One `queue_messages` row (`kind ONLINE_UPDATE`, no
entry/booking) per call; the Phase 5 sender delivers it. Sentences (`{message}` in `Order {number} at {outlet}:
{message} Track your order: {statusUrl}`; `statusUrl` = `GUEST_APP_BASE_URL/o/s/<publicToken>`):
- ACCEPTED: "We have accepted your order. It will be ready by 8:40 pm." (`readyBy` in the outlet time zone; without
  `readyBy`: "We have accepted your order and are getting it ready.")
- READY: pickup "Your order is ready for pickup."; delivery "Your order is ready and will be on its way shortly."
- DISPATCHED: "Your order is out for delivery with Ravi." (`riderName`)
- DELIVERED: delivery "Your order has been delivered. Enjoy your meal!"; pickup "Thank you for picking up your
  order. Enjoy your meal!"
- CANCELLED: by customer "Your order has been cancelled, as you asked."; otherwise "Sorry, we could not take your
  order because <reason in words>." (e.g. `store_busy` -> "we are too busy to take new orders right now").
  `reasonInWords` is also used for `cancelReason` on the tracking page.
- N-C must set `readyBy`, `riderName`, `cancelledBy` and `cancelReason` on the row it passes (they are read from the
  order object, so pass the updated row, not the one loaded before the change).
OTP message: `ONLINE_OTP` "Your {outlet} ordering code is {code}. It is valid for 5 minutes. Please do not share it
with anyone." Logs show only masked numbers; the dev log driver prints the message body, so the code is visible in
dev as the plan wants.

## Deviations and interpretations
1. **OTP store and rate limits are in memory** (single API instance, like the other public limiters). There is no OTP
   table in the N-A schema; codes are HMAC-hashed (per-process random key), 5 wrong tries burn a code, a restart just
   means asking again. A table would be needed for multi-instance deployment.
2. **Order token secret:** `ONLINE_ORDER_JWT_SECRET`, else `GUEST_JWT_SECRET`, else a random per-process secret. Claims
   carry `kind: 'online-order'`, so guest and staff tokens never validate here and vice versa.
3. **Tax rate:** `ownQuote` takes one rate, so the quote uses the highest GST rate of the cart lines (class rate,
   else product percentage, else the global setting, else 5). With the seed (all GST5) that is 5 %. The POS order
   that N-D creates on accept recomputes tax per line from tax classes; `OnlineOrder.tax` keeps the quoted figure.
4. **WhatsApp on/off:** OTP and update messages are written to the outbox regardless of the queue config's
   `whatsapp.enabled` flag (that flag is about walk-in queue messaging); delivery still depends on the WhatsApp driver.
   No marketing-consent check is needed for these service messages.
5. **CRM customer source:** `CrmSource` has no ONLINE value, so new customers are created with `GUEST_QR` (nearest
   existing value). `consentWhatsapp` is set to true only when `marketingConsent === true`, and never turned off here.
6. **Line shape:** `OnlineOrder.lines[].unitPrice` is the item or variant channel price *before* modifiers; modifiers
   are listed with their own prices and `total` includes them (unit + modifiers) x qty. Variant lines have `ref`
   `"<productId>:<variantId>"` and the name `"Dosa (Masala)"`. Modifier prices are the raw `priceDelta` (no channel
   markup). N-C/N-D should add modifiers on top of `unitPrice` when building the POS order.
7. **Per-order note:** `note` goes to `OnlineOrder.instructions`; line notes are null.
8. **Document counter key:** `OW:<outletId>` (via `DocumentNumberRepository.next`), so the sequence is per outlet and
   per tenant. It is not reset daily and grows past 4 digits after 9,999.
9. **Customer-cancel notification:** the public cancel calls `OnlineHooks.notify(order, 'CANCELLED')` itself so the
   customer gets a confirmation. It does not enqueue a channel sync job (own orders have none).
10. A closed or paused outlet refuses even a scheduled slot (the contract says closed or paused -> refused).

## Requests
- **N-C:** after the lifecycle change is committed call `OnlineHooks.notify(updatedRow, event)` with the updated row
  (fields above); events ACCEPTED / READY / DISPATCHED / DELIVERED / CANCELLED. Record status changes as
  `OnlineOrderEvent` rows with `toStatus` set (kind `STATUS`): the tracking timeline is built from them. Use
  `cancelReason` = a reason code from `CANCEL_REASON_CODES` for restaurant cancels.
- **N-C / N-D:** see deviation 6 (modifiers are on top of `unitPrice`).
- **N-G:** page paths used in WhatsApp links: `/o/s/<publicToken>` (tracking). Base is `GUEST_APP_BASE_URL`.
- **Planner:** set `GUEST_APP_BASE_URL`; optionally `ONLINE_ORDER_JWT_SECRET`. No other env or schema changes.
- **Planner (later):** if more than one API instance runs, move the OTP store and limiters to a shared store.
