# A-F report: accounting screens II and settings

Branch `phase7/a-f`. No flutter/dart toolchain: nothing was compiled, analysed or run. CI (`gen-l10n`, `analyze`, `test`, `build web`) is the first real check.

## What was built (all under `frontend/lib/features/accounting/` unless noted)
- `data/ledger_models.dart`, `ledger_repository.dart` (abstract `LedgerRepository`, `HttpLedgerRepository`, `ledgerRepositoryProvider`, `ACCOUNTING_MOCK=true` selects the mock), `mock_ledger_repository.dart` (November demo from the board, all reports computed from the same journals), `ledger_providers.dart` (providers, `ledgerClockProvider`, injectable `ledgerCsvPickerProvider` and `ledgerExportSaverProvider`, `refreshLedgerData`).
- `domain/ledger_rules.dart`: paise money parsing/formatting, period presets, running balance, manual journal check, bank match check (exact or single clearing line with fee), margin %, category keys.
- Public widgets with const no-arg constructors: `LedgerTab` (`ledger_tab.dart`), `BankReconTab` (`bank_recon_tab.dart`), `ChartOfAccountsTab` (`chart_tab.dart`), `ProfitLossTab` (`pl_tab.dart`); `showAccountingExportDialog(BuildContext)` (`export_dialog.dart`); `AccountingSettingsScreen` (`accounting_settings_screen.dart`); journal sheet/manual journal/reverse in `journal_dialogs.dart`; `ledger_l10n.dart` (`context.accLedgerL10n`, `ledgerErrorMessage`); `ledger_widgets.dart`.
- Types are all `Ledger*`-prefixed (`LedgerConfig`, `LedgerAccount`, ...) to avoid A-E clashes. A-E can reuse `ledgerConfigProvider` for expense categories.
- Tests in `frontend/test/accounting/`: rules, models + mock, ledger tab (running balance, party filter, paging, journal sheet, reverse, DAY_LOCKED, manual journal balance check), chart tab (tree, add/edit rules, system accounts), P&L (margin, comparison, presets, trial balance), bank (import, match exact/multi/clearing fee, unmatch, ignore, create expense), export dialog, settings.

## Files edited outside `features/accounting/`
- `frontend/lib/core/router/app_router.dart` (import + `/settings/accounting` route, comment-marked).
- `frontend/lib/core/shell/nav_registry.dart` (nav item `accounting-settings`, Settings group, permission `accounting.ledger` VIEW).
- `frontend/test/shell/nav_filter_test.dart` (admin matrix gains `Perm.accountingLedger` so "admin sees every item" holds; one new test).
- `frontend/lib/l10n/app_{en,ta,hi}.arb`: one block of 226 `acc_l_` keys at the end (ta/hi English, `x-untranslated`). Generated `app_localizations*.dart` untouched (stale until gen-l10n).

## Download approach
Reused the existing `FilePicker.platform.saveFile(bytes: ...)` (used for the QR sheet PDF): browser download on web, save sheet on mobile. No new packages. Tests replace it via `ledgerExportSaverProvider`.

## Assumptions about the backend (A-B/A-D please check)
- Money as strings; account `balance` and ledger `balance` are on the account's normal side. `GET /accounting/accounts` may be flat or nested (`children`).
- Ledger response: `{data:[{id (journal line id), journalId, number, date, narration, memo, debit, credit, balance, partyType, partyId, partyName?, bankLineId?}], openingBalance, closingBalance, page, pageSize, total}`.
- Journal detail: `{id, number, date, source, narration, reversalOfId, reversalOfNumber?, reversedById?, lines:[{accountId, accountCode, accountName, debit, credit, memo}]}`.
- P&L: `{from,to,income[],cogs[],expenses[] (rows {code,name,amount}), totalIncome, ..., grossMarginPct?, comparison:{same shape}}`; missing totals are worked out client side.
- Bank lines: `suggestions:[{journalLineId, score, narration, amount|debit|credit, date, accountKey}]` (accountKey `CARD_CLEARING`/`UPI_CLEARING` is what enables the fee match). The manual-match candidate list is built client side from `GET /accounting/ledger` for BANK and the clearing accounts (+/- 15 days), skipping lines with `bankLineId`.
- Error codes I mapped (guesses beyond the contract): `ACCOUNT_CODE_EXISTS`, `SYSTEM_ACCOUNT`, `ACCOUNT_HAS_POSTINGS`, `ACCOUNT_HAS_BALANCE`, `BANK_MATCH_MISMATCH`, `ALREADY_REVERSED`, plus `JOURNAL_UNBALANCED`, `DAY_LOCKED`, `BANK_CSV_UNRECOGNISED`; unknown codes show the server message.

## Decisions
- Ledger party filter is a plain "Party ID" text field (no vendor list API in the contract).
- Tabs scroll themselves when given a bounded height, and lay out as a column when unbounded (`LedgerScroll`), so A-E can embed either way.
- Ledger table at >= 1000 px, cards below; bank lines are cards at every width; P&L uses narrower columns under 520 px.
- Ignored bank lines have no restore action (contract has no endpoint for it).
- No delete anywhere in the chart; system accounts show type read-only.
- Settings nav/permission is `accounting.ledger` (the PUT permission), not `admin.settings`, so the accountant persona can reach it.

## Requests
- Planner: run `flutter gen-l10n`, commit generated files; ARB/router/nav hunks will conflict textually with A-E, keep both.
- A-E: call `showAccountingExportDialog(context)` from the header; embed the four tabs.

## Untested / unsure
Everything is uncompiled. Likeliest CI trouble: generated `AppLocalizations` shapes, dropdown interaction in `pickLedgerOption`, exact finder counts (`findsWidgets` vs one), snackbar text timing after settle, the `ledger_tab` default account picking CASH from the mock, and layout at 400 px.
