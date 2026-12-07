# N-D report: external orders, AGGREGATOR tender, day close, accounting, settlements, channels report

Branch `phase10/n-d`. Nothing could be compiled or run here (no toolchain, no `node_modules`); CI is the first compile.
Every Prisma name was read from `schema.prisma`; a syntax-only `tsc` pass over all touched files is clean.

## Built

### Orders (`modules/orders/**`)
- **`external-order.ts`** (new, pure): `ExternalOrderInput`, `ExternalLineInput`, `ExternalTender`, `ECO_TAX_NOTE`
  ("GST paid by e-commerce operator (§9(5))") and `ECO_TAX_NOTE_PRINT` (ASCII, "Sec 9(5)": the print agent drops
  non-ASCII), `MERCHANT_DISCOUNT_REASON`, `isChargeItem`, `channelKeyOf`, `skipsInvoice`, `chargeSnapshot`, `zeroRated`.
  `ExternalOrderInput`, `ExternalLineInput` and `ExternalTender` are re-exported from `orders.service.ts`.
- **`OrdersService.createExternal(tx, input, auth)`** -> `OrderView`. Exactly the plan signature.
  - Lines use the given `unitPrice` (see Deviations 1 for modifiers). Product and variant must exist and be active
    (`ITEM_UNAVAILABLE`, `VARIANT_UNAVAILABLE`). 86 and the outlet listing are not checked (the platform already took the
    order). The tax class classifies the line (food or liquor) and drives the revenue account.
  - `ecoTax: true`: every line keeps its tax class id but its snapshot has rate 0 and no components; the order's
    `taxBreakdown` is `[]` and no line has components. So there are no tax lines at all.
  - Packaging and delivery fee become two synthetic order lines (`productId` null, status `SERVED`, so `send` never prints
    them; `isCharge: true` in the view). Own orders copy the food tax snapshot (rate and CGST/SGST components of the first
    menu line), so they are taxed as one composite supply; aggregator orders carry no tax.
  - Merchant discount: one `FLAT` order discount, reason "Platform offer (merchant-funded)", `approvedById` null, limited to
    the menu lines (`itemIds`), so packaging is never discounted.
  - No table, `covers` 1, `waiterId` null, `orderNumber` = `orderNumberHint` (`-2`, `-3` ... appended when taken at the
    outlet; the outlet sequence when no hint), `source`, `channelId`, `onlineOrderId`, `ecoTax`, `customerId`, `note`
    (= customer instructions) set. Idempotent on `onlineOrderId` (returns the existing order).
  - Nothing is sent to the kitchen: N-C calls `send` after its commit, as the plan says.
- **Pricing tweaks** (`order-pricing.service.ts`): for `source` AGGREGATOR or ONLINE there is **no service charge** even
  when the outlet charges it on delivery; for AGGREGATOR the rounding is `NONE` (the platform's amounts to the paisa), for
  ONLINE the outlet rounding applies (777 stays 777); `ecoTax` orders store `[]` tax breakdowns.
- **`OrdersService.settleExternal(tx, orderId, tender, auth)`** -> `OrderView`. `tender`: `'AGGREGATOR' | 'CASH' | 'UPI'`.
  Pays the whole balance in one `Payment` row, closes the order (`CLOSED`, `paidAt`, `closedAt`), calls the CRM paid hook,
  audits. `AGGREGATOR` (only for `source = AGGREGATOR`, else 400 `AGGREGATOR_TENDER_NOT_ALLOWED`) never issues an invoice:
  `invoiceNumber` stays null. CASH / UPI issue our invoice through `InvoiceService.issueForOrder` (same series as the POS).
  Idempotent: an already `CLOSED` / `PAID` order is returned untouched. `ORDER_NOT_PAYABLE` for a void order.
- **`OrdersService.voidExternal(tx, orderId, reason, auth)`** -> `OrderView`. No approval. Sent lines print a
  cancellation ticket and reverse their recipe deduction (`StockLedgerService.reverseSale` = the existing SALE_REVERSAL +
  WASTAGE, so food already made is wasted); charge lines are skipped. Refused with payments (`ORDER_HAS_PAYMENTS`) or when
  not editable (`ORDER_NOT_OPEN`), idempotent on a `VOID` order. `voidOrder` / `voidItems` also skip charge lines now.
- **`OrdersService.publishExternalOutbox(tx)`** (new, not in the plan): tickets and realtime events of the three external
  calls cannot be sent inside the caller's transaction, so they wait on the `tx` object. **N-C: call
  `await orders.publishExternalOutbox(tx)` after your transaction commits** (tx = the client you passed in). If you forget,
  a 3 s timer flushes it anyway (unref'd, so it never blocks shutdown).
- **`OrderView` additions**: `channelId`, `channelKind` (`SWIGGY|ZOMATO|OWN`|null), `onlineOrderId`, `ecoTax`, and
  `items[].isCharge`. With `source` and `invoiceNumber === null` N-F can show "Invoice by Swiggy/Zomato".
- `OrdersModule` now imports `InvoiceModule`; the new `OrdersService` constructor params are optional and appended
  (`invoices`, `crmHooks`), so existing specs are unchanged.

### Payments (`modules/payments/**`)
- `PaymentsService.pay` with an `AGGREGATOR` line: 400 `AGGREGATOR_TENDER_NOT_ALLOWED` unless the order's `source` is
  AGGREGATOR. An aggregator order (any tender) is closed with **no invoice number**.

### Printing (`modules/printing/**`)
- KOT header of an online order: `SWIGGY #SWG-4821 - less spicy` (bold, wrapped) and `OTP: 4417` (own orders: label
  `ONLINE`). The separator is ` - `, not `·`, because the print agent is ASCII only. Read from `OnlineOrder` through
  `PrintingRepository.findOnlineHeader`; an ordinary ticket is unchanged.
- Bill: `ecoTax` adds the §9(5) note (ASCII) under the total; it stays a "BILL" (no invoice number).
- X/Z report: a `By channel` section and, under `By payment`, `Aggregators (Swiggy 1,195.00, Zomato 400.00)`.

### Day close (`modules/day-close/**`)
- `computeDayTotals(...)` adds `channels: [{ kind, orders, net }]` (kinds `POS`, `QR`, `SWIGGY`, `ZOMATO`, `OWN`, in that
  order, only channels with a paid order, `net` = grand total, strings). Stored in the Z `totals` JSON and printed.
  `DayOrder.source/channelId` and `DayFacts.channelKinds` are optional, so old callers and specs are unaffected.
- `AGGREGATOR` appears in `byPayment`; it is not cash, so it is outside `cashExpected` (already true: only CASH rows count),
  and Z-lock shows it as a non-cash row that needs no counting.

### Accounting (`modules/accounting/**`)
- `paymentAccountKey('AGGREGATOR')` = `AGGREGATOR_RECEIVABLE` (N-A's request).
- Day-close journal: charge lines are taken out of the per-tax-class revenue and credited to `DELIVERY_CHARGES`
  (`DayOrderFact.charges?`, optional). Own-order charges still carry their GST output through the order's tax breakdown.
  An aggregator day balances without warnings: Dr Aggregator receivable 1,195 / Cr food sales 1,165 + Delivery charges 30.

### Settlements (`modules/online/settlements/**`, registered in `online.module.ts`)
All under `@Can('online.settlements', VIEW)`; writes need EDIT. Scope = the caller's outlet (channel and settlement must
belong to `auth.outletId`, else 404 `CHANNEL_NOT_FOUND` / `SETTLEMENT_NOT_FOUND`). Only SWIGGY/ZOMATO channels
(`NOT_AGGREGATOR_CHANNEL` 400 for OWN). Money is a 2-dp string. Dates are `YYYY-MM-DD`.
- `GET /online/settlements?channelId=&status=` -> `{ data: SettlementView[] }` (newest period first, max 200)
- `GET /online/settlements/:id` -> `SettlementDetail` = `SettlementView` + `orders` (the period's completed orders now)
- `POST /online/settlements/preview` `{ channelId, periodFrom, periodTo }` ->
  `{ ordersCount: number, expected: "1195.00", orders: [{ onlineOrderId, displayNumber, completedAt: ISO|null, total }] }`
  (COMPLETED aggregator orders by completion business date: 05:00 cut-off in the outlet's time zone, both ends inclusive)
- `POST /online/settlements` `{ channelId, periodFrom, periodTo, payoutDate, reference?, commission, commissionGst?, tds?,
  otherDeductions?, otherNote?, adjustments? (signed), payout }` -> `SettlementView` (DRAFT). Amount fields accept a JSON
  number or a string with at most 2 decimals. 409 `SETTLEMENT_OVERLAP` (`details`: `settlementId`, `number`),
  400 `PERIOD_INVALID`.
- `PATCH /online/settlements/:id` (any of the create fields except `channelId`; DRAFT only, else 409
  `SETTLEMENT_NOT_DRAFT`) -> `SettlementView`, expected/count/difference recomputed.
- `POST /online/settlements/:id/post` -> `SettlementView` (POSTED). Recomputes expected and difference from the orders as
  they stand, then posts journal `AGGREGATOR_SETTLEMENT` / `<id>` (outlet = the channel's outlet) dated at `payoutDate`
  (a locked date moves forward to the next open one): Dr Bank payout, Dr Aggregator commission, Dr GST input CGST + SGST
  (`gstSplitHalf`, odd paisa to SGST), Dr TDS receivable, Dr Aggregator other deductions / Cr Aggregator receivable
  expected, Cr Aggregator other deductions for adjustments (a negative adjustment debits it). A non-zero difference posts
  to SUSPENSE (Cr when positive, Dr when negative), memo "Settlement difference".
- `POST /online/settlements/:id/void` `{ reason? }` -> `SettlementView` (VOID). A posted one reverses its journal; a draft
  is just voided. 409 `SETTLEMENT_VOID` when already void.
- `SettlementView = { id, number: "AST-0001", channelId, channelKind: "SWIGGY"|"ZOMATO"|null, outletId, periodFrom,
  periodTo, payoutDate, reference: string|null, ordersCount, expected, commission, commissionGst, tds, otherDeductions,
  otherNote: string|null, adjustments, payout, difference, status: "DRAFT"|"POSTED"|"VOID", postedAt: ISO|null,
  createdById, createdAt: ISO }`. `difference = payout - (expected - commission - commissionGst - tds - otherDeductions +
  adjustments)`: positive = more arrived than expected.
- Numbers use `DocumentNumberRepository` key `AST`; every action is audited (`settlement.create|update|post|void`).

### Channels report (`modules/reports/**`)
`GET /reports/channels?from=YYYY-MM-DD&to=YYYY-MM-DD` (`reports.view` LIMITED, as the other reports; current outlet; both
dates inclusive business dates; max 366 days; `PERIOD_INVALID`, `PERIOD_TOO_LONG`) ->
```
{ data: [ { channel: 'POS'|'QR'|'SWIGGY'|'ZOMATO'|'OWN', orders: number, net: "1195.00", avg: "1195.00",
            cancelled: number, cancelledValue: "0.00", commission: string|null, deductions: string|null,
            commissionPercent: string|null, realisationPercent: string|null } ],   // always these 5 rows, in this order
  totals: { orders, net, avg, cancelled, cancelledValue, commission: string|null, deductions: string|null } }
```
- `orders` / `net` = PAID or CLOSED POS orders created in the window, by channel (`net` = grand total, tax included).
- `cancelled`: POS and QR from VOID orders; SWIGGY / ZOMATO / OWN from `OnlineOrder` CANCELLED (so orders rejected before
  accept count too), by `cancelledAt`.
- `commission` / `deductions` (= GST on commission + TDS + other deductions): only SWIGGY/ZOMATO with at least one non-void
  (draft or posted) settlement overlapping the window, **pro rata by days** (3 of 7 days inside the window counts 3/7).
  Otherwise `null`. `commissionPercent` = commission / net, `realisationPercent` = (net - commission - deductions) / net,
  1 dp strings (`"22.0"`, `"73.0"`); `null` when there is no commission or net is 0. Exit test: 22.0 and 73.0.
- `topProducts` now ignores order lines with no product (packaging and delivery fee).

## Specs added
`orders/orders.external.spec.ts` (Swiggy 1,195 with tax 0, own 680 + 20 + 40 = 740 + 37 = 777 with CGST/SGST 18.50 each,
given prices, idempotency, number suffix, validation, settle with and without invoice, void with cancellation tickets and
wastage, outbox), `online/settlements/settlements-math.spec.ts` (exit journal 872.66 / 263 / 23.67 + 23.67 / 12 / 1,195,
difference 0, Suspense both ways, all balanced), `online/settlements/settlements.service.spec.ts` (preview window,
overlap, create, patch, post, locked date, void), `reports/channel-report.spec.ts` (22.0 / 73.0, pro rata, totals,
service), `day-close/day-totals.channels.spec.ts`, `accounting/day-close-posting.online.spec.ts`,
`printing/print-renderer.online.spec.ts`, `payments/payments.aggregator.spec.ts`.

## Deviations and interpretations
1. **`unitPrice` includes modifiers.** The plan's line carries only `modifierOptionIds`, so modifier names are looked up
   (for the KOT) but their price is NOT added: `unitPrice` is the final price of one unit. N-C must pass
   `OnlineLine.unitPrice + Σ modifier.price` if the platform's line `price` excludes options.
2. **Charges are synthetic order lines**, not new `Order` columns (the schema is N-A's and has no charge fields). They
   have `productId` null, status `SERVED`, a snapshot code `CHARGE_PACKAGING` / `CHARGE_DELIVERY`, and are part of
   `subtotal`. Consequences: the bill and `OrderView.items` list them (use `isCharge` to style or hide); the Z report's
   `byCategory` shows their value under "Uncategorised"; item-wise reports that group on `productId` see a null product
   (fixed for `topProducts` only).
3. **The own-order charge tax rate comes from the first menu line's tax class** (food 5 % in practice). A mixed-rate
   basket is taxed at the first line's rate for the charges (the plan says "the food GST rate").
4. **AGGREGATOR orders round to the paisa** (rounding mode `NONE`); own online orders keep the outlet rounding (round-off
   shown on the bill). N-E's quote total should therefore match the POS total only when the GST has no paise; if the
   outlet uses `NEAREST_1` a 37.45 tax gives a 1-rupee round-off at the door.
5. **No `DAY_LOCKED` bypass.** `settleExternal` and `voidExternal` call `AccountingHooks.assertOpenAt` like the POS
   (Phase 7): a platform "Completed" or a cancel that arrives after the order's business day was Z-locked is refused with
   409 `DAY_LOCKED`. N-C / N-B should surface that on the board instead of retrying silently.
6. **Settlement `post` ignores a stale draft**: expected, count and difference are recomputed at post time and saved.
7. **KOT separator** is ` - ` and the bill note says "Sec 9(5)" (ASCII printing). The order view and the UI keep the `§`.
8. Settlement list and detail are scoped to the caller's outlet only (no `@CompanyScope`, no multi-outlet roll-up).

## Requests
- **N-C**: after the transaction that called `createExternal`, `settleExternal` or `voidExternal` commits, call
  `await orders.publishExternalOutbox(tx)` (the same `tx` object). See Deviations 1 for the unit price, and 5 for
  `DAY_LOCKED`. The accept flow still sends the tickets with `OrdersService.send` after commit.
- **N-F**: `OrderView` has `channelKind`, `ecoTax`, `items[].isCharge`; the Z totals have `channels`; the settlement,
  preview and channels-report shapes are above.
- **Planner**: if CI complains about `tx.onlineChannel` / `tx.onlineOrder` in `OrdersRepository.viewContext`,
  `DayCloseRepository.factsFor` or `PrintingRepository.findOnlineHeader`, the delegates come from N-A's schema; the
  `online.settlements` permission was already seeded by N-A.
