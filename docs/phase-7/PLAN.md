# Phase 7 — Accounting: implementation plan

Branch: `phase-7-accounting` (from `main` after PR #11). Builds on Phases 1–6.
ERP spec: `docs/ERP_REQUIREMENTS.md` §1.11:
- chart of accounts (CoA), general ledger (GL), payables (AP) and receivables (AR);
- bank reconciliation, expenses;
- X/Z reports, day lock;
- P&L, Tally/Xero export.

The remaining parts of §1.5 (bills from goods receipts (GRNs), payments to vendors, AP ageing) land here too.

**UI source of truth:** `docs/ui-design/project/Accounting.dc.html` ("Accounting & day close").
- Header: Export to Tally / Xero, X-report (shift), Record expense.
- Tabs: Day close · Expenses · Ledger · Payables · Receivables & house accounts · Bank reconciliation · Chart of
  accounts · P&L.
- The Z-report table: Expected / Counted / Difference per payment method, then voids, discounts, comps and refunds.
- The "Close the day" panel: denomination count, opening float carried forward, a reason for any difference,
  manager PIN, "Lock day & print Z-report".

**Status: READY TO BUILD.** All decisions are in section 6. Nothing blocks the build. Online payments
(Razorpay) remain the last phase, as the owner decided.

---

## What we are building

A **double-entry ledger** that the restaurant's everyday actions post to automatically, so the owner and the
accountant get a P&L and clean books without re-keying anything:

- **Day close (Z):** a lock that freezes the day.
  - The cash drawer is counted by denomination; differences need a reason and a manager PIN.
  - The day's sales post to the ledger as one journal per outlet/day: revenue by account, GST output, payments by
    method, tips, loyalty and deposits used, cash short/over.
  - The day's cost of goods sold (COGS) and wastage post from the stock movements.
- **Purchases:** a posted goods receipt (GRN) creates a **vendor bill** (inventory and input GST against
  payables), with a due date from the vendor's terms. Debit notes reduce it.
  - **Vendor payments** (bank/cash/UPI, full or partial, across bills) settle bills.
  - **AP ageing** shows what's due.
- **Expenses:** categories, paid to, amount, optional GST, paid from (cash drawer / petty cash / bank), receipt
  photo. Each posts a journal.
- **Cash drawer paid-in / paid-out:** records cash going into or out of the drawer outside sales (a cash deposit
  taken for a reservation, petty payouts). Expected cash at close accounts for these. This closes the Phase 6
  deposit-reconciliation gap.
- **House accounts (AR):** approved customers can charge a bill to their account (new payment method
  `HOUSE_ACCOUNT`) up to a credit limit. Statements, settlements and ageing.
- **Bank reconciliation:** import a bank statement CSV and auto-match it to ledger bank lines; match manually what
  remains. Card and UPI settlements clear the card/UPI clearing accounts (the fee difference goes to bank
  charges).
- **Reports and export:** P&L and trial balance for any period; the ledger by account; manual journals for the
  accountant; **Tally XML** and a CSV journal export.

**Exit test (pilot gate):**
1. Accountant persona Riya opens Accounting. The Chart of accounts shows the seeded restaurant chart. She maps
   the tax classes Food → "Food sales", Liquor → "Liquor sales", Beverages → "Beverage sales".
2. Storekeeper posts GRN-0101 from Sunrise Traders (terms 15 days): received ₹11,800 ex-GST plus GST ₹2,124.
   - Payables shows bill BILL-0042 for ₹13,924, due in 15 days.
   - The ledger shows inventory Dr 11,800, GST input Dr 2,124, AP Dr/Cr per vendor Cr 13,924.
   - A debit note of ₹590 on that GRN drops the bill to ₹13,334.
3. Riya pays ₹10,000 by bank (NEFT ref) against BILL-0042, so the bill is partly paid (₹3,334 due). AP ageing
   puts the remainder in 0–30 days.
4. Record expense: Ice supplier ₹1,800, Petty cash, paid from the cash drawer, with a receipt photo. Electricity
   ₹62,400 paid from Bank, receipt missing (flagged "Missing" in the list).
5. Cashier takes a ₹1,500 cash reservation deposit with **paid-in** (reason "Reservation deposit · Arjun N").
   Later, ₹200 paid-out for a courier. The X-report's expected cash includes +1,500 −200 −1,800.
6. Customer "Hotel Grand (corporate)" has a house account with a limit of ₹50,000. A ₹15,500 bill is charged to
   the account (`HOUSE_ACCOUNT` payment). Receivables shows it as outstanding. A ₹15,500 bank settlement next week
   closes it.
7. Day close for Fri 20 Nov:
   - The Z table shows Cash expected ₹38,450 / counted ₹38,120 / −₹330; Card, UPI and House accounts as on the
     board.
   - The denomination count adds up to ₹38,120.
   - Reason "Change given wrongly" + manager PIN → **Lock day & print Z-report**.
   - The ledger gets the sales journal (balanced), a COGS journal and a wastage journal; cash short ₹330 posts
     to "Cash short/over".
   - Editing a 20 Nov expense, or refunding a 20 Nov payment, is now refused with `DAY_LOCKED`.
8. Bank reconciliation: import the bank CSV. The NEFT ₹10,000, the electricity ₹62,400 and the card settlement
   ₹91,610 (EDC ₹92,300 less ₹690 fees) auto-match, and the fee posts to "Bank charges". One unknown line stays
   unmatched for a manual match or a new expense.
9. P&L for 1–30 Nov: food, liquor and beverage sales, COGS, gross margin %, expenses by category, net profit. The
   trial balance has debits equal to credits.
10. Export Nov to Tally XML: it contains Sales, Purchase, Payment, Receipt and Journal vouchers with the mapped
    Tally ledger names. Importing it into Tally works without manual fixes (pilot check with the accountant).

---

## 0. Ground rules (same as Phases 5–6)

1. Edit only the files your workstream owns (section 3). Put cross-workstream needs in your report under
   "Requests".
2. Contracts in section 2 are exact (names, paths, JSON keys, methods, error codes).
3. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can`,
   `@CurrentUser()`, `apiError`, `TenantContext`. Mutations run in `repo.transaction`.
   - Background jobs use `setInterval` (off when `NODE_ENV=test`) with `runAsSystem`.
   - Cross-module calls go through `@Optional()` hook abstractions in a `@Global()` module (pattern:
     `modules/crm/crm-hooks.ts`, `modules/reservations/reservation-hooks.ts`), never direct imports that create
     cycles.
4. **Money:** Prisma `Decimal`, 2-decimal rounding only at the edges, no float arithmetic in services. Every
   journal must balance exactly (Σ debit = Σ credit, to the paisa).
5. Frontend:
   - kit `core/ui/ui.dart`; colours from tokens;
   - repositories: abstract + Http + Mock (`--dart-define=ACCOUNTING_MOCK=true`);
   - every string via ARB with snake_case keys prefixed `acc_` (ta/hi = English copy marked `x-untranslated`);
     don't edit the generated `app_localizations*.dart`;
   - tests: `tester.pump()` after `enterText`;
   - wrap `ListTile`-family widgets that sit on a decorated card in `Material(type: MaterialType.transparency)`;
   - don't put an `AppButton` in a width it can't fit (it never shrinks its label).
6. **Git:** each agent works only in its own worktree on its own `phase7/a-<letter>` branch, created by the
   planner. Commit as you go, never push, and write `docs/phase-7/reports/A-<letter>.md`.
7. **No toolchain in the agent sandbox:** CI is the compiler, and it includes the schema↔migration drift check.
   Read every type you use; write specs and tests anyway.

---

## 1. Reuse map

| Need | Reuse | New |
|---|---|---|
| Day totals | `day-close/day-totals.ts` (`DayFacts`, tax breakdown, payments by method, voids/discounts/refunds), `DayClose` (X/Z) | denomination count, difference reason, PIN, lock, ledger posting |
| Cash expected | `cashExpected` in day totals | + paid-ins − paid-outs − drawer expenses |
| Purchases | `GoodsReceipt` (invoice/received/payable/debit notes, mismatch), `DebitNote`, `Vendor.paymentTermsDays`/`gstin` | `VendorBill`, `VendorPayment` |
| COGS / wastage | `StockMovement` (SALE/WASTAGE with value at avg cost) | daily posting |
| Manager PIN | the approvals / PIN pattern used by voids and tab approvals (`ApprovalsService`, staff PIN verify) | — |
| Customers | `Customer` (Phase 6) | `houseAccount*` fields |
| Payment methods | `PaymentMethod` enum + settle hooks (`CrmHooks`, `ReservationHooks`) | `HOUSE_ACCOUNT`; `AccountingHooks` |
| Receipts / photos | the `uploads` module (GRN invoice photos) | — |

---

## 2. Shared contracts

### 2.1 Data model (owned by A-A) — one migration `20261202100000_accounting`

```prisma
enum AccountType { ASSET LIABILITY EQUITY INCOME EXPENSE }
enum JournalSource { MANUAL DAY_CLOSE COGS WASTAGE BILL DEBIT_NOTE VENDOR_PAYMENT EXPENSE CASH_MOVEMENT HOUSE_SETTLEMENT BANK_MATCH OPENING }
enum BillStatus { OPEN PARTLY_PAID PAID CANCELLED }
enum CashMovementType { PAID_IN PAID_OUT }
enum BankLineStatus { UNMATCHED MATCHED IGNORED }
// PaymentMethod gains: HOUSE_ACCOUNT

model LedgerAccount {
  id         String       @id @default(uuid())
  tenantId   String
  code       String       // "4100"
  name       String       // "Food sales"
  type       AccountType
  parentId   String?      // grouping (headers have isGroup)
  isGroup    Boolean      @default(false)
  systemKey  String?      // stable key the posting engine uses: "CASH", "AP", "GST_OUTPUT_CGST", … (section 2.3)
  tallyName  String?      // ledger name in Tally (export mapping); default = name
  active     Boolean      @default(true)
  createdAt  DateTime     @default(now())
  updatedAt  DateTime     @updatedAt
  @@unique([tenantId, code])
  @@unique([tenantId, systemKey])
  @@index([tenantId, type])
  @@map("ledger_accounts")
}

model JournalEntry {
  id          String        @id @default(uuid())
  tenantId    String
  outletId    String?
  number      String        // "JV-000123" per tenant
  date        DateTime      @db.Date
  source      JournalSource
  sourceId    String?       // dayClose id, bill id, expense id, …
  narration   String
  reversalOfId String?      // set on a reversing entry
  createdById String?
  createdAt   DateTime      @default(now())
  lines       JournalLine[]
  @@unique([tenantId, number])
  @@unique([tenantId, source, sourceId])   // idempotent auto-posting (sourceId null for MANUAL is allowed: Postgres treats nulls as distinct)
  @@index([tenantId, date])
  @@map("journal_entries")
}

model JournalLine {
  id         String       @id @default(uuid())
  entryId    String
  entry      JournalEntry @relation(fields: [entryId], references: [id], onDelete: Cascade)
  tenantId   String
  accountId  String
  debit      Decimal      @db.Decimal(14, 2) @default(0)
  credit     Decimal      @db.Decimal(14, 2) @default(0)
  partyType  String?      // "VENDOR" | "CUSTOMER" (sub-ledger)
  partyId    String?
  memo       String?
  bankLineId String?      // set when reconciled
  @@index([tenantId, accountId])
  @@index([entryId])
  @@index([partyType, partyId])
  @@map("journal_lines")
}

model VendorBill {
  id            String     @id @default(uuid())
  tenantId      String
  outletId      String
  number        String     // "BILL-0042" per tenant
  vendorId      String
  grnId         String?    @unique
  vendorInvoiceNo String?
  billDate      DateTime   @db.Date
  dueDate       DateTime   @db.Date
  taxableValue  Decimal    @db.Decimal(14, 2)
  gstAmount     Decimal    @db.Decimal(14, 2) @default(0)
  total         Decimal    @db.Decimal(14, 2)   // taxable + gst
  debitNotes    Decimal    @db.Decimal(14, 2) @default(0)
  paid          Decimal    @db.Decimal(14, 2) @default(0)
  status        BillStatus @default(OPEN)
  notes         String?
  createdById   String?
  createdAt     DateTime   @default(now())
  updatedAt     DateTime   @updatedAt
  allocations   VendorPaymentAllocation[]
  @@unique([tenantId, number])
  @@index([tenantId, vendorId, status])
  @@index([tenantId, dueDate])
  @@map("vendor_bills")
}

model VendorPayment {
  id          String   @id @default(uuid())
  tenantId    String
  number      String   // "VP-0019"
  vendorId    String
  date        DateTime @db.Date
  amount      Decimal  @db.Decimal(14, 2)
  paidFrom    String   // systemKey of a cash/bank account: "BANK" | "CASH" | "PETTY_CASH"
  mode        String   // "NEFT" | "UPI" | "CHEQUE" | "CASH"
  reference   String?
  createdById String?
  createdAt   DateTime @default(now())
  allocations VendorPaymentAllocation[]
  @@unique([tenantId, number])
  @@map("vendor_payments")
}

model VendorPaymentAllocation {
  paymentId String
  payment   VendorPayment @relation(fields: [paymentId], references: [id], onDelete: Cascade)
  billId    String
  bill      VendorBill    @relation(fields: [billId], references: [id])
  amount    Decimal       @db.Decimal(14, 2)
  @@id([paymentId, billId])
  @@map("vendor_payment_allocations")
}

model Expense {
  id          String   @id @default(uuid())
  tenantId    String
  outletId    String
  date        DateTime @db.Date
  category    String   // key from config expenseCategories
  paidTo      String
  amount      Decimal  @db.Decimal(14, 2)   // total incl. GST
  gstAmount   Decimal  @db.Decimal(14, 2) @default(0)
  paidFrom    String   // "CASH_DRAWER" | "PETTY_CASH" | "BANK"
  reference   String?
  receiptUrl  String?
  notes       String?
  createdById String?
  createdAt   DateTime @default(now())
  updatedAt   DateTime @updatedAt
  deletedAt   DateTime?
  @@index([tenantId, outletId, date])
  @@map("expenses")
}

model CashMovement {
  id          String           @id @default(uuid())
  tenantId    String
  outletId    String
  businessDate DateTime        @db.Date
  type        CashMovementType
  amount      Decimal          @db.Decimal(12, 2)
  reason      String
  counterKey  String?          // systemKey of the other side, e.g. "CUSTOMER_DEPOSITS" for reservation deposits; default "SUSPENSE"
  refType     String?          // "RESERVATION" | null
  refId       String?
  createdById String?
  createdAt   DateTime         @default(now())
  @@index([outletId, businessDate])
  @@map("cash_movements")
}

model HouseAccountEntry {        // AR sub-ledger rows per customer
  id          String   @id @default(uuid())
  tenantId    String
  customerId  String
  date        DateTime @db.Date
  kind        String   // "CHARGE" | "SETTLEMENT" | "ADJUSTMENT"
  amount      Decimal  @db.Decimal(14, 2) // + charge, − settlement
  orderId     String?
  paymentId   String?
  mode        String?  // settlement mode
  reference   String?
  createdById String?
  createdAt   DateTime @default(now())
  @@index([tenantId, customerId, date])
  @@map("house_account_entries")
}

model BankStatementLine {
  id          String         @id @default(uuid())
  tenantId    String
  importId    String         // groups one CSV upload
  accountKey  String         @default("BANK")
  date        DateTime       @db.Date
  description String
  reference   String?
  debit       Decimal        @db.Decimal(14, 2) @default(0)   // money out
  credit      Decimal        @db.Decimal(14, 2) @default(0)   // money in
  balance     Decimal?       @db.Decimal(14, 2)
  status      BankLineStatus @default(UNMATCHED)
  hash        String         // sha256(date|amount|description|reference) for de-duplication
  createdAt   DateTime       @default(now())
  @@unique([tenantId, hash])
  @@index([tenantId, status, date])
  @@map("bank_statement_lines")
}

model AccountingConfig {          // per tenant
  tenantId    String   @id
  config      Json     // AccountingConfigValue (2.2)
  updatedById String?
  updatedAt   DateTime @updatedAt
  @@map("accounting_configs")
}
```

Changes to existing models:
- `Customer` gains `houseAccountEnabled Boolean @default(false)`, `creditLimit Decimal? @db.Decimal(14,2)`,
  `houseBalance Decimal @db.Decimal(14,2) @default(0)`.
- `DayClose` gains:
  - `denominations Json?` (`{ "500": 58, "200": 31, …, "coins": "120.00" }`);
  - `openingFloat Decimal? @db.Decimal(12,2)`;
  - `differenceReason String?`;
  - `lockedAt DateTime?`, `lockedById String?`;
  - `journalId String?`.
- All new models go in the tenant-scoped list, except the child tables without `tenantId`
  (`VendorPaymentAllocation`) — same rule as Phase 6's `ReservationTable`.
- **Permissions (catalog + migration grants, A-A):**
  - `accounting.view` ("Accounting", People & money);
  - `accounting.expenses` ("Expenses & cash movements");
  - `accounting.payables` ("Vendor bills & payments");
  - `accounting.receivables` ("House accounts");
  - `accounting.ledger` ("Ledger, journals, bank & export").
  `reports.view` stays the X/Z key. Day **lock** needs `reports.view` EDIT plus a manager PIN.

| persona | view | expenses | payables | receivables | ledger | reports.view |
|---|---|---|---|---|---|---|
| admin, manager | EDIT | EDIT | EDIT | EDIT | EDIT | (unchanged) |
| **accountant** (new persona) | EDIT | EDIT | EDIT | EDIT | EDIT | VIEW |
| cashier | VIEW | LIMITED (paid-in/out + record expense from the drawer only) | — | LIMITED (charge to an existing house account) | — | (unchanged) |
| storekeeper | VIEW | — | VIEW | — | — | (unchanged) |

  The new `accountant` persona also gets VIEW on `stock.purchaseOrders` and `crm.customers`. Use the real
  catalog/persona structure from `catalog.ts` and the Phase 1 migration.

### 2.2 Config (A-A) — `modules/accounting-config`

```ts
export interface AccountingConfigValue {
  financialYearStartMonth: number;      // 4 (April), 1–12
  revenueAccountByTaxClass: Record<string, string>; // taxClassId → ledger account id (fallback: systemKey SALES_OTHER)
  expenseCategories: { key: string; name: string; accountId: string }[]; // default: utilities, rent, salaries_advance, repairs, petty_cash, marketing, licences, consumables, other
  cardFeeAccountKey: 'BANK_CHARGES';    // fixed
  defaultPaymentTermsDays: number;      // 30 (used when a vendor has none)
  lockRequiresPin: boolean;             // true
  cashDifferenceTolerance: number;      // 0 (₹); above this a reason is required
  tally: { companyName: string; salesVoucherType: string; purchaseVoucherType: string }; // "Sales", "Purchase"
}
```
- `GET /accounting/config` (accounting.view VIEW) and `PUT /accounting/config` (accounting.ledger EDIT): full
  object, validated, defaults merged.
- Seeding a tenant's chart (`AccountingSetupService.ensureChart(tenantId)`) creates the default CoA (2.3) and
  config if missing; it is idempotent and is called by the seed and lazily on first accounting access.

### 2.3 Default chart of accounts and system keys (A-A seeds; A-B posts to them)

| code | name | type | systemKey |
|---|---|---|---|
| 1000 | Current assets (group) | ASSET | — |
| 1010 | Cash in drawer | ASSET | `CASH` |
| 1020 | Petty cash | ASSET | `PETTY_CASH` |
| 1030 | Bank | ASSET | `BANK` |
| 1040 | Card clearing | ASSET | `CARD_CLEARING` |
| 1050 | UPI clearing | ASSET | `UPI_CLEARING` |
| 1060 | House accounts receivable | ASSET | `AR_HOUSE` |
| 1100 | Inventory — liquor | ASSET | `INVENTORY_LIQUOR` |
| 1110 | Inventory — food & other | ASSET | `INVENTORY_OTHER` |
| 1200 | GST input — CGST / SGST / IGST (3 accounts: 1201–1203) | ASSET | `GST_INPUT_CGST`, `GST_INPUT_SGST`, `GST_INPUT_IGST` |
| 1300 | Suspense | ASSET | `SUSPENSE` |
| 2000 | Current liabilities (group) | LIABILITY | — |
| 2010 | Accounts payable | LIABILITY | `AP` |
| 2020 | GST output — CGST / SGST / IGST (2021–2023) | LIABILITY | `GST_OUTPUT_CGST`, `GST_OUTPUT_SGST`, `GST_OUTPUT_IGST` |
| 2030 | Customer deposits | LIABILITY | `CUSTOMER_DEPOSITS` |
| 2040 | Tips payable | LIABILITY | `TIPS_PAYABLE` |
| 2050 | Service charge payable | LIABILITY | `SERVICE_CHARGE` |
| 2060 | Loyalty points liability | LIABILITY | `LOYALTY_LIABILITY` (D-6) |
| 3000 | Owner's equity | EQUITY | `EQUITY` |
| 3010 | Opening balances | EQUITY | `OPENING` |
| 4000 | Income (group) | INCOME | — |
| 4100 | Food sales | INCOME | `SALES_FOOD` |
| 4200 | Liquor sales | INCOME | `SALES_LIQUOR` |
| 4300 | Beverage sales | INCOME | `SALES_BEVERAGE` |
| 4900 | Other sales | INCOME | `SALES_OTHER` |
| 4950 | Discounts given (contra-income, debit) | INCOME | `DISCOUNTS` |
| 4960 | Round-off | INCOME | `ROUND_OFF` |
| 5000 | Cost of goods sold — liquor | EXPENSE | `COGS_LIQUOR` |
| 5010 | Cost of goods sold — food & other | EXPENSE | `COGS_OTHER` |
| 5100 | Wastage | EXPENSE | `WASTAGE` |
| 5200 | Purchase returns / debit notes | EXPENSE | `PURCHASE_RETURNS` |
| 6000 | Operating expenses (group) | EXPENSE | — |
| 6010 | Utilities · 6020 Rent · 6030 Salaries & advances · 6040 Repairs & maintenance · 6050 Petty expenses · 6060 Marketing · 6070 Licences & fees · 6080 Consumables · 6090 Other expenses | EXPENSE | `EXP_<KEY>` |
| 6100 | Bank charges & card fees | EXPENSE | `BANK_CHARGES` |
| 6110 | Cash short / over | EXPENSE | `CASH_SHORT_OVER` |
| 6120 | Loyalty redemptions | EXPENSE | `LOYALTY_EXPENSE` |

### 2.4 Pure logic (A-A) — `modules/accounting/accounting-math.ts`, 100 % spec coverage

- `assertBalanced(lines)`: throws `JOURNAL_UNBALANCED` unless Σdebit = Σcredit (Decimal, 2 dp) and every line has
  exactly one of debit/credit > 0.
- `denominationTotal(denoms: Record<string, number|string>) → Decimal`: notes × face + the coins amount.
- `ageingBuckets(items: {dueDate, outstanding}[], asOf) → {current, d1_30, d31_60, d61_90, d90p}`: days past due
  (not yet due → `current`).
- `allocatePayment(amount, bills: {id, outstanding, dueDate}[], explicit?: {billId, amount}[]) → allocations`:
  explicit first; otherwise oldest due first. Refuse when the amount exceeds the total outstanding
  (`OVERPAYMENT`).
- `splitGst(amount, rateTotal, interState) → {cgst, sgst, igst}`: halves for intra-state (the odd paisa goes to
  CGST); everything in IGST for inter-state.
- `bankMatchScore(bankLine, candidate) → number` (0–100): same amount 50, date within ±3 days 30 (decaying),
  reference/narration token overlap 20. `bestMatches(lines, candidates)` returns one-to-one pairs ≥ 70, greedy by
  score.
- `parseBankCsv(text, mapping?) → rows`. Supported headers:
  - Date, Narration/Description, Ref/Chq No, Withdrawal/Debit, Deposit/Credit, Balance;
  - date formats DD/MM/YYYY, DD-MM-YYYY, YYYY-MM-DD, DD-Mon-YY;
  - amounts with commas.
  Common Indian bank exports (HDFC, ICICI, SBI) are covered by header aliases.
- `plFrom(balances: {account, type, debit, credit}[]) → { income[], cogs[], grossProfit, expenses[], netProfit }`
  and `trialBalance(balances)`.
- `tallyXml(vouchers, config) → string`: Tally ENVELOPE / IMPORTDATA / TALLYMESSAGE with VOUCHER elements:
  - VOUCHERTYPENAME, DATE `YYYYMMDD`, NARRATION, ALLLEDGERENTRIES.LIST with LEDGERNAME, ISDEEMEDPOSITIVE and
    AMOUNT (Tally sign: debit negative);
  - XML-escaped.

### 2.5 Ledger core (A-B) — `modules/accounting`

```ts
// accounting-hooks.ts (@Global module, bound by the service on init; inject @Optional())
export abstract class AccountingHooks {
  /** Throws DAY_LOCKED (409) when businessDate is locked for the outlet. Call before any write that changes a locked day. */
  abstract assertOpen(outletId: string, businessDate: Date): Promise<void>;
  abstract onGrnPosted(tx, grnId: string): Promise<void>;          // creates the VendorBill + BILL journal
  abstract onDebitNote(tx, debitNoteId: string): Promise<void>;    // reduces the bill + DEBIT_NOTE journal
  abstract onDayLocked(tx, dayCloseId: string): Promise<void>;     // DAY_CLOSE + COGS + WASTAGE journals
  abstract onHouseCharge(tx, args: { orderId: string; paymentId: string; customerId: string; amount: Decimal }): Promise<void>; // AR entry (journal comes with day close)
}
export class LedgerService {
  post(tx, { tenantId, outletId?, date, source, sourceId?, narration, lines: { accountKey?: string; accountId?: string; debit?: Decimal; credit?: Decimal; partyType?; partyId?; memo? }[] }): Promise<JournalEntry>; // idempotent on (source, sourceId); assertBalanced; refuses locked dates for non-DAY_CLOSE sources
  reverse(tx, entryId, reason): Promise<JournalEntry>;
}
```

**Posting rules (A-B):**
- **BILL** (GRN posted):
  - Dr inventory (liquor/other by the GRN lines' item category: `isLiquor` via the stock item's tax class or
    category — read Phase 3 stock models) for the taxable value;
  - Dr GST input split per `splitGst` (intra-state when the vendor GSTIN state code = outlet GSTIN state code);
  - Cr AP (party VENDOR).
  - Taxable/GST come from the GRN: `invoiceValue` = taxable; GST = 0 unless the bill is edited (A-C's bill edit
    lets the accountant enter GST from the paper invoice, which re-posts via reverse + post).
- **DEBIT_NOTE:** Dr AP (vendor) / Cr purchase returns.
- **VENDOR_PAYMENT:** Dr AP (vendor) / Cr `paidFrom`.
- **EXPENSE:** Dr the category account (net of GST) + Dr GST input (if any) / Cr the paidFrom account (CASH for
  CASH_DRAWER, PETTY_CASH, BANK). Edit = reverse + post; delete = reverse.
- **CASH_MOVEMENT:** PAID_IN Dr CASH / Cr `counterKey`; PAID_OUT Dr `counterKey` / Cr CASH.
- **DAY_CLOSE** (on lock, one per outlet/day), from the day totals:
  - Cr revenue per tax class (net of item-level discounts, mapped via config), Cr GST output (per the tax
    breakdown), Cr service charge, Cr tips payable;
  - Dr discounts (order-level discounts, if the totals carry them separately — follow `day-totals.ts`);
  - Dr per payment method: CASH, CARD_CLEARING, UPI_CLEARING, AR_HOUSE (HOUSE_ACCOUNT), LOYALTY_EXPENSE (LOYALTY,
    D-6), CUSTOMER_DEPOSITS (reservation deposits applied: payment lines with `RESERVATION_DEPOSIT_REFERENCE`,
    whatever their method);
  - refunds reduce the method's line;
  - round-off to ROUND_OFF;
  - cash difference: counted − expected → CASH_SHORT_OVER vs CASH.
  - The journal must balance. If it can't, post the difference to SUSPENSE and add a warning to the Z response —
    never fail the lock.
- **COGS:** Σ SALE stock movements of the day at their value → Dr COGS_LIQUOR / COGS_OTHER, Cr the matching
  inventory account.
- **WASTAGE:** Σ WASTAGE movements → Dr WASTAGE / Cr inventory.
- **HOUSE_SETTLEMENT:** Dr BANK/CASH/UPI_CLEARING / Cr AR_HOUSE (party CUSTOMER).
- **BANK_MATCH:** settlement of a clearing account: Dr BANK (bank credit amount) + Dr BANK_CHARGES (difference) /
  Cr CARD_CLEARING or UPI_CLEARING (matched amount).
- **Locking:** `assertOpen` is called (via the hooks, `@Optional()`) by:
  - payments create/refund/void for that business date (A-B owns the hook calls in `payments/`, `orders/`
    void paths);
  - expense create/edit/delete (A-C);
  - cash movements (A-C);
  - manual journals dated on a locked day (A-B).
  It is also called by the reservation deposit apply path, which goes through payments.

**Ledger API (A-B):**

| Method & path | Perm | Notes |
|---|---|---|
| `GET /accounting/accounts` | accounting.view VIEW | tree with balances as of `?asOf=` |
| `POST /accounting/accounts` · `PATCH /accounting/accounts/:id` | accounting.ledger EDIT | can't change the type of an account with postings, or deactivate one with a non-zero balance; system accounts can be renamed (incl. `tallyName`), never deleted |
| `GET /accounting/ledger` | VIEW | `?accountId=&from=&to=&partyId=&page=` → lines with a running balance |
| `GET /accounting/journals` · `GET /accounting/journals/:id` | VIEW | list (filters: source, from, to) and detail |
| `POST /accounting/journals` | ledger EDIT | manual journal `{date, narration, lines}`; `JOURNAL_UNBALANCED`, `DAY_LOCKED` |
| `POST /accounting/journals/:id/reverse` | ledger EDIT | `{reason}` |
| `GET /accounting/reports/pl` | VIEW | `?from=&to=&outletId=` → `plFrom` + comparison to the previous period |
| `GET /accounting/reports/trial-balance` | VIEW | `?asOf=` |
| `POST /accounting/opening-balances` | ledger EDIT | one OPENING journal (once per tenant; `OPENING_EXISTS`) |

### 2.6 Payables, expenses, cash movements, house accounts (A-C)

| Method & path | Perm | Notes |
|---|---|---|
| `GET /accounting/bills` | payables VIEW | `?status=&vendorId=&dueBefore=` → `{data:[BillView], ageing}` |
| `GET /accounting/bills/:id` | VIEW | with allocations, debit notes, GRN link |
| `PATCH /accounting/bills/:id` | payables EDIT | `{vendorInvoiceNo?, billDate?, dueDate?, taxableValue?, gstAmount?, notes?}` → re-post (reverse + post) when amounts change; refused if any payment is allocated and the total drops below paid (`BILL_BELOW_PAID`) |
| `POST /accounting/bills` | payables EDIT | manual bill without a GRN (services, rent invoices) `{vendorId, billDate, dueDate?, taxableValue, gstAmount, accountId (expense), vendorInvoiceNo?}` → Dr that account + GST input / Cr AP |
| `POST /accounting/vendor-payments` | payables EDIT | `{vendorId, date, amount, paidFrom, mode, reference?, allocations?}` → `allocatePayment`; `OVERPAYMENT` 400 |
| `GET /accounting/vendor-payments` | VIEW | list |
| `GET /accounting/payables/ageing` | VIEW | per vendor: buckets + total |
| `GET /accounting/expenses` | expenses VIEW | `?from=&to=&category=&outletId=` → `{data, totalsByCategory}` |
| `POST /accounting/expenses` · `PATCH /:id` · `DELETE /:id` | expenses EDIT (LIMITED: only `paidFrom: CASH_DRAWER`, today, own) | receipt upload via the existing uploads module (`receiptUrl`); `DAY_LOCKED` |
| `POST /accounting/cash-movements` | expenses LIMITED+ | `{type, amount, reason, counterKey?, refType?, refId?}` (today's business date, current outlet) |
| `GET /accounting/cash-movements` | VIEW | `?date=` |
| `GET /accounting/house-accounts` | receivables VIEW | customers with a house account: limit, balance, oldest unpaid, ageing |
| `PUT /crm/customers/:id/house-account` | receivables EDIT | `{enabled, creditLimit}` |
| `GET /accounting/house-accounts/:customerId/statement` | VIEW | `?from=&to=` → entries with a running balance (printable) |
| `POST /accounting/house-accounts/:customerId/settlements` | receivables EDIT | `{date, amount, mode: CASH\|BANK\|UPI\|CARD, reference?}` → entry + HOUSE_SETTLEMENT journal |

- **HOUSE_ACCOUNT payment (A-C edits `payments/`):**
  - in settle: the order must have a customer with `houseAccountEnabled`;
  - `houseBalance + amount ≤ creditLimit` (`HOUSE_LIMIT_EXCEEDED` 409; guarded update like the loyalty redeem);
  - writes a CHARGE entry via `AccountingHooks.onHouseCharge`;
  - never opens the drawer.
- **Expected cash** (A-C edits `day-close/day-totals.ts` + its repository facts): `cashExpected += Σ PAID_IN −
  Σ PAID_OUT − Σ expenses paid from CASH_DRAWER` for the business date.
- **Reservation cash deposits:** the reservation deposit endpoint (`POST /reservations/:id/deposit` with method
  CASH) creates a PAID_IN cash movement with `counterKey CUSTOMER_DEPOSITS`, `refType RESERVATION` (A-C edits
  `reservations.service.ts` deposit only, via the optional hooks — add `recordCashIn` to `AccountingHooks` if
  needed and say so). When a deposit is applied on the bill, DAY_CLOSE debits CUSTOMER_DEPOSITS (A-B). Forfeited
  deposits: a no-show with deposit FORFEITED posts Dr CUSTOMER_DEPOSITS / Cr SALES_OTHER (A-C, via the hook).

### 2.7 Day close upgrade, bank reconciliation, export (A-D)

| Method & path | Perm | Notes |
|---|---|---|
| `GET /day-close/z-preview` | reports.view VIEW | `?date=` (default: today's business date) → `{date, status: OPEN\|LOCKED, rows:[{method, expected, counted, difference}], voids:{amount,count}, discounts, comps, refunds, openingFloat, paidIns, paidOuts, drawerExpenses}` |
| `POST /day-close/z-lock` | reports.view EDIT | `{date, denominations, differenceReason?, managerPin, nextOpeningFloat}` → computes counted = `denominationTotal`; reason required when \|difference\| > tolerance (`REASON_REQUIRED`); PIN verified for a user with reports.view EDIT (`PIN_INVALID`); creates/updates the Z `DayClose` with lock fields; calls `AccountingHooks.onDayLocked`; prints the Z report (existing print path). `DAY_LOCKED` if already locked |
| `POST /day-close/:id/unlock` | admin only (`admin.settings` EDIT) + PIN | reverses that day's DAY_CLOSE/COGS/WASTAGE journals; audit log; reason required |
| `POST /accounting/bank/import` | ledger EDIT | multipart CSV (≤ 2 MB) `?accountKey=BANK` → `{imported, duplicates, errors[]}` then auto-match |
| `GET /accounting/bank/lines` | ledger VIEW | `?status=&from=&to=` → lines with the best suggestions `{journalLineId, score, narration}` |
| `POST /accounting/bank/lines/:id/match` | ledger EDIT | `{journalLineIds[]}` (amounts must sum to the bank amount, **or** a single clearing-account match → BANK_MATCH journal for card/UPI settlements with the fee difference) |
| `POST /accounting/bank/lines/:id/unmatch` · `/ignore` | ledger EDIT | — |
| `POST /accounting/bank/lines/:id/create-expense` | ledger EDIT | `{category, paidTo}` → expense paid from BANK, matched |
| `GET /accounting/export/tally` | ledger EDIT | `?from=&to=` → `application/xml` attachment (all journals in range as vouchers: DAY_CLOSE → Sales, BILL → Purchase, VENDOR_PAYMENT → Payment, HOUSE_SETTLEMENT → Receipt, the rest → Journal) |
| `GET /accounting/export/journals.csv` | ledger EDIT | date, number, source, account code, account name, debit, credit, party, narration |

- The day-close upgrade keeps the existing X report and Z behaviour compatible: the existing Z endpoint becomes a
  wrapper or stays for legacy clients; document which.

### 2.8 Frontend (A-E, A-F)

- **Route `/accounting`** (People & money → Accounting; visible with `accounting.view` VIEW or `reports.view`)
  with tabs per the board. The shell screen and tab scaffold are A-E's. Each tab is a public widget with a const
  no-arg constructor:

| Tab | Widget | Owner |
|---|---|---|
| Day close | `DayCloseTab` | A-E |
| Expenses | `ExpensesTab` | A-E |
| Payables | `PayablesTab` | A-E |
| Receivables & house accounts | `ReceivablesTab` | A-E |
| Ledger | `LedgerTab` | A-F |
| Bank reconciliation | `BankReconTab` | A-F |
| Chart of accounts | `ChartOfAccountsTab` | A-F |
| P&L | `ProfitLossTab` | A-F |

  A-E imports A-F's widgets from `features/accounting/presentation/{ledger_tab,bank_recon_tab,chart_tab,
  pl_tab}.dart`; until they're merged, use private placeholders marked `// TODO(planner)`.
- Header actions:
  - **Record expense** (A-E dialog);
  - **X-report (shift)** (A-E; the existing X endpoint, printable);
  - **Export to Tally / Xero** (A-F dialog: date range, Tally XML or CSV, then downloads the file).
- **POS (A-E):**
  - the Pay screen gets a **House account** option when the order's customer has one (shows balance/limit);
  - a **Cash in / out** action on the POS menu (or the cash-drawer screen) for paid-in/paid-out with a reason
    (cashier LIMITED).
- Settings `/settings/accounting` (A-F): AccountingConfigValue, i.e. tax class → revenue account mapping, expense
  categories, terms, tolerance, Tally names.
- Repositories:
  - A-E: `features/accounting/data/accounting_repository.dart` (day close, expenses, payables, receivables, cash
    movements);
  - A-F: `features/accounting/data/ledger_repository.dart` (accounts, ledger, journals, reports, bank, export,
    config).
- Mock mode: `ACCOUNTING_MOCK=true` with the board's figures.

---

## 3. Workstreams

### A-A — Data model, chart, permissions, config, pure logic, seed (backend)
- Owns:
  - `schema.prisma` + migration `20261202100000_accounting`;
  - the permission catalog + the new `accountant` persona + grants (+ frontend `permission_keys.dart`);
  - the tenancy list;
  - `modules/accounting-config/**` (incl. `AccountingSetupService.ensureChart`);
  - `modules/accounting/accounting-math.ts` + spec;
  - the seed.
- Seed:
  - the chart + config for the demo tenant;
  - a user "Riya" with the accountant persona;
  - Sunrise Traders terms 15;
  - one house-account customer "Hotel Grand (corporate)" with a ₹50,000 limit;
  - three expenses matching the board;
  - idempotent.

### A-B — Ledger core and posting engine (backend)
- Owns:
  - `modules/accounting/**` except the math, the payables/expenses/house sub-folders (A-C) and the bank/export
    sub-folders (A-D);
  - `AccountingHooks` + the global module;
  - the posting rules for BILL, DEBIT_NOTE, DAY_CLOSE, COGS, WASTAGE, MANUAL, OPENING;
  - the ledger API;
  - the `assertOpen` calls in `payments/` and the order void/refund paths;
  - the `onGrnPosted` / `onDebitNote` calls in `procurement/`.
- Provides `LedgerService.post/reverse` for A-C and A-D.
- Specs:
  - every posting rule balances (incl. a full day with every payment method, refunds, tips, loyalty, deposits,
    house charges, cash short);
  - idempotency; locked-date refusal; reversal;
  - P&L and trial balance from posted data;
  - opening balances once.

### A-C — Payables, expenses, cash movements, house accounts (backend)
- Owns:
  - `modules/accounting/payables/**`, `expenses/**`, `cash/**`, `receivables/**`;
  - the HOUSE_ACCOUNT handling in `payments/` (comment-marked block);
  - the expected-cash change in `day-close/day-totals.ts` + its facts query;
  - the reservation cash-deposit paid-in and forfeit hooks in `reservations/`;
  - `PUT /crm/customers/:id/house-account` (a small controller in your folder, not in `modules/crm`).
- Uses `LedgerService` from A-B (`modules/accounting/ledger.service.ts`; code against 2.5 and list the import in
  your report).
- Specs: bill from GRN + edit re-post + manual bill; payment allocation (explicit, oldest first, overpayment);
  ageing; expense CRUD and lock; paid-in/out and expected cash; house charge limit (concurrent), settlement,
  statement; deposit paid-in and forfeit.

### A-D — Day close upgrade, bank reconciliation, export (backend)
- Owns:
  - `day-close/**` except `day-totals.ts` (A-C edits that one; coordinate through your reports);
  - `modules/accounting/bank/**`, `modules/accounting/export/**`.
- Specs: z-preview rows; lock with denominations, reason and PIN rules; already locked; unlock reverses; bank CSV
  parsing per bank format + duplicates; auto-match, manual match, clearing settlement with fee, create-expense;
  Tally XML and CSV shape.

### A-E — Accounting screens I + POS (frontend)
- Owns:
  - `features/accounting/**` for the shell screen, `DayCloseTab`, `ExpensesTab`, `PayablesTab`,
    `ReceivablesTab`, the Record expense dialog, the X-report view;
  - `accounting_repository.dart`;
  - the POS House account option + Cash in/out;
  - the nav entry;
  - the router lines for `/accounting`;
  - the `acc_` ARB keys for these (prefix `acc_`).
- Day close follows the board exactly: the Z table, voids/discounts/comps/refunds, the denomination grid with live
  totals, opening float, difference reason chips + note, manager PIN, Lock day & print.
- Widget tests: denomination sum and difference; reason required above tolerance; lock flow; expense form + list
  filter; bill payment with allocation; house settlement; POS house option hidden without an account.

### A-F — Accounting screens II + settings (frontend)
- Owns:
  - `features/accounting/presentation/{ledger_tab,bank_recon_tab,chart_tab,pl_tab}.dart` and their sub-widgets;
  - the Export dialog;
  - `/settings/accounting`;
  - `ledger_repository.dart`;
  - the router line for `/settings/accounting` + its nav entry;
  - `acc_` ARB keys for these (prefix `acc_l_` to avoid clashes with A-E).
- Widget tests: ledger running balance; manual journal balance check; CoA tree add/edit rules; P&L layout with
  margin %; bank import → match/unmatch/create expense; export dialog.

### Planner (integration & QA)
- Merge order A → B → C → D → E → F. Fix the seams (payments, day-close and reservations are hot spots), get CI
  green, write `docs/phase-7/INTEGRATION.md` with the pilot script.

---

## 4. Build order
1. **Wave 1:** A-A alone. Merged and green, including the drift check.
2. **Wave 2 (parallel):** A-B, A-C, A-D, A-E, A-F.
3. **Wave 3:** the planner integrates; failures go back to the owners as fix briefs.

## 5. Non-functional requirements
- Every journal balances to the paisa. The trial balance balances at every point; there's a spec that runs a
  whole demo day through posting.
- Auto-posting is idempotent (re-running a posting for the same source never duplicates). Edits are reverse +
  post, never in-place line edits. Journals are immutable once posted.
- Locked days are immutable for sales, payments, expenses and cash movements. Unlocking is admin-only, audited and
  reverses that day's journals.
- Money: Decimal end to end. Exports use 2 decimals, without thousands separators.
- Privacy: house-account statements show only that customer's entries; bank lines are tenant-scoped.

## 6. Decisions (taken by the planner)

| # | Decision |
|---|---|
| D-1 | Accrual, double-entry, perpetual inventory. Sales post **once per outlet per day at Z lock** (not per bill), which keeps the ledger small and matches how restaurants close books. |
| D-2 | A fixed Indian restaurant chart with stable `systemKey`s; users can rename accounts, add sub-accounts and set Tally names, but never delete or retype system accounts. |
| D-3 | Revenue split by **tax class → revenue account** (Food / Liquor / Beverage / Other), configurable. |
| D-4 | GRN → vendor bill automatically, taxable value from the GRN; GST input entered on the bill from the paper invoice (GRN lines carry no GST). Liquor purchases usually carry no GST (state excise/VAT is in the price). |
| D-5 | Card and UPI go to clearing accounts at day close and clear to Bank on bank reconciliation; the fee difference goes to bank charges. |
| D-6 | Loyalty redemptions are booked as a marketing expense (`LOYALTY_EXPENSE`) when redeemed. No accrual of the points liability this phase (the `LOYALTY_LIABILITY` account exists for later). |
| D-7 | Reservation cash deposits are **paid-in** to the drawer (liability: customer deposits); applied deposits release the liability at day close; forfeited deposits become other sales. This closes the Phase 6 gap. |
| D-8 | House accounts are AR on the customer (Phase 6 profile), with a credit limit and settlements. No interest, no automated reminders this phase. |
| D-9 | Day lock = period lock per outlet/day. Unlock is admin-only with a PIN and a reason, and reverses that day's journals; relocking re-posts. |
| D-10 | Bank reconciliation: CSV import (no bank APIs), with the auto-match threshold at 70. |
| D-11 | Exports: Tally XML vouchers (the accountant imports into Tally Prime) and a generic CSV journal (Xero/Zoho import via their CSV journal templates). No live Tally/Xero sync. |
| D-12 | New **accountant** persona. Cashiers get LIMITED rights: paid-in/out and expenses from the drawer for today only; charging to an existing house account. |
| D-13 | Out of scope: GST return filing (GSTR-1/3B), TDS, fixed assets/depreciation, budgets, multi-currency, payroll postings (HR phase), online payments (last phase). |
