# Phase 7, workstream A-E: accounting screens part I and POS changes

Branch `phase7/a-e`. Nothing is pushed. Nothing was compiled or run: this session had no Flutter or Dart toolchain, so CI is the first real check (`flutter gen-l10n`, `analyze`, `test`, `build web`).

## What was built

Under `frontend/lib/features/accounting/`:

- `AccountingScreen` at `/accounting` (`?tab=day-close|expenses|ledger|payables|receivables|bank|chart|pl`) with eight tabs and the Export, X-report and Record expense header actions.
- Day close tab: Z table, denomination count, live difference, reason chips, manager PIN, next opening float, Save count, Lock (with confirm), locked read-only panel, ledger warnings from the lock (`warnings: string[]`, shown after locking), view-only state, and the embedded expenses panel.
- Expenses tab, Record expense dialog (receipt via `POST /stock/uploads`), Payables tab with bill detail and edit, Pay bills dialog (oldest-due-first allocation), Receivables and house accounts tab with statement, settlement, credit limit and add-via-customer-picker.
- X-report dialog on the existing `GET /reports/x`.
- Repository: abstract, Http and Mock (`--dart-define=ACCOUNTING_MOCK=true`, board figures), plus providers, models and pure rules.
- Cash in/out dialog (`POST /accounting/cash-movements`), with a "customer deposit" chip that sends `counterKey: CUSTOMER_DEPOSITS`.
- House account option for the Pay screen.

Outside `features/accounting/`:

- `core/router/app_router.dart`: `/accounting` route.
- `core/shell/nav_registry.dart`: "Accounting" under People & money (`accounting.view` VIEW or `reports.view`).
- `core/shell/mobile_nav.dart`: `accountant` persona.
- `features/pos/data/pos_models.dart`: `HOUSE_ACCOUNT` method and `OrderCustomerInfo.houseAccount`.
- `features/pos/presentation/pay_math.dart`: `planTender(house:)`. House comes off after loyalty and deposit, before cash.
- `features/pos/presentation/pay_screen.dart`: house line, option, lookup and invalidation.
- `features/pos/presentation/pos_screen.dart`: "Cash in / out" button (needs `accounting.expenses` LIMITED).
- `l10n/app_en.arb`, `app_ta.arb`, `app_hi.arb`: one appended `acc_` block. ta and hi are English copies marked `x-untranslated`.
- `test/shell/nav_filter_test.dart`: accounting nav item, cashier and accountant matrices.

Tests are in `frontend/test/accounting/`: rules, models, pay_house, day close, expenses, payables, receivables, shell, cash movement and the Pay screen house option.

## Decisions and deviations

- Tab gating is my choice: Day close needs `reports.view`; Expenses, Payables and Receivables use their own keys at VIEW; Ledger, Bank, Chart and P&L need `accounting.ledger` VIEW. Export needs `accounting.ledger` EDIT.
- Ledger, Bank reconciliation, Chart of accounts and P&L are private placeholders keyed `acc-placeholder-<tab>`, each with a `TODO(planner)` naming the A-F widget. Export is a placeholder dialog (`acc-placeholder-export`) with a TODO for the A-F ExportDialog.
- The X-report is a dialog, not printable (no print mechanism found).
- After a lock the preview is refetched. Lock `warnings` are read from the lock response; `UNBALANCED_TO_SUSPENSE` has a friendly message, other codes show as sent.
- Bill detail JSON beyond `BillView` is parsed tolerantly (guessed: `debitNotes` list, `debitNotesTotal`, `allocations[].payment`).

## Requests for the planner and other workstreams

- A-C or the order view: include `customer.houseAccount {enabled, creditLimit, balance}`. Without it the Pay screen falls back to `GET /accounting/house-accounts`, which a cashier (receivables LIMITED) may get 403 on, hiding the option.
- Receipt upload reuses `POST /stock/uploads`; a cashier without stock permission may be refused.
- Run `flutter gen-l10n`; the generated `app_localizations*.dart` are stale in this worktree.
- Swap in the A-F widgets at the four `TODO(planner)` sites and the Export dialog.

## Unsure or untested

- Everything is uncompiled and the tests never ran. Likely failure spots are widget finders (label text, dropdown taps) and exact money formatting in assertions.
- The Pay screen test assumes Complete payment stays disabled until house plus cash cover the bill.
