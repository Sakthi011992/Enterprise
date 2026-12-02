# Phase 7 — integration notes and pilot test script

Plan: `docs/phase-7/PLAN.md`. Workstream reports: `docs/phase-7/reports/A-A..F.md`. Built by six Sonnet agents
(A-A…A-F) and integrated by the planner. Three of them were cut off by a usage limit mid-build and resumed from
their saved work.

Final CI on PR #12: backend 101 suites / 1,276 tests, Flutter 751 tests, web build OK. Nobody has run it end to
end on devices yet; the pilot script below is that run.

## What landed

| Area | Backend | Frontend |
|---|---|---|
| Data model | `ledger_accounts`, `journal_entries`, `journal_lines`, `vendor_bills`, `vendor_payments`, `vendor_payment_allocations`, `expenses`, `cash_movements`, `house_account_entries`, `bank_statement_lines`, `accounting_configs`; house-account fields on `customers`; lock and count fields on `day_closes`; `PaymentMethod.HOUSE_ACCOUNT` (migration `20261202100000_accounting`) | — |
| Permissions | `accounting.view/expenses/payables/receivables/ledger`; new **accountant** persona; cashier LIMITED; storekeeper VIEW | nav gating, accountant phone tabs |
| Chart and config | default restaurant chart with system keys (`ensureChart`, idempotent), `GET/PUT /accounting/config` | `/settings/accounting` (tax class → revenue account, expense categories, terms, tolerance, Tally names) |
| Ledger engine | `LedgerService.post/reverse/reverseBySource`:<br>• balanced, idempotent on (source, sourceId), journal numbers under an advisory lock<br>• locked days refused except DAY_CLOSE/COGS/WASTAGE/BANK_MATCH<br>• `AccountingHooks` (global): `assertOpen(At)`, `onGrnPosted`, `onDebitNote`, `onDayLocked`, `onHouseCharge` | Ledger tab (running balance, journal sheet, manual journal, reverse), Chart of accounts tab |
| Posting | BILL (GRN → vendor bill), DEBIT_NOTE, DAY_CLOSE (revenue by tax class, GST, service charge, tips, payments by method, deposits, house charges, loyalty, cash short/over, round-off, unbalanced → SUSPENSE with a warning), COGS, WASTAGE, VENDOR_PAYMENT, EXPENSE, CASH_MOVEMENT, HOUSE_SETTLEMENT, BANK_MATCH, MANUAL, OPENING | — |
| Payables | bills (GRN and manual), edit with re-post, vendor payments with allocation (oldest due first), ageing | Payables tab, bill detail and edit, Pay bills |
| Expenses and cash | expenses with receipts, LIMITED cashier rules; paid-in/out; expected cash = sales cash + paid-ins − paid-outs − drawer expenses (applied reservation deposits counted once) | Expenses tab, Record expense dialog, POS **Cash in / out** |
| House accounts | `HOUSE_ACCOUNT` in settle (guarded credit limit), statements, settlements, ageing, `PUT /crm/customers/:id/house-account` | Receivables tab; Pay screen **House account** option |
| Day close | `GET /day-close/z-preview`, `POST /day-close/z-lock` (denominations, reason above tolerance, manager PIN with lockout, next float, ledger posting, returns ledger warnings), `POST /day-close/:id/unlock` (admin + PIN + reason, reverses the day's journals, audited). Legacy `POST /reports/z` kept unchanged (no lock); `z-lock` upgrades its row | Day close tab per the board (Z table, denomination grid, reason chips, PIN, lock and print, warnings), X-report dialog |
| Bank | CSV import (HDFC/ICICI/SBI/generic; duplicates skipped), auto-match ≥ 70, manual match, card/UPI clearing settlement with the fee to bank charges, unmatch, ignore, create expense from a line | Bank reconciliation tab |
| Reports and export | P&L with a comparison period, trial balance; Tally XML (Sales/Purchase/Payment/Receipt/Journal vouchers) and CSV journal export | P&L tab, Export dialog (`tally-<from>-<to>.xml`, `journals-<from>-<to>.csv`) |

## Integration decisions and fixes made by the planner

- **Bank matches ignore the day lock.** Statement lines almost always fall on days that are already locked, and a
  settlement is not a sale.
- **Reversal and re-posting.** A reversal retags the original's sourceId, so posting the same (source, sourceId)
  again after a reverse creates a new entry. Bill and expense edits, day unlock/relock and bank unmatch/rematch all
  rely on this. The duplicate retag workarounds in day close and bank were removed.
- **Reservation cash deposits are counted once.** The cash enters expected cash as a paid-in at booking; the
  deposit line applied on the bill is excluded from expected cash. This closes the Phase 6 reconciliation gap.
- **Z lock warnings.** The Z lock returns ledger warnings (e.g. `UNBALANCED_TO_SUSPENSE`), and the Day close tab
  shows them.
- **Expense edit bug.** Editing an expense's amount could skip re-posting, because the change was detected after
  the row was saved. It is now decided before saving.
- **Accountant phone footer.** It now shows Accounting, Procurement, Customers and Accounting settings. The
  accountant's `reports.view` is VIEW, below the dashboard's LIMITED, so there is no dashboard tab.
- **Merge fixes:**
  - test fakes missing `assertOpenAt`;
  - a riverpod `show AsyncValue` import that hid `.when`;
  - a receivables ageing argument;
  - a tab-bar key that clashed with tab body keys;
  - three overflowing buttons (Lock day & print, the bills Actions column, …);
  - export file names aligned with the backend;
  - ARB files merged as JSON.

## Decisions taken during the build (on top of PLAN section 6)

- The default chart has group accounts 1200 (GST input) and 2020 (GST output) with postable CGST/SGST/IGST
  children.
- A GRN posted onto a locked day books its BILL journal today. The bill keeps its own date.
- There is no outlet GSTIN in the schema, so GST is treated as intra-state unless both state codes are known.
  Bills have an optional `interState` flag.
- VAT and cess go to `GST_OUTPUT_IGST` with the component name as memo; the chart has no account for them.
- Debit notes post Dr AP / Cr purchase returns, as in the plan. Inventory stays at the invoiced value for short
  deliveries.
- UPI/card reservation deposits post to the clearing accounts. Forfeited deposits become other sales.
- Manager PIN for the Z lock: any staff member of the outlet with `reports.view` EDIT, with the Phase 1 lockout
  (3 tries, 5 minutes).
- Journals can be reversed from the ledger only if they are MANUAL or OPENING. Day journals are undone by unlocking
  the day.

## Before running

```bash
cd backend && npx prisma migrate deploy && npx prisma generate && npm run seed
```
The seed adds:
- the chart and config;
- **Riya** (accountant, `riya` / `Accountant@123`, PIN 9051);
- Sunrise Traders (15-day terms);
- Hotel Grand (corporate) with a ₹50,000 house-account limit;
- the board's three expenses.

The seeded expenses have no journals (they reach the books when edited). The demo tenant's opening balances are
empty; enter them once with `POST /accounting/opening-balances` (or a manual journal) before reading the balance
sheet side.

## Pilot test script

The exit test from PLAN.md:

1. Riya → Accounting → Chart of accounts: the default chart. In settings, map tax classes Food → Food sales,
   Liquor → Liquor sales, Beverages → Beverage sales.
2. Storekeeper posts GRN-0101 from Sunrise Traders (₹11,800). Payables shows BILL-xxxx due in 15 days. Edit the
   bill: GST ₹2,124 → total ₹13,924 (the journal is re-posted). A ₹590 debit note → outstanding ₹13,334.
3. Pay ₹10,000 by NEFT against it → partly paid, ₹3,334 in 0–30 days on the ageing report.
4. Record expense: Ice supplier ₹1,800, petty cash, from the cash drawer, with a receipt. Electricity ₹62,400 from
   bank, no receipt → "Missing".
5. POS → Cash in ₹1,500 "Reservation deposit · Arjun N"; Cash out ₹200 courier. The X-report's expected cash
   includes +1,500 −200 −1,800.
6. Hotel Grand: charge a ₹15,500 bill to the house account → Receivables shows it outstanding. Record a ₹15,500
   bank settlement → cleared.
7. Day close: count the drawer by denomination, pick a reason for the difference, enter the manager PIN → Lock day
   & print. The ledger gets the sales, COGS and wastage journals (balanced; any warning is shown). Editing that
   day's expense or refunding its payment → `DAY_LOCKED`.
8. Bank reconciliation: import the bank CSV → NEFT, electricity and the card settlement auto-match (fee → bank
   charges). An unknown line → Create expense.
9. P&L for the month: sales by type, COGS, gross margin %, expenses, net profit. Trial balance: debits = credits.
10. Export the month to Tally XML and import it into Tally Prime with the accountant. Check the ledger names, and
    set Tally names in Chart of accounts where they differ.

## Known gaps

- Refunding a HOUSE_ACCOUNT payment doesn't reduce the house balance; settle it manually for now.
- There is no endpoint to cancel a bill or void a vendor payment, and no edit/delete for cash movements (reverse
  with a manual journal).
- Bank lines created as expenses are written by the bank module directly, not through the expenses service (same
  posting rule).
- Restoring an ignored bank line isn't possible yet.
- The day lock is checked outside the payment transaction, so a payment racing a Z lock can slip through by one
  request.
- No GST returns, TDS, depreciation or payroll postings (PLAN D-13).
- Tamil and Hindi strings are English copies.
- The X-report is a dialog, not printable.
