# M-F report: Flutter Supply, Franchise and accounting Book

Branch `phase9/m-f`, all code under `frontend/`. No toolchain was available, so nothing was compiled or run; CI is the first compiler. Models were aligned with the M-C and M-D reports.

## What was built

- **Supply screen** (`/supply?tab=requests|incoming|board|production`): Requests (cards, new request with "Suggest from par", submit, cancel, receive with a reason for each short line), Incoming (accept with trimmed quantities, reject with reason, dispatch from a chosen location), Dispatch board (open indents by needed-by date plus the pick list), Production (recipes, record batch with live cost preview). Tabs are gated by `supply.indent`, `supply.dispatch` and `supply.production`; a central kitchen opens on Incoming.
- **Franchise screen** (`/franchise?tab=statements|account`): month preview with an unlocked-days warning (issue is blocked and `DAYS_NOT_CLOSED` is mapped), create draft, issue, void, receipts (against a statement, a supply invoice or on account), statement of account, PDF download.
- **Accounting Book selector** (key `acc-book`): shown above the Ledger and P&L tabs, hidden in franchise sessions. `HttpLedgerRepository` sends `book` on accounts, ledger, P&L, trial balance and export, and omits it for `company`.
- Repositories are abstract, Http and Mock (`--dart-define=SUPPLY_MOCK=true`). The mocks enforce the server rules and error codes. Every string is in the ARBs under `sup_` keys; ta and hi are English copies marked `x-untranslated`. Widget keys start `sup-`, `fr-` or `acc-book`.

## Files

- `frontend/lib/features/supply/{data,domain,presentation}/**`
- `frontend/lib/features/franchise/{data,domain,presentation}/**`
- `frontend/lib/features/accounting/data/accounting_book.dart`, `presentation/book_selector.dart`
- Edited: `accounting/data/ledger_repository.dart`, `accounting/presentation/accounting_screen.dart`, `core/shell/nav_registry.dart`, `core/router/app_router.dart`, `lib/l10n/app_{en,ta,hi}.arb`
- Tests: `test/supply/*` (requests, incoming, board, production, models), `test/franchise/franchise_test.dart`, `test/accounting/book_selector_test.dart`; edited `test/accounting/accounting_test_helpers.dart` (overrides `outletDirectoryProvider`) and `test/shell/nav_filter_test.dart` (`adminMatrix`).

## Routes and nav

`/supply` and `/franchise` in one `// phase 9 M-F` block in `app_router.dart`, and one block in `nav_registry.dart` (Supply under "Menu & stock", Franchise under "People & money").

## JSON aligned with the backend reports

- M-C: nested `fromOutlet`, `toOutlet`, `toLocation`, `fromLocation`, `createdBy`. The flat names are kept as a fallback. Also `{data}` lists, `{lines}` for suggest, `{indents, pickList}` for the board, nullable `unitCost` and `onHandFrom`, and recipe and batch `unit`.
- M-D: statements, receipts (`statementId`/`indentId`), preview (`unlockedDays`, `supplyInvoices`), account (`rows`, `balance`, `openItems`), and `book` only on ledger, P&L, trial balance, accounts and export. Payables and receivables do not send it.
- Error codes mapped to messages: `INDENT_FORBIDDEN`, `NOTHING_TO_DISPATCH`, `EMPTY_INDENT`, `STATEMENT_NOT_DRAFT`, `STATEMENT_NOT_ISSUED`, `STATEMENT_VOID`, `NOTHING_TO_BILL`, `STATEMENT_HAS_RECEIPTS`, `RECEIPT_TARGET_AMBIGUOUS`, `SUPPLY_INVOICE_NOT_FOUND`, `DAYS_NOT_CLOSED`, `AMOUNT_OVER_DUE`, `INVALID_STATUS` and the rest of M-C's list.

## Assumed (not in either report)

- `GET /outlets` returns `kind` and `ownership` (M-D's `/ho/outlets` does; the session does not).
- Optional `GET /supply/suppliers` and `GET /franchise/outlets`; on 404 the app falls back to `GET /outlets`.
- `GET /stock/locations` and `GET /stock/items` (`baseUnit`, `parLevel`, `avgCost`, `isLiquor`) as the existing inventory code uses them.

## Deviations

- Quantities are entered in base units (g, ml, pc) and shown as kg or l from 1000.
- Accept and dispatch are two separate steps in the UI (the server also allows dispatching a SUBMITTED indent).
- The statement detail is a dialog, not a route.
- In mock mode the repositories are shared singletons.
- The ledger tab now has the Book selector above it, so the existing tab layout shifts down a few pixels.

## Requests

- Add outlet `kind` and `ownership` to the session model, and make the central-kitchen persona `homeRoute` `/supply`.
- Add `GET /supply/suppliers` and `GET /franchise/outlets`, because a non-admin's `GET /outlets` returns only their own outlet.
- Planner: merge the three ARB files and regenerate gen-l10n; merge the `// phase 9 M-F` blocks in nav, router and the nav test `adminMatrix`.
- The Book selection is not reset on an outlet switch.
- `supply.indent` realtime events are not wired.
- M-D: payables and house accounts are tenant-wide and not book-scoped (also in M-D's report); the Book selector is not shown on those tabs.
- Outside my folders I edited the files listed under Files.
