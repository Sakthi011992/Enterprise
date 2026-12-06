# M-D report: head office, approvals across outlets, franchise statements, accounting book

Branch `phase9/m-d`. No toolchain was available: nothing was compiled or run, CI is the first compiler. I read every
type I used (Prisma schema, `LedgerService`, `OutletScopeService`, `multi-outlet-math`, `ApprovalsService`,
`day-totals`, `hr-math`), and wrote specs for every rule below.

## What was built

| Area | Files |
|---|---|
| Head office | `modules/ho/{ho.module,ho.controller,ho.service,ho.repository,ho-math,ho-export}.ts`, `dto/ho.dto.ts`, specs `ho.service.spec.ts`, `ho-math.spec.ts` |
| Franchise | `modules/franchise/{franchise.module,franchise.controller,franchise.service,franchise.repository,franchise-math,franchise-pdf.service}.ts`, `dto/franchise.dto.ts`, specs `franchise.service.spec.ts`, `franchise-math.spec.ts`, `franchise-scope.spec.ts`, `franchise-test-kit.ts` |
| Approvals | `ApprovalsService.decideAt(...)`: `decide` is now a thin call to it (no fork); spec cases added to `approvals.service.spec.ts` |
| Books | `modules/accounting/book.ts` (pure), `book.service.ts` (`AccountingBookService`), `book.spec.ts`; `book` threaded through `accounting.repository.ts`, `reports.service.ts`, `chart.service.ts`, `journals.service.ts`, `ledger.controller.ts`, `dto/ledger.dto.ts`, `export/**` |
| Wiring | `app.module.ts`: `HoModule`, `FranchiseModule` after `MultiOutletModule` |

Files touched outside my list (all minimal): `accounting/accounting-test-kit.ts` (the fake repo understands `book`, plus
`ownerships`), `accounting/accounting.module.ts` (provides/exports `AccountingBookService`),
`accounting/export/export.module.ts` (imports `AccountingModule`), `accounting/export/export.service.spec.ts` (third arg
`undefined` in one expectation, one new case).

## Head office (`/ho/*`)

Class-level `@CompanyScope()` + `@Can('ho.view','VIEW')`; `POST /ho/approvals/:id/decide` needs `ho.view` EDIT.
Every `outletIds` (comma-separated) is intersected with `OutletScopeService.hoScope(auth)`; nothing left = 403
`OUTLET_SCOPE`. No `outletIds` = every outlet in scope. Franchise outlets are included when the user has a `UserOutlet`
row there (the UI should pass `outletIds` to exclude them from company totals if it wants to).

Dates are business dates `YYYY-MM-DD`; each outlet applies them in its own timezone (`dayWindow`, 05:00 cut-off).
Default when omitted: today's business date at the caller's current outlet. Errors: `DATE_INVALID`,
`DATE_RANGE_INVALID`, `RANGE_TOO_LONG` (more than 366 days), all 400.

Metric definitions (same as the Z report, `day-totals.ts`): paid order = `PAID | CLOSED | REFUNDED`; `grossSales` =
Σ `subtotal`; `discounts` = Σ `discountTotal`; **`netSales` = gross - discounts** (before tax, no service charge, no
tips); `tax` = Σ `taxAmount`; voids = `VOID` orders (count, Σ `grandTotal`). Split of item net (gross - item discount,
VOIDED lines out): **liquor** = line's tax class `isLiquor`; else **food** when the product's category `ticketKind` is
KOT, **beverage** when BOT, **other** when no category or no product. Labour = Σ (worked hours with unpaid breaks
deducted, from `AttendanceEvent`, via `workedFromEvents`) × `StaffProfile.hourlyCost` for staff with a cost; null when
no staff has a cost, no attendance, or net sales is 0. Aggregation is `aggregate`/`groupBy` per outlet (7 queries per
outlet, all in parallel, never per order); sales by hour and the below-par stock list are single raw SQL queries.

### `GET /ho/outlets?outletIds=`
```json
{ "data": [ { "id": "", "name": "", "code": "", "kind": "OUTLET|CENTRAL_KITCHEN", "ownership": "COMPANY_OWNED|FRANCHISE",
  "timezone": "Asia/Kolkata", "businessDate": "2026-11-20", "dayStatus": "NOT_STARTED|OPEN|LOCKED",
  "openOrders": 4, "occupiedTables": 6, "netSalesToday": "95000.00" } ] }
```
Sorted by name. `dayStatus`: LOCKED = today's Z close is locked; OPEN = a Z exists unlocked or the outlet has any order in
today's window; else NOT_STARTED. `occupiedTables` counts `OCCUPIED` and `BILL_PRINTED`. `openOrders` = `OPEN|SENT|BILLED`.

### `GET /ho/summary?from=&to=&outletIds=`
```json
{ "from": "2026-11-20", "to": "2026-11-20", "compareFrom": "2026-11-19", "compareTo": "2026-11-19",
  "totals": Metrics,
  "outlets": [ { "outletId": "", "name": "", "code": "", "kind": "", "ownership": "", ...Metrics } ] }
Metrics = { "netSales": "95000.00", "grossSales": "100000.00", "tax": "5000.00", "discounts": "5000.00",
  "serviceCharge": "2000.00", "orders": 100, "covers": 250, "perCover": "380.00", "voidCount": 2, "voidAmount": "1200.00",
  "foodSales": "45000.00", "liquorSales": "20000.00", "beverageSales": "30000.00", "otherSales": "0.00",
  "labourPercent": "1.7" | null, "prevNetSales": "80000.00", "changePercent": "18.8" | null }
```
Money is a 2 dp string; `orders`, `covers`, `voidCount` are numbers; `perCover` is "0.00" without covers;
`labourPercent` and `changePercent` have 1 dp (changePercent can be negative, "-10.0") and are null when there is
nothing to compare to. `totals` is recomputed from the sums (perCover, labour %, change %), not averaged. `outlets` is in
`GET /ho/outlets` order.

### `GET /ho/sales-by-hour?date=&outletIds=`
`{ "hours": [0,1,...,23], "series": [ { "outletId": "", "name": "", "values": ["0.00", ... 24 strings] } ] }`.
Net sales (gross - discounts of paid orders) per outlet-local hour of the business day of `date`.

### `GET /ho/top-products?from=&to=&outletIds=&limit=10` (limit 1..50)
`{ "data": [ { "productId": "", "name": "", "categoryName": "Drinks" | null, "qty": 25, "revenue": "9275.00",
"byOutlet": [ { "outletId": "", "qty": 10, "revenue": "3500.00" } ] } ] }`. Ranked by qty, then revenue, then name;
`revenue` is net of item discounts, before tax; `byOutlet` lists only outlets that sold it.

### `GET /ho/day-close?date=&outletIds=`
`{ "data": [ { "outletId": "", "name": "", "status": "NOT_STARTED|OPEN|LOCKED", "cashVariance": "50.00" | null,
"lockedAt": ISO | null, "lockedBy": "Priya" | null } ] }`. `date` defaults to each outlet's own business date today.
`cashVariance` = counted - expected (null without a count).

### `GET /ho/alerts?outletIds=`
`{ "data": [ { "outletId": "", "outletName": "", "kind": "STOCK|DEVICE|APPROVAL|INDENT|DAY", "text": "", "ref": "" | null } ] }`
Sorted APPROVAL, INDENT, DAY, STOCK, DEVICE, then outlet name. `ref`: STOCK stock item id; DEVICE device id; APPROVAL
approval id; INDENT indent id; DAY the date `YYYY-MM-DD`.
- STOCK: top 5 per outlet below par (par > 0), worst shortfall ratio first: "Gravy base is below par: 2000 of 8000 g".
- DEVICE: active device with `lastSeenAt` older than 10 min (never-seen devices are ignored).
- APPROVAL: each pending approval (max 50): "Void approval waiting: <reason>".
- INDENT: SUBMITTED indents. Attributed to the supplier outlet when it is in scope ("Indent IND-0001 from Rooftop bar is
  waiting to be accepted"), else to the requester ("... is waiting for Central kitchen").
- DAY: yesterday's business date has no locked Z and the outlet traded (or a Z exists unlocked).

### `GET /ho/approvals?outletIds=`
`{ "data": [ ApprovalView + { "outletId", "outletName", "requestedByName", "orderNumber": "A-1043" | null } ] }`
where `ApprovalView` is what `/approvals` returns today (`id, type, status, orderId, reason, payload, requestedById,
approverId, createdAt, decidedAt, expiresAt`). PENDING only, newest first, max 100; stale ones are marked EXPIRED first.

### `POST /ho/approvals/:id/decide` body `{ "decision": "APPROVED" | "DECLINED" }`
Same result as `/approvals/:id/decide` (`ApprovalView`). Checks, in order: 404 `APPROVAL_NOT_FOUND`; 403 `OUTLET_SCOPE`
(the approval's outlet is not in the caller's scope); 403 **`APPROVAL_FORBIDDEN`** (no persona at that outlet, or that
persona lacks APPROVE on the key the approval needs: `sales.void` for VOID/REFUND, `sales.discount.give` for DISCOUNT, ...);
409 `APPROVAL_NOT_PENDING`. The audit row carries `viaHeadOffice: true` and the outlet id.

### `GET /ho/export?from=&to=&outletIds=`
`.xlsx` attachment `head-office-<from>-to-<to>.xlsx`, sheets **Summary** (Metric/Value, totals), **Outlets** (one row per
outlet, money as numbers), **Top products** (top 50, one Qty column per outlet code), **Day close** (status at `to`).

## Franchise (`/franchise/*`)

Class-level `@Can('franchise.manage','VIEW')`. **Writes** (preview, create, issue, void, receipts POST) are
`@CompanyScope()` + `franchise.manage` EDIT. **Reads** (list, detail, pdf, receipts list, account) are open to a franchise
session, which only ever sees its own outlet: asking for another outlet is 403 `OUTLET_SCOPE`. A company session sees
the franchise outlets among its `hoScope`.

Royalty base (D-8): Σ over **locked Z closes** of (`totals.gross` - `totals.discounts`) from the agreement start date to
the month end. Every date in that span must have a locked close or it is listed in `unlockedDays` (future dates too, so
the current month cannot be issued). GST % = `MultiOutletConfig.royaltyGstPercent`; CGST+SGST when the franchisee state
(`Outlet.stateCode`, else `gstin[0..2]`) equals `franchisorStateCode`, else IGST. Figures come from `royalty()`.

### Shapes
`StatementFigures` = `{ netSales, royaltyPercent, royaltyAmount, marketingPercent, marketingAmount, gstPercent, cgst, sgst, igst, total }` (all strings, 2 dp).

- `POST /franchise/statements/preview` `{ outletId, month: "2026-11" }` →
  `{ outletId, outletName, month, periodStart, periodEnd, ...StatementFigures, unlockedDays: ["2026-11-29"], supplyInvoices: [ { indentId, number: "SUP-0001", date, total, paid } ] }`.
  `supplyInvoices`: received in the period, plus any still unpaid.
- `POST /franchise/statements` `{ outletId, month }` → `StatementView` (DRAFT, number `FRS-0001`). 409 `STATEMENT_EXISTS`.
- `StatementView` = `{ id, number, outletId, outletName, franchiseeName, month, periodStart, periodEnd, ...StatementFigures, amountPaid, due, status: DRAFT|ISSUED|PAID|VOID, issuedAt: ISO|null, createdAt }`.
- `GET /franchise/statements?outletId=&status=` → `{ data: StatementView[] }` (max 200, newest month first).
- `GET /franchise/statements/:id` → `StatementView + { legalName, gstin, receipts: ReceiptView[] }`.
- `ReceiptView` = `{ id, outletId, statementId|null, indentId|null, date, amount, method, reference|null, createdAt }`.
- `POST /franchise/statements/:id/issue` → `StatementView` (ISSUED). Errors: 409 `STATEMENT_NOT_DRAFT`; 409 **`DAYS_NOT_CLOSED`**
  with `details.dates: string[]`; 409 `NOTHING_TO_BILL` (total 0). It recomputes from the closes, then posts in one transaction:
  `ROYALTY <id>` (outlet null): Dr FRANCHISE_RECEIVABLE total / Cr ROYALTY_INCOME / Cr MARKETING_FEE_INCOME / Cr GST_OUTPUT_CGST, SGST (or IGST);
  `ROYALTY <id>:mirror` (outlet = franchise): Dr EXP_ROYALTY (royalty + marketing) / Dr GST_INPUT_* / Cr FRANCHISOR_PAYABLE total.
  Zero lines (e.g. marketing 0 %) are left out. Dated today's business date, moved to the next date that is open for both outlets (GRN rule).
- `POST /franchise/statements/:id/void` `{ reason? }` → `StatementView` (VOID). Only ISSUED with no receipts (409 `STATEMENT_NOT_ISSUED`,
  `STATEMENT_HAS_RECEIPTS`, `STATEMENT_VOID`); reverses both entries; the row's `month` becomes `"2026-11#void-1"`, freeing the month.
- `GET /franchise/statements/:id/pdf` → attachment `FRS-0001.pdf` (Handlebars + Puppeteer like `invoice-pdf.service.ts`; if Puppeteer is
  unavailable it falls back to the HTML with `Content-Type: text/html` and `.html`, as the invoice does). Franchisor = tenant name;
  franchisee = outlet legal name (else agreement name) and GSTIN; royalty and marketing lines, net sales, CGST/SGST or IGST, total, paid, due, receipts.
- `POST /franchise/receipts` `{ outletId, statementId?, indentId?, date, amount: "117056.00", method: BANK|CASH|UPI, reference? }` →
  `ReceiptView + { statementStatus: "ISSUED"|"PAID"|null }`. At most one of `statementId` / `indentId` (400 `RECEIPT_TARGET_AMBIGUOUS`);
  neither = on account. 409 **`AMOUNT_OVER_DUE`** (`details.due`) when it exceeds what is due on that statement or supply invoice;
  409 `STATEMENT_NOT_ISSUED` (draft/void), 404 `STATEMENT_NOT_FOUND`, 404 `SUPPLY_INVOICE_NOT_FOUND` (the indent must be the outlet's with a `supplyInvoiceNo`).
  Posts `FRANCHISE_RECEIPT <id>` (outlet null): Dr BANK|CASH (UPI -> BANK) / Cr FRANCHISE_RECEIVABLE and `<id>:mirror` (outlet = franchise): Dr FRANCHISOR_PAYABLE / Cr BANK|CASH.
  The statement turns PAID when `amountPaid >= total`.
- `GET /franchise/receipts?outletId=&statementId=` → `{ data: ReceiptView[] }`.
- `GET /franchise/account?outletId=` → `{ outletId, outletName, franchiseeName, rows, balance, openItems }`:
  `rows: [ { id, date, kind: SUPPLY|STATEMENT|RECEIPT, number, debit, credit, balance } ]` in date order (same day: supply, statement, receipt);
  SUPPLY = received indents with `supplyInvoiceNo` (date = receipt business date, number `SUP-0001`, debit = `Indent.total`), STATEMENT = ISSUED/PAID
  statements (date = issue date, debit = total), RECEIPT = credit (number = reference, else `RCPT-<8 chars of id>`). `balance` = what the franchisee owes.
  `openItems: [ { id, kind: SUPPLY|STATEMENT, number, date, total, paid, due } ]` with due > 0 (on-account receipts are not allocated to items).
  `outletId` is required for a company session when more than one franchise outlet is in scope (400 `OUTLET_REQUIRED`); a franchise session always gets its own.

Exit-test numbers are specs: ₹12,40,000 -> 74,400 + 24,800 = 99,200, CGST 8,928 + SGST 8,928, total 1,17,056, both journals line by line;
IGST variant (17,856); `DAYS_NOT_CLOSED`; `STATEMENT_EXISTS`; void reversal + re-create; receipt PAID; `AMOUNT_OVER_DUE`; account with SUP-0001 ₹4,158 still open.

## Books in accounting

`book=company|outlet:<outletId>` (default `company`) on `GET /accounting/accounts`, `/ledger`, `/journals`, `/reports/pl`,
`/reports/trial-balance`, `/export/tally`, `/export/journals.csv`. `GET /accounting/reports/pl` and `/trial-balance` echo
`book` (the effective book, `"company"` or `"outlet:<id>"`). Invalid value = 400 `BOOK_INVALID` (query validation also rejects it);
`outlet:<unknown id>` = 404 `OUTLET_NOT_FOUND`.
- company book = entries with no outlet or whose outlet is not a franchise outlet. Because `JournalEntry.outletId` has no relation, the repository
  filters `OR [outletId null, outletId notIn franchiseOutletIds]` (a bare `notIn` would drop NULL rows).
- **A franchise session is forced to `outlet:<its own outlet>`** whatever it sends (`AccountingBookService.resolve`).
- The legacy `outletId` filter still works inside the chosen book (AND).
- Services take `book?: BookScope` as an extra last argument; without it they behave exactly as before, so existing callers and specs are unchanged.
- `JournalsQueryDto.source` now also accepts `TIP_PAYOUT`, `INTER_OUTLET`, `FRANCHISE_SUPPLY`, `ROYALTY`, `FRANCHISE_RECEIPT`.

## Deviations (and why)

1. **No `book` on receivables, payables, expenses, cash, bank endpoints.** None of them takes an `outletId` or reads journals by outlet today (they work on
   the caller's own outlet or tenant-wide sub-ledgers), so there is nothing to scope; the plan's "takes `outletId`" condition is met by the endpoints listed above. A franchise session
   with `accounting.view` can still list tenant-wide vendor bills / house accounts; see Requests.
2. `ho.view` is checked at class level (VIEW) and `/ho/approvals/:id/decide` overrides to EDIT, as the plan says; `/ho/outlets` is therefore also `@CompanyScope()`.
3. `POST /franchise/statements/preview` is a POST and so is `@CompanyScope()` and EDIT; the statement reads stay open to a franchise session.
4. `DAY` alert and `dayStatus` use "has any order in the window" as the sign that a day started (the schema has no "day started" row).
5. `ho/outlets` returns every outlet in `hoScope` including franchise ones (with `ownership`), not only company outlets.
6. Receipt on a locked date: the journal moves to the next open date (the receipt row keeps the date entered).

## Not done / known gaps

- Nothing was compiled or executed. Likeliest CI trouble: Prisma `groupBy` generics in `ho.repository.ts`; `$queryRaw` column names (`stock_levels`, `stock_locations`, `stock_items`, `orders` and their camelCase columns were taken from the schema `@@map`s).
- Net sales for the royalty base reads `totals.gross` and `totals.discounts` of the saved Z JSON; a Z re-locked after an unlock must have refreshed totals (ZLockService does this today).
- `GET /ho/*` per-outlet queries run in parallel through the pooled Prisma client; with 10 outlets that is about 70 short queries, no per-order loop. Not benchmarked (no database here).

## Requests

- **M-C**: supply invoices are read from `Indent` rows with `supplyInvoiceNo`, `receivedAt` and `total` for `toOutletId = franchise outlet`. `Indent.total` must be set on receipt (it is the invoice total, including GST); `receivedAt` dates the invoice in the statement of account. Franchise receipts against a supply invoice use `indentId` and are capped at `Indent.total`.
- **M-E**: use `/ho/outlets` for the picker's live line; `/ho/approvals` + `/ho/approvals/:id/decide` for the inbox (show `APPROVAL_FORBIDDEN` as "Your role at <outlet> can't approve this"); pass `outletIds` to restrict. Phone chips: `/ho/summary?from=today&to=today`.
- **M-F**: send `book` from the accounting filters; hide the selector in franchise sessions (the server forces it anyway). A franchise session may call `GET /franchise/statements`, `/statements/:id`, `/statements/:id/pdf`, `/receipts`, `/account` without `outletId`.
- **Planner**: payables and house-account lists are tenant-wide and not book-scoped; a franchise session with `accounting.view` can read them. Consider a follow-up (filter `VendorBill.outletId` by the session's outlet for a franchise session).
- **Planner**: `FranchiseScopeGuard` caches ownership 60 s per outlet (M-A); the specs for `FRANCHISE_SCOPE` live in `franchise-scope.spec.ts`.
