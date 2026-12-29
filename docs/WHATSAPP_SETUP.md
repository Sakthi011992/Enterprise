# WhatsApp setup

How to connect the app to WhatsApp through Meta's own WhatsApp Cloud API (no reseller in between). Until this is done
the server only logs messages, and "WhatsApp bill" opens WhatsApp on the till's own device.

## What is sent

| Message | When | Template variable |
| --- | --- | --- |
| Bill link | Staff tap "WhatsApp bill" on a paid order | `WHATSAPP_TPL_BILL` |
| Queue: token given, table ready, no-show | From the walk-in queue, with the guest's consent | `WHATSAPP_TPL_TOKEN_CREATED`, `_CALLED`, `_NO_SHOW` |
| Booking: confirmed, reminder | From reservations, with the guest's consent | `WHATSAPP_TPL_RES_CONFIRMED`, `_RES_REMINDER` |
| Booking: cancelled, not kept | Same | `WHATSAPP_TPL_RES_CANCELLED`, `_RES_NO_SHOW` (optional) |
| Online order: code, updates | Own online ordering page | `WHATSAPP_TPL_ONLINE_OTP`, `_ONLINE_UPDATE` (needed if online ordering is used) |

Guests can reply STATUS, 5 MIN, CANCEL or CONFIRM; the server answers.

## 1. Meta account (once)

1. Create an app at https://developers.facebook.com/apps with the use case "Connect with customers through WhatsApp",
   and pick or create the business portfolio.
2. In the app's WhatsApp **API Setup** page, add the venue's phone number and verify it. Use a number that is not
   already active in the WhatsApp or WhatsApp Business phone app. Note the **Phone number ID** (not the number itself).
3. Add a payment method in WhatsApp Manager. Meta charges per template message.
4. In Business settings > **System users**, create a system user, give it the app and the WhatsApp account, and
   generate a token with `whatsapp_business_messaging` and `whatsapp_business_management`. Choose "never expires":
   the token on the API Setup page stops working after a day.
5. App settings > Basic: note the **App secret**.

## 2. Templates

Create these in WhatsApp Manager > Message templates, language **English** (`en`, not "English (US)"), category
**Utility**, variables of type Number. Keep the order of the variables: the server fills them by position. The names are
suggestions; what counts is that the environment variable holds the name you used.

`bill_ready` (`WHATSAPP_TPL_BILL`)
> Thank you for visiting {{1}}. Your bill {{2}} for {{3}} is here: {{4}} . Please keep this link for your records.

Samples: Hop House, INV/2026-27/000123, ₹1,533.00, https://example.com/#/bill/abc

`queue_token` (`WHATSAPP_TPL_TOKEN_CREATED`)
> Hi {{1}}, your token is {{2}}. You are number {{3}} in the queue, about {{4}} minutes, at {{5}}. Reply STATUS for your position or CANCEL to leave the queue.

Samples: Priya, W-005, 2, 20, Hop House

`queue_table_ready` (`WHATSAPP_TPL_CALLED`)
> Hi {{1}}, your table is ready. Token {{2}} at {{3}}. Please come to the host desk within {{4}} minutes, or reply 5 MIN if you are running late.

Samples: Priya, W-005, Hop House, 10

`queue_no_show` (`WHATSAPP_TPL_NO_SHOW`)
> Your token {{1}} at {{2}} was released because we could not reach you. Please see the host to rejoin.

Samples: W-005, Hop House

`booking_confirmed` (`WHATSAPP_TPL_RES_CONFIRMED`)
> Hi {{1}}, your table for {{2}} at {{3}} is booked for {{4}}, {{5}}. Details: {{6}} . Reply CANCEL to cancel.

Samples: Arjun, 6, Hop House, Sat, 5 Dec (as one value), 21:30, https://example.com/#/book/s/abc

`booking_reminder` (`WHATSAPP_TPL_RES_REMINDER`)
> Reminder: your table for {{1}} at {{2}} is today at {{3}}. Reply CONFIRM to confirm or CANCEL to cancel.

Samples: 6, Hop House, 21:30

Optional:

`booking_cancelled` (`WHATSAPP_TPL_RES_CANCELLED`)
> Your booking at {{1}} for {{2}}, {{3}} is cancelled. We hope to see you another time.

`booking_released` (`WHATSAPP_TPL_RES_NO_SHOW`)
> We held your table at {{1}} for {{2}} but could not reach you, so the booking was released.

`order_update` (`WHATSAPP_TPL_ONLINE_UPDATE`)
> Order {{1}} at {{2}}: {{3}} Track your order: {{4}} . Thank you for ordering with us.

`order_code` (`WHATSAPP_TPL_ONLINE_OTP`): category **Authentication**, button **Copy code**. Meta writes the text.

If the templates are also approved in Tamil (`ta`) or Hindi (`hi`), list the languages in `WHATSAPP_TPL_LANGS`, for example
`en,ta`. Add a language only when every template has it.

## 3. Server settings

Set these in the host's environment page (Render: the service > Environment). Never put them in the repository or a chat.

```
WHATSAPP_DRIVER=meta
WHATSAPP_TOKEN=            # the system user token
WHATSAPP_PHONE_NUMBER_ID=
WHATSAPP_APP_SECRET=
WHATSAPP_VERIFY_TOKEN=     # any long random text you make up
WHATSAPP_TPL_...           # the template names from step 2
GUEST_APP_BASE_URL=        # the public address of the web app; links in messages start with it
```

`render.yaml` sets `WHATSAPP_DRIVER` to `log`, so re-syncing the Blueprint turns real sending off again.

At start the server logs "WhatsApp is on but not fully set up" with the names of any empty settings.

## 4. Replies and delivery receipts

In the app's WhatsApp > Configuration page set the callback URL to `https://<api host>/api/v1/webhooks/whatsapp`, the
verify token to your `WHATSAPP_VERIFY_TOKEN`, and subscribe to the **messages** field.

## 5. Check it

1. Pay a small test order, tap **WhatsApp bill**, enter your own number, tick the box, Send. The message arrives in
   seconds and the link opens the bill.
2. Open the dialog again: it shows "delivered" or "read" when step 4 works.
3. Add yourself to the walk-in queue with consent, then reply STATUS.

If nothing arrives, the reason is in the `error` column of `queue_messages` and in the health screen:

| Code | Meaning |
| --- | --- |
| 190 | The token expired or is wrong |
| 131026 | The number is not on WhatsApp |
| 131042 | No working payment method |
| 131047 | Plain text to a guest who has not written in the last 24 hours: the template name is missing |
| 132001 | Template not approved, wrong name, or wrong language |

## Known gaps

- One WhatsApp number serves every business on the server. A number per tenant is needed before selling to several venues.
- The staff roster message has no template (Meta does not allow line breaks in values), so it only reaches staff who
  wrote to the number in the last 24 hours.
- Bill links do not expire. The page shows no guest name, phone number or payment reference.
- The dialog and bill page are in English; Tamil and Hindi copies are marked untranslated.
- On Render's free plan the server sleeps when idle, and queued messages wait until it wakes.
