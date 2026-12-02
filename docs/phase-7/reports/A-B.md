# A-B report: ledger core, posting engine, hooks, ledger API

## Files
New, all under `backend/src/modules/accounting/`: `accounting-hooks.ts`, `accounting.repository.ts`, `ledger.service.ts`, `posting-rules.ts`, `posting.service.ts`, `chart.service.ts`, `journals.service.ts`, `reports.service.ts`, `ledger.controller.ts`, `accounting.module.ts`, `dto/ledger.dto.ts`, `accounting-test-kit.ts` (in-memory fake repo) and specs `ledger.service`, `posting-rules`, `day-close-posting`, `purchases-posting`, `ledger-api`, `accounting-hooks`.

Edited outside `modules/accounting/` (all in `// Phase 7 A-B` blocks, new `@Optional() accountingHooks` appended last in each constructor so existing specs are unaffected):
- `app.module.ts`: `AccountingModule` right after `AccountingConfigModule`.
- `modules/payments/payments.service.ts`: `assertOpenAt` in `settle` (after the payable-status check), in `refund`, and in `legacyRefund`.
- `modules/orders/orders.service.ts`: `voidItems`, `voidOrder`.
- `modules/tabs/tabs.service.ts`: `voidTab`.
- `modules/procurement/grns.service.ts`: `onGrnPosted` then `onDebitNote` at the end of the post transaction.

## Signatures (what A-C / A-D code against)
```ts
// accounting-hooks.ts  (concrete @Injectable + @Global AccountingHooksModule; unbound = no-op)
class AccountingHooks {
  constructor(@Optional() houseAccounts?: HouseAccountPoster)
  bind(handlers): void;                          // AccountingPostingService does this
  bindHouseAccountPoster(p: HouseAccountPoster): void;   // A-C MUST call this on init (providers are not visible across modules)
  assertOpen(outletId: string, businessDate: Date | string): Promise<void>;   // 409 DAY_LOCKED
  assertOpenAt(outletId: string | null | undefined, at: Date): Promise<void>; // instant -> business date (05:00 cut-off, outlet tz)
  onGrnPosted(tx, grnId: string): Promise<void>;
  onDebitNote(tx, debitNoteId: string): Promise<void>;
  onDayLocked(tx, dayCloseId: string): Promise<DayLockPosting>;
  onHouseCharge(tx, args: { orderId; paymentId; customerId; amount: Decimal }): Promise<void>; // -> HouseAccountPoster, no-op if absent
}
interface DayLockPosting { journalId: string|null; cogsJournalId: string|null; wastageJournalId: string|null; warnings: DayCloseWarning[] }
interface DayCloseWarning { code: 'UNBALANCED_TO_SUSPENSE' | 'TOTALS_MISMATCH'; message: string; amount?: string }
abstract class HouseAccountPoster { abstract onHouseCharge(tx, args: HouseChargeArgs): Promise<void> }
```
`onDayLocked` is typed `void` in the plan; it returns `DayLockPosting` (callers that ignore the result are fine; when unbound it returns an empty result, never `undefined`). A-D: put `warnings` in the Z response.

```ts
// ledger.service.ts  (exported by AccountingModule together with AccountingRepository)
class LedgerService {
  post(tx, { tenantId, outletId?, date: Date|'YYYY-MM-DD', source: JournalSource, sourceId?, narration,
             lines: { accountKey?|accountId?, debit?, credit?, partyType?: 'VENDOR'|'CUSTOMER', partyId?, memo? }[],
             createdById? }): Promise<JournalEntry & { lines }>;
  reverse(tx, entryId, reason, opts?: { date?, createdById? }): Promise<JournalEntry & { lines }>;
  reverseBySource(tx, tenantId, source, sourceId, reason, opts?): Promise<entry | null>;  // null when nothing live
  findBySource(tx, tenantId, source, sourceId): Promise<entry | null>;                    // the live (unreversed) entry
  nextDocNumber(tx, tenantId, 'BILL' | 'VP'): Promise<string>;                            // "BILL-0042" / "VP-0019" (DocumentCounter)
  isLocked(outletId, date, tx?): Promise<boolean>;
  assertDateOpen(tenantId, outletId | null, date, tx?): Promise<void>;
  accountIdOf(tenantId, accountKey, tx?): Promise<string>;
}
export const LOCK_EXEMPT_SOURCES = ['DAY_CLOSE','COGS','WASTAGE','BANK_MATCH'];
export function toLedgerDate(Date|string): Date; dayLockedError(date)
```
Pure helpers for A-C re-posting, in `posting-rules.ts`: `billLines`, `inventorySplit`, `debitNoteLines`, `billStatus`, `isInterState`, `gstStateCode`, `allocateProportional`.

## Behaviour of `post` / `reverse` (specced)
- Idempotent on `(source, sourceId)`: returns the existing entry untouched (no re-validation).
- Resolves `accountKey` via systemKey (cache 60 s per tenant), always re-reads the account rows: refuses group (`ACCOUNT_IS_GROUP`), inactive (`ACCOUNT_INACTIVE`), unknown (`ACCOUNT_NOT_FOUND`), key+id on one line (`JOURNAL_LINE_ACCOUNT`); `assertBalanced`; calls `ensureChart` lazily.
- Lock check (`DAY_LOCKED` 409) for every source except DAY_CLOSE / COGS / WASTAGE / **BANK_MATCH** (planner's decision 1, applies to reversals too). A journal with no outletId is refused when any outlet of the tenant has the date locked.
- Numbering `JV-000001`: max+1 under `pg_advisory_xact_lock` per tenant. A unique violation poisons a Postgres transaction, so retry-on-P2002 is impossible inside the caller's transaction; the lock prevents the clash instead and the unique index stays as the safety net. My own transaction owners (manual journals, reversals, opening balances) additionally retry up to 3 times on a number clash.
- **Reversal (planner's decision 2):** same `source`, `sourceId = ${original.sourceId ?? original.id}#rev-${original.number}`, `reversalOfId = original.id`, lines mirrored, same date unless `opts.date`. Refused: already reversed `ALREADY_REVERSED` 409, reversal of a reversal `JOURNAL_IS_REVERSAL`, a line matched to a bank line `JOURNAL_RECONCILED`.
- **post -> reverse -> post of the same (source, sourceId) creates a NEW entry** (specced). Caveat: the schema's unique index `(tenantId, source, sourceId)` allows one row per pair, so a lookup filter alone cannot do it. `reverse` therefore still **retags the original's sourceId** to `<sourceId>~reversed~<number>`. A-D can drop its own retag workaround; it must not be removed from `reverse`. Consequence: after a reverse, `findBySource` no longer finds the original (use `reversalOfId` to trace).

## Posting rules
- **BILL** (`onGrnPosted`): creates `VendorBill` (number `BILL-nnnn`, taxable = `GoodsReceipt.invoiceValue`, GST 0, due = invoice date (else received date) + vendor terms, config default when terms <= 0) and the journal: Dr `INVENTORY_LIQUOR`/`INVENTORY_OTHER` (taxable split by the GRN lines' invoiced value, `StockItem.isLiquor` flag), Dr GST input (none at GRN time), Cr `AP` (VENDOR). Idempotent per GRN. Zero invoice value: nothing. If the bill date is on a locked day the journal is dated today (the GRN post must not fail) and the bill keeps its date. The schema has no outlet GSTIN, so GST is treated as intra-state unless both state codes are known (`isInterState`).
- **DEBIT_NOTE**: Dr `AP` / Cr `PURCHASE_RETURNS` (as in the plan); adds the amount to the bill's `debitNotes` and recomputes status (`billStatus`). Idempotent per note. Note: with short deliveries the plan credits purchase returns while inventory was debited at the full invoice value; follow-up for the planner if the accountant wants Cr inventory instead.
- **DAY_CLOSE / COGS / WASTAGE** (`onDayLocked`, sourceId = DayClose id, `DayClose.journalId` set):
  - built from the order rows of the business window (the same window and statuses as `computeDayTotals`), their live items per `taxClassId` (net = gross - discountAmount), `Order.taxBreakdown`, payments, `DayClose.cashCounted`/`cashExpected` (falls back to `totals.cashExpected`). `totals.net` is cross-checked (`TOTALS_MISMATCH` warning).
  - Cr revenue per tax class via `revenueAccountByTaxClass` (SALES_OTHER when unmapped or the mapped account is not an active postable INCOME account), Cr GST output per component (CGST, SGST/UTGST, IGST; any other name such as VAT or cess goes to `GST_OUTPUT_IGST` with the name as memo), Cr `SERVICE_CHARGE`, Cr `TIPS_PAYABLE`, round-off to `ROUND_OFF` (signed).
  - Dr per method: CASH, UPI -> UPI_CLEARING, CARD/CREDIT/DEBIT -> CARD_CLEARING, HOUSE_ACCOUNT -> AR_HOUSE per customer (party CUSTOMER), LOYALTY -> LOYALTY_EXPENSE, lines with `RESERVATION_DEPOSIT_REFERENCE` -> CUSTOMER_DEPOSITS whatever the method. Tips are added to the method that took them. `TAB_DEPOSIT_REFERENCE` lines are treated as ordinary cash (day-totals counts them in `cashExpected`).
  - Refunds: the method line is net of refund rows (negative rows, plus positive rows a legacy refund marked REFUNDED); the refund is taken out of that order's own revenue / GST / service buckets proportionally (to the paisa), so revenue and GST output fall with it.
  - Cash difference counted - expected: short = Dr `CASH_SHORT_OVER` / Cr `CASH`; over = reverse.
  - No order-level discount account is posted: the pricing engine only has item-level discounts, so revenue is already net (`DISCOUNTS` stays unused).
  - Unbalanced: residual to `SUSPENSE` plus `UNBALANCED_TO_SUSPENSE` warning, never throws. An empty day posts nothing.
  - COGS: net of SALE + SALE_REVERSAL movement values (`-qty x unitCost`), Dr COGS_LIQUOR/COGS_OTHER / Cr matching inventory. WASTAGE: Dr WASTAGE / Cr inventory. Liquor = `StockItem.isLiquor` (the item's own flag, not the tax class). Negative nets flip sides.
- **MANUAL / OPENING** via the API below. Opening balances use `sourceId = 'OPENING'` (once per tenant, `OPENING_EXISTS`; reversing it frees the slot) and plug any difference into `OPENING` (3010).

## Ledger API (`LedgerController`, no `GET /accounting/:id`)
`GET accounts?asOf&outletId` (tree, natural-side balances, groups roll up) · `POST accounts` · `PATCH accounts/:id` (system accounts: rename/renumber/tally name only; retype only without postings: `ACCOUNT_HAS_POSTINGS`; deactivate only at zero balance: `ACCOUNT_HAS_BALANCE`; system: `ACCOUNT_SYSTEM_PROTECTED`; parent rules `ACCOUNT_PARENT_INVALID`; `ACCOUNT_CODE_EXISTS`) · `GET ledger?accountId&from&to&partyId&outletId&page&limit` (accountId required; group includes sub-accounts; `{account, openingBalance, totalDebit, totalCredit, closingBalance, data[{lineId,entryId,number,date,source,narration,accountId,accountCode,debit,credit,balance,partyType,partyId,memo}], meta}`) · `GET journals` / `journals/:id` · `POST journals` (`{date, narration, outletId?, lines[{accountId, debit|credit, partyType?, partyId?, memo?}]}`) · `POST journals/:id/reverse {reason}` (only MANUAL and OPENING: `JOURNAL_NOT_REVERSIBLE` otherwise; day close = unlock) · `GET reports/pl?from&to&outletId` (P&L fields at top level as strings: `income[] cogs[] grossProfit expenses[] netProfit totalIncome totalCogs totalExpenses grossMarginPct`, plus `previous {from,to,...same}` for the equally long period before, and `comparison {totalIncomePct, grossProfitPct, totalExpensesPct, netProfitPct}` null when the previous figure is 0) · `GET reports/trial-balance?asOf&outletId` · `POST opening-balances {date, lines[{accountId, debit|credit, partyType?, partyId?}]}`.

## Requests / seams for the planner
- A-C: `AccountingHooks.bindHouseAccountPoster(this)` on init. `LedgerService.nextDocNumber(tx, tenantId, 'BILL'|'VP')` shares the `BILL` counter with my GRN bills. To edit a bill / expense: `reverseBySource(...)` then `post(...)` with the same pair.
- **Day-totals / cash expected:** `computeDayTotals` counts every CASH row in `cashExpected`, including a `RESERVATION_DEPOSIT` CASH line, while DAY_CLOSE posts that line to CUSTOMER_DEPOSITS (the cash is booked by the paid-in). Once the reservation cash deposit creates a PAID_IN, A-C must exclude the apply line from `cashExpected` or the drawer shows a false short.
- A-D: call `onDayLocked` inside the lock transaction after the Z DayClose has `lockedAt`, `cashCounted` and `cashExpected` set, and return `warnings`. For unlock: `reverseBySource(tx, tenantId, 'DAY_CLOSE'|'COGS'|'WASTAGE', dayCloseId, reason)` (exempt from the lock), clear `lockedAt`, relock calls `onDayLocked` again and posts new journals.
- Chart: no account for non-GST output taxes (VAT, cess); they land in `GST_OUTPUT_IGST` with a memo.

## Unsure
- Demo seed expenses have no journals (as A-A noted); nothing posts them.
- `assertOpenAt` reads the lock outside the caller's transaction (no snapshot): a Z locking concurrently with a payment can race by one request.
- Payments are compared on `order.createdAt` business date, matching the Z window; a tab opened before a lock and paid after is refused.

## Untested against the real toolchain
No tsc/jest/prisma here. I transpile-checked syntax for every touched file, then ran all six new specs (68 tests) in a throwaway esbuild harness with a BigInt `Decimal` stub, no-op Nest decorators and a jest shim (in /tmp, not committed): all pass. Not exercised: the Prisma repository, controller / DTO validation, Nest DI wiring, `$executeRaw` advisory lock, type checking (`VendorBillUncheckedCreateInput`, groupBy typing, `@Optional()` abstract-class token), the edited payments/orders/tabs/grns code paths.
