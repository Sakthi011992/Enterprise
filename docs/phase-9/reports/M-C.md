# M-C report: supply chain, production, supply postings

Branch `phase9/m-c`. No toolchain was available, so nothing was compiled or run; CI is the first compiler. Specs were written for every rule and error code and for the exit-test numbers.

## What was built

- `backend/src/modules/supply/**`: `SupplyModule` (registered in `app.module.ts` after `MultiOutletModule`), `IndentsController` (`/supply/indents*`, `/supply/board`), `ProductionController` (`/supply/recipes*`, `/supply/production*`), `IndentsService`, `ProductionService`, `SupplyRepository` (the only Prisma access), pure `supply-rules.ts` (franchise billing `billIndent`, `liquorBlocked`, `stateCodeOf`, `scaleRecipe`), `supply-views.ts` (response shapes), DTOs with class-validator (`dto/supply.dto.ts`).
- `modules/accounting/supply-posting.ts` (+ `supply-posting.repository.ts`): pure line builders and `SupplyPostingService`. It is provided by `SupplyModule` (it needs `LedgerService`) and binds itself on init through `AccountingHooks.bindSupplyPoster`. `accounting-hooks.ts` gains the abstract `SupplyPoster`, `bindSupplyPoster`, `onIndentDispatched`, `onIndentReceived` (no-ops until bound).
- `stock-ledger.service.ts` (movement handling only): `PRODUCTION_IN` needs `unitCost` and moves the weighted average exactly like `RECEIPT`; it is in `RESTOCK_TYPES` (auto un-86 check). `PRODUCTION_OUT` consumes at avgCost. `TRANSFER_IN` now accepts an optional `unitCost` (the sender's cost; it never moves the average). `stock-math.ts`: `MovementKind` gains both types and `varianceRow` counts `PRODUCTION_IN` with transfers in and `PRODUCTION_OUT` with transfers out (identical to the planner's edit on the integration branch).
- Specs: `supply/indents.service.spec.ts`, `supply/production.service.spec.ts`, `supply/supply-rules.spec.ts`, `accounting/supply-posting.spec.ts` (dispatch / receipt / shortage with clearing netting to 0; franchise 20 kg: 3,960 + 99 + 99 = 4,158, COGS 3,600, mirror; IGST; short receipt), `stock-core/stock-ledger-production.spec.ts` (new file, so M-B's edits to `stock-ledger.service.spec.ts` cannot conflict).

## Behaviour notes and deviations (with reasons)

1. **Clearing nets to 0 by construction.** Per line: dispatched cost = round2(qtyDispatched x unitCost), received cost = round2(qtyReceived x unitCost), short cost = dispatched - received (not recomputed), so rounding can never leave a residue.
2. **Franchise COGS is in the `:bill` entry** (Dr COGS_* received cost / Cr clearing), alongside Dr FRANCHISE_RECEIVABLE / Cr SUPPLY_SALES / Cr GST output, as one balanced entry at the supplier. Source ids: `<id>:out`, `:in` (company only), `:short`, `:bill`, `:mirror` (franchise only). Sources `INTER_OUTLET` (out/in/short) and `FRANCHISE_SUPPLY` (bill/mirror).
3. **Locked days:** each journal is dated the business date of the dispatch/receipt instant in that outlet's timezone, or today when that day is locked (same rule as `onGrnPosted`).
4. **Billing** is per line: `round2(qtyReceived x unitPrice)` then `gstSplit` per line; invoice = sum of lines. `unitPrice` = `supplyLine(...).unitPrice` (cost x (1 + markup %), 6 dp) is stored at dispatch together with `gstPercent` (`StockItem.supplyGstPercent` or config default). Billing is computed at receive and stored on the indent (`subtotal`, `cgst`, `sgst`, `igst`, `total`, `supplyInvoiceNo` SUP-0001). A receipt of nothing gives total 0, no invoice number, no bill entries.
5. **Franchise requester never sees the supplier's cost:** `unitCost` is null in `IndentLineView` for a franchise requester (price is shown) and `onHandFrom` is null for any requester.
6. **Defaults for omitted lines:** `accept` omitted line = approved as requested; `dispatch` omitted line = the approved qty; `receive` omitted line = received in full. Dispatching a SUBMITTED indent implies accept (approved = requested). Qty over requested at accept: `QTY_OVER_REQUESTED`.
7. **Extra error codes** beyond the plan: `INVALID_STATUS` (409, `details.status`), `INDENT_NOT_FOUND` (404), `INDENT_FORBIDDEN` (403, wrong side), `EMPTY_INDENT`, `LINE_NOT_FOUND`, `QTY_OVER_REQUESTED`, `NOTHING_TO_DISPATCH`, `FRANCHISE_AGREEMENT_MISSING` (409), `INVALID_REFERENCE`, `VALIDATION_FAILED`, `OUTLET_NOT_FOUND`; production: `RECIPE_NOT_FOUND`, `RECIPE_EXISTS`, `RECIPE_EMPTY`, `RECIPE_SELF_INPUT`, `RECIPE_INACTIVE`, `INPUT_NOT_IN_RECIPE`, `EMPTY_BATCH`, `BATCH_NOT_FOUND`. `SUPPLIER_INVALID` also covers same outlet / inactive / unknown supplier. `INSUFFICIENT_STOCK` is 409.
8. **Production:** liquor is refused as input and as output (`PRODUCTION_LIQUOR`; no journal exists to move value between inventory buckets). `inputs` (actuals) is the full list of consumed items, items of the recipe only; unlisted items consume 0. `POST /supply/recipes` for an inactive recipe of the same output reactivates and replaces it. Batches work at any outlet, not only central kitchens.
9. **List filters:** `from`/`to` filter on `neededBy`. `direction=in` never returns DRAFTs. `GET /supply/board?date=` returns open indents with `neededBy <= date` (overdue included); no date = all open ones. Pick list qty = approved qty (requested when not yet accepted), summed over those indents, `onHand` = total at the supplier's active locations.
10. **Permissions:** list/detail check `supply.indent` VIEW (requester side / out) or `supply.dispatch` VIEW (supplier side / in) in the service; everything else via `@Can`. Notifications: supplier on submit (`supply.dispatch`), requester on dispatch and reject (`supply.indent`), supplier when a receipt is short (type `alert`). Realtime `supply.indent {id, number, status}` to both outlets after each state change. All writes audited (`supply.indent.*`, `supply.recipe.*`, `supply.production.create`).
11. Notifications and realtime for `accept` are not sent (not in the plan).

## Response shapes (for M-F)

Quantities are strings with 3 dp, unit costs 6 dp, money 2 dp, dates `YYYY-MM-DD`, instants ISO. `unit` is the lower-case base unit ("g", "ml", "pc"). Write endpoints return the full `IndentDetail` (from the caller's side).

```
OutletRef      { id, name, code }
IndentSummary  { id, number, status: DRAFT|SUBMITTED|ACCEPTED|DISPATCHED|RECEIVED|REJECTED|CANCELLED,
                 fromOutlet: OutletRef, toOutlet: OutletRef,
                 toLocation: {id, name|null}, fromLocation: {id, name|null} | null,
                 neededBy, note|null, rejectReason|null, isFranchise: bool, supplyInvoiceNo|null,
                 total: string|null (franchise invoice, after receipt), lineCount: number,
                 createdBy: {id, name|null}, createdAt, submittedAt|null, acceptedAt|null, dispatchedAt|null, receivedAt|null }
IndentDetail   IndentSummary + { subtotal|null, cgst|null, sgst|null, igst|null,   // franchise billing, after receipt
                 lines: IndentLine[] }
IndentLine     { id, stockItemId, name, unit, qtyRequested, qtyApproved|null, qtyDispatched|null, qtyReceived|null,
                 qtyShort|null, unitCost|null (null for franchise requester), unitPrice|null, gstPercent|null,
                 shortReason|null ("DAMAGED"|"SHORT_SHIPPED"|"EXPIRED"|"OTHER"), note|null,
                 onHandFrom: string|null (supplier side only), onHandTo: string }
GET /supply/indents?direction=out|in&status=&from=&to=   -> { data: IndentSummary[] }
GET /supply/indents/suggest?toLocationId=&fromOutletId=  -> { lines: [{ stockItemId, name, unit, onHand, par, qty }] }
GET /supply/board?date=   -> { indents: IndentSummary[], pickList: [{ stockItemId, name, unit, qty, onHand, indents: number }] }
POST /supply/indents  body { fromOutletId, toLocationId, neededBy, note?, lines: [{stockItemId, qty, note?}] }   (PUT: same)
POST .../accept   { lines: [{lineId, qtyApproved}] }      POST .../reject   { reason }
POST .../dispatch { fromLocationId, lines: [{lineId, qty}], note? }
POST .../receive  { lines: [{lineId, qtyReceived, shortReason?, note?}] }       (qty fields: number or numeric string)

Recipe   { id, outputStockItemId, outputName, unit, outputQty, note|null, active: bool,
           batchCost (2dp, from current avg costs), unitCost (6dp),
           lines: [{ id, stockItemId, name, unit, qty, unitCost }] }
GET /supply/recipes -> { data: Recipe[] }      POST/PUT body { outputStockItemId, outputQty, note?, lines: [{stockItemId, qty}], active? } -> Recipe
DELETE /supply/recipes/:id -> { id, active: false }
Batch    { id, number ("PB-0001"), recipeId, outputStockItemId|null, outputName, unit, locationId, locationName|null,
           multiplier (3dp), outputQty, inputs: [{ stockItemId, name, qty, unitCost, cost }], totalCost, unitCost,
           note|null, createdBy: {id, name|null}, createdAt }
GET /supply/production?from=&to= -> { data: Batch[] } (default: today's business day)   GET /supply/production/:id -> Batch
POST /supply/production body { recipeId, locationId, multiplier, inputs?: [{stockItemId, qty}], note? } -> Batch
```

## Requests

- **Planner:** `SupplyModule` imports `AccountingModule`, `ApprovalsModule`, `MultiOutletModule`; nothing imports `SupplyModule`. `AccountingModule` is not edited. Run order: the `/supply` controllers have no `GET /supply/:id` conflict (`suggest` is declared before `:id`).
- **M-D:** franchise receipts against supply invoices can use `Indent.supplyInvoiceNo`, `total`, `isFranchise`, `receivedAt` (status RECEIVED); the franchisor receivable is posted by `:bill` with outlet = supplier (CK), the franchisee payable by `:mirror` with outlet = the franchise. `FranchiseReceipt.indentId` should be validated against `status = RECEIVED` and `total`.
- **M-B:** `StockLedgerService` still needs your auto-86 edits; my diff touches only the movement-type branches, `RESTOCK_TYPES` and the `MovementInput.unitCost` comment.
- **Planner (memory):** nothing user-specific learned.
