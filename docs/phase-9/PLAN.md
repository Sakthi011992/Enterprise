# Phase 9 — Multi-outlet: implementation plan

Branch: `phase-9-multi-outlet` from `main` (Phases 1–8 merged). ERP spec: `docs/ERP_REQUIREMENTS.md` §1.12
("central menu/pricing, central kitchen, franchise royalty, consolidated reports", flag `multi_outlet`).

**UI source of truth:**
- `docs/ui-design/project/OutletPicker.dc.html`:
  - outlet cards with live status ("Open since 4:00 pm · 22 tables occupied", "Opens 6:00 pm · day not started");
  - the **All outlets (head office)** card;
  - the role chooser when a person has two personas at an outlet;
  - the empty states ("No outlet access yet", "Only one outlet" is skipped).
- `Main.dc.html`: the header outlet switcher and the dashboard's "Main outlet / All outlets" selector.
- `MobileOwner.dc.html`: owner dashboard chips **Main · Rooftop · All**, needs-approval cards, alerts.
- `FlowView.dc.html`:
  - Owner: "watch performance across outlets and approve exceptions from anywhere";
  - Outlet Admin: "configure one outlet: taxes, printers, tables, screens and staff".
- Screens without a board design (outlet setup wizard, outlet prices, supply, franchise) follow the existing kit and
  the layout of the nearest screen (Inventory for supply, Accounting for franchise statements).

**Status: READY TO BUILD.** All decisions are in section 6. Nothing blocks the build.

---

## What we are building

**Outlets & setup.**
- An outlet is an **outlet** (sells) or a **central kitchen** (produces and supplies). It is **company-owned** or a
  **franchise** with an agreement (franchisee, royalty %, marketing fee %, supply markup %).
- Each outlet has its own legal name, GSTIN and state, used on its invoices.
- **New outlet wizard** that copies setup from an existing outlet: settings, tax, floor, printers and routing, stock
  locations, menu prices and availability, price rules, HR settings, stations and shift templates.

**Central menu, outlet prices.**
- One menu for the business. Each outlet can override a product's or size's **price**, **not list** an item (e.g.
  no liquor at a franchise without a bar licence), and **86** it.
- 86 becomes per outlet: running out at Rooftop no longer hides the item at Main.
- An **Outlet prices** matrix (products × outlets) with inline edits and bulk "+10 % at Rooftop, round to ₹5".

**Central kitchen & inter-outlet supply.**
- Outlets raise **indents** (requests for stock items) to the central kitchen, with "suggest from par".
- The kitchen accepts (or trims) them, sees a **dispatch board** with a combined pick list, and **dispatches**.
- The outlet **receives**, recording shortages with a reason.
- Stock moves out and in on both sides.
- Company outlets move stock at cost through an inter-outlet clearing account. Franchise outlets are **billed** at
  cost + markup with GST (a supply invoice).
- **Production:** the kitchen records batches from production recipes (inputs → a prepared stock item, e.g.
  10 kg gravy base). Its cost comes from the inputs.

**Franchise royalty.**
- A monthly **royalty statement** per franchise outlet: net sales × royalty % + marketing fee %, plus GST 18 %.
- Issuing it posts the franchisor's receivable and income and mirrors the franchisee's expense and payable.
- Receipts are recorded against it. A statement of account lists supply invoices, statements and receipts with a
  running balance.

**Head office.**
- "All outlets" in the outlet picker and header switcher opens a **consolidated dashboard**:
  - totals and per-outlet comparison (net sales, orders, covers, per cover, voids, food/liquor split, labour %,
    change vs the previous period);
  - sales by hour per outlet;
  - top products across outlets;
  - day-close status;
  - alerts;
  - an **approvals inbox for every outlet**.
- Export to Excel. The owner's phone dashboard gets the **Main · Rooftop · All** chips.

**Books per outlet.** Franchise outlets' journals are the franchisee's books. Accounting reports default to the
**company book** (head office + company-owned outlets), or one outlet's book.

**Exit test (pilot gate):**
1. Admin creates **Rooftop bar** (ROOF, company-owned, prefix RTB) copying setup from Main outlet, and **Central
   kitchen** (CK, central kitchen, prefix CKT).
   **Pollachi** (POL, franchise) has legal name Green Valley Hospitality LLP, GSTIN 33AAAAA0000A1Z5 and state 33.
   Its agreement is royalty 6 %, marketing 2 %, supply markup 10 %, and it starts 1 Nov. The seed already has
   these outlets; the test re-creates one to check the wizard.
2. Outlet prices:
   - Rooftop gets cocktails +10 % rounded to ₹5 (preview, then apply): Classic Mojito ₹350 → ₹385.
   - Pollachi doesn't list Spirits, Beer or Cocktails.
   - The POS at Rooftop shows ₹385; Main still ₹350; Pollachi's POS and QR menu show no liquor.
   - 86 Chicken Wings at Rooftop → still available at Main.
3. Indent: Rooftop storekeeper → New request to Central kitchen → Suggest from par adds Gravy base 6 kg and Burger
   patty 40 pc → submit.
   - The CK sees it on the dispatch board.
   - The CK produces 10 kg gravy base from its recipe; stock rises by 10 kg, and its cost is the cost of the
     inputs.
   - It accepts 6 kg + 40 pc, dispatches, and Rooftop receives 6 kg and 38 pc (2 damaged).
   - Stock: CK −6 kg −40 pc; Rooftop +6 kg +38 pc.
   - Journals:
     - dispatch: Dr Inter-outlet clearing / Cr Inventory (CK);
     - receipt: Dr Inventory (ROOF) / Cr clearing for 38 pc + 6 kg;
     - shortage: Dr Wastage (CK) / Cr clearing for 2 pc.
     Clearing nets to 0.
4. Franchise supply: Pollachi requests 20 kg gravy base. Cost is ₹180/kg, so the billed price is ₹198/kg ×
   20 = ₹3,960, plus GST at 5 % intra-state: CGST ₹99 and SGST ₹99, total ₹4,158. The CK dispatches and Pollachi
   receives all 20 kg, which issues supply invoice SUP-0001.
   - Franchisor (CK book): Dr Franchise receivable 4,158 / Cr Supply sales 3,960 / Cr GST output 99 + 99, and
     Dr COGS 3,600 / Cr clearing 3,600.
   - Franchisee (POL book): Dr Inventory 3,960, Dr GST input 99 + 99 / Cr Franchisor payable 4,158.
5. Royalty: November statement for Pollachi.
   - Net sales ₹12,40,000 (locked day closes) → royalty 6 % ₹74,400 + marketing 2 % ₹24,800 = ₹99,200, plus
     GST 18 % intra-state: CGST ₹8,928 and SGST ₹8,928, total **₹1,17,056**.
   - Preview lists any unlocked days; **Issue** is refused with `DAYS_NOT_CLOSED` until they're locked.
   - Issued:
     - franchisor: Dr Franchise receivable 1,17,056 / Cr Royalty income 74,400 / Cr Marketing fee income 24,800 /
       Cr GST output 8,928 + 8,928;
     - franchisee: Dr Royalty & franchise fees 99,200 / Dr GST input 8,928 + 8,928 / Cr Franchisor payable
       1,17,056.
   - Record a receipt of ₹1,17,056 by bank → status PAID. The statement of account shows SUP-0001 ₹4,158 still
     open.
6. Head office: the owner picks **All outlets**:
   - today's totals and the per-outlet table with change vs the previous period;
   - sales by hour for 3 outlets;
   - top products with per-outlet quantities;
   - day-close status;
   - alerts (stock below par at Rooftop, the pending indent).
   A void request raised at Rooftop is approved from the HO inbox without switching outlet. Export .xlsx. On the
   phone, the chips switch Main / Rooftop / All.
7. Books:
   - Accounting → P&L, company book: excludes Pollachi's sales and includes Royalty income.
   - The Pollachi book shows Pollachi's sales and the royalty expense.
   - A user signed in at Pollachi can't open the company book, edit the central menu or open head office
     (`FRANCHISE_SCOPE`).
8. Invoices: a bill at Rooftop gets `RTB/2026/000001`, its own series. Main continues its own series, and Pollachi
   bills carry Green Valley Hospitality LLP and its GSTIN.

---

## 0. Ground rules (as in Phases 5–8)

1. Edit only the files your workstream owns (section 3). Put cross-workstream needs in your report under
   "Requests".
2. Contracts in section 2 are exact (names, paths, JSON keys, methods, error codes).
3. Backend: **controller → service → repository**. Only repositories touch Prisma. Use `@Can`,
   `@CurrentUser()`, `apiError`, `TenantContext`. Mutations run in `repo.transaction`.
   - Cross-module calls go through `@Optional()` hooks in a `@Global()` module (pattern: `crm-hooks.ts`,
     `accounting-hooks.ts`), bound on init.
   - Pass `tenantId` explicitly on creates of models outside `TenantScopedDelegate`.
   - Realtime via `outletEvent(outletId, …)` to **both** outlets of an indent.
4. Dates: per-outlet business dates use the **outlet's** timezone (`businessDateFor`, `zonedInstant`). HO periods
   are business dates (`YYYY-MM-DD`) applied to each outlet in its own timezone.
5. Money: `Decimal`, rounded half-up to 2 dp per line. Journals via `LedgerService.post` (balanced, idempotent on
   (source, sourceId)) and posted like GRNs (`PostingService.onGrnPosted` pattern: a locked date moves to the next
   open date).
6. Frontend:
   - kit `core/ui/ui.dart`; colours from tokens;
   - repositories: abstract + Http + Mock (`--dart-define=MO_MOCK=true` for M-E, `SUPPLY_MOCK=true` for M-F);
   - every string through ARB with snake_case keys, prefix `mo_` (M-E) or `sup_` (M-F); ta/hi = English copies
     marked `x-untranslated`; don't edit the generated `app_localizations*.dart`.
7. **Frontend traps (these failed CI in earlier phases):**
   - `AppButton` never shrinks its label, so never give it a width it can't fit (prefer Wrap or full width; no
     narrow fixed columns for action buttons);
   - wrap `ListTile` family widgets on decorated cards in `Material(type: MaterialType.transparency)`;
   - wide tables need ~1000 px, so use cards below that, and give matrix tests a 1400 px surface;
   - horizontally scrolling tab bars need `ensureVisible` before tapping in tests;
   - tests: `tester.pump()` after `enterText`;
   - helper files import `flutter_test`;
   - don't mutate `const` mock lists;
   - importing riverpod with `show AsyncValue` hides `.when`, so import the whole package;
   - key prefixes must be unique per widget (tab-bar keys ≠ tab-body keys);
   - when a screen depends on data loaded by another provider, react with `ref.listen` when it arrives;
   - in test hosts, never write `results?.add(await showX())`: when `results` is null the await is skipped and the
     dialog never opens;
   - toasts replace each other (`showAppToast` hides the current one), so assert the latest one only.
8. **TypeScript trap:** `Promise.resolve([])` infers `never[]`; write `Promise.resolve([] as Row[])`.
9. **Git:** each agent works only in its own worktree on its own `phase9/m-<letter>` branch (created by the
   planner), commits as it goes, never pushes, and writes `docs/phase-9/reports/M-<letter>.md`.
10. **No toolchain in the agent sandbox:** CI is the compiler (drift check included). Read every type you use;
    write specs and tests anyway. **Commit early and often:** a usage limit can stop you mid-task, and your work is
    only safe once committed.

---

## 1. Reuse map

| Need | Reuse | New |
|---|---|---|
| Outlets, access | `Outlet`, `UserOutlet` (persona per outlet), `POST /auth/switch-outlet`, the outlet picker | outlet kind/ownership/legal fields, `FranchiseAgreement`, the clone-setup service |
| Menu | `Product`, `ProductVariant`, `Combo` (tenant-wide), `PriceRule.outletId`, `GET /menu/pos`, `order-line-resolver.ts`, `guest-menu.service.ts` | `ProductOutlet`, `VariantOutletPrice`, `ComboOutlet` |
| 86 | `POST /products/:id/86`, stock auto-86 in `stock-ledger.service.ts` | moves to `ProductOutlet.is86/auto86` |
| Stock moves | `StockLedgerService.post`, `StockLocation`, `StockLevel.parLevel`, `DocumentNumberRepository.next` | movement types `PRODUCTION_IN/OUT`, `Indent`, `ProductionRecipe`, `ProductionBatch` |
| Ledger | `LedgerService.post/reverse`, chart system keys, `PostingService` open-date logic | 7 accounts, 3 journal sources, the `book` scope |
| Reports | `reports.service.ts` dashboard queries, day closes, HR shifts (labour), `exceljs` | `/ho/*` |
| Approvals | `approvals.service.ts` decide logic | `/ho/approvals` across outlets |
| Invoices | `InvoiceNumberService`, `invoice-pdf.service.ts` | per-outlet series, outlet legal name and GSTIN on the invoice |

---

## 2. Shared contracts

### 2.1 Data model (owned by M-A) — migration `20261212100000_multi_outlet`

```prisma
enum OutletKind { OUTLET CENTRAL_KITCHEN }
enum OutletOwnership { COMPANY_OWNED FRANCHISE }

model Outlet {               // existing; add:
  kind        OutletKind      @default(OUTLET)
  ownership   OutletOwnership @default(COMPANY_OWNED)
  legalName   String?         // printed on invoices; null = tenant name
  gstin       String?         // 15 chars, validated by regex ^[0-9]{2}[A-Z0-9]{13}$
  stateCode   String?         // GST state code "33"; defaults to gstin[0..2] when gstin is set
  phone       String?
  franchise   FranchiseAgreement?
}

model FranchiseAgreement {
  id                  String   @id @default(uuid())
  tenantId            String
  outletId            String   @unique
  franchiseeName      String   // "Green Valley Hospitality LLP"
  contactName         String?
  phone               String?
  email               String?
  startDate           DateTime @db.Date
  royaltyPercent      Decimal  @db.Decimal(5, 2)
  marketingFeePercent Decimal  @db.Decimal(5, 2) @default(0)
  supplyMarkupPercent Decimal  @db.Decimal(5, 2) @default(0)
  active              Boolean  @default(true)
  createdAt           DateTime @default(now())
  updatedAt           DateTime @updatedAt
  @@index([tenantId])
  @@map("franchise_agreements")
}

model ProductOutlet {        // no row = listed, base price, not 86
  productId String
  outletId  String
  tenantId  String
  price     Decimal? @db.Decimal(12, 2) // null = base price
  listed    Boolean  @default(true)
  is86      Boolean  @default(false)
  auto86    Boolean  @default(false)
  updatedAt DateTime @updatedAt
  @@id([productId, outletId])
  @@index([outletId])
  @@map("product_outlets")
}

model VariantOutletPrice {
  variantId String
  outletId  String
  tenantId  String
  price     Decimal  @db.Decimal(12, 2)
  @@id([variantId, outletId])
  @@index([outletId])
  @@map("variant_outlet_prices")
}

model ComboOutlet {
  comboId String
  outletId String
  tenantId String
  price   Decimal? @db.Decimal(12, 2)
  listed  Boolean  @default(true)
  @@id([comboId, outletId])
  @@map("combo_outlets")
}
```

**Product.is86 / Product.auto86 are dropped.** The migration first copies `is86 = true` rows into
`ProductOutlet(is86 = true, auto86 = <auto86>)` for **every** active outlet of the tenant. All FKs cascade on delete
of the product/variant/combo/outlet.

```prisma
enum IndentStatus { DRAFT SUBMITTED ACCEPTED DISPATCHED RECEIVED REJECTED CANCELLED }

model Indent {
  id               String       @id @default(uuid())
  tenantId         String
  number           String       // "IND-0001" per tenant (DocumentNumberRepository key "IND")
  fromOutletId     String       // supplier (usually the central kitchen)
  toOutletId       String       // requester
  toLocationId     String       // receiving StockLocation (belongs to toOutlet)
  fromLocationId   String?      // set on dispatch (belongs to fromOutlet)
  status           IndentStatus @default(DRAFT)
  neededBy         DateTime     @db.Date
  note             String?
  rejectReason     String?
  isFranchise      Boolean      @default(false) // snapshot: toOutlet.ownership == FRANCHISE at submit
  supplyInvoiceNo  String?      // "SUP-0001" (key "SUP"), set on receipt when isFranchise
  subtotal         Decimal?     @db.Decimal(14, 2) // franchise billing, set on receipt
  cgst             Decimal?     @db.Decimal(14, 2)
  sgst             Decimal?     @db.Decimal(14, 2)
  igst             Decimal?     @db.Decimal(14, 2)
  total            Decimal?     @db.Decimal(14, 2)
  createdById      String
  submittedAt      DateTime?
  acceptedAt       DateTime?
  acceptedById     String?
  dispatchedAt     DateTime?
  dispatchedById   String?
  receivedAt       DateTime?
  receivedById     String?
  createdAt        DateTime     @default(now())
  updatedAt        DateTime     @updatedAt
  lines            IndentLine[]
  @@unique([tenantId, number])
  @@index([fromOutletId, status])
  @@index([toOutletId, status])
  @@map("indents")
}

model IndentLine {
  id            String   @id @default(uuid())
  indentId      String   // cascade
  stockItemId   String
  qtyRequested  Decimal  @db.Decimal(14, 3) // base units
  qtyApproved   Decimal? @db.Decimal(14, 3)
  qtyDispatched Decimal? @db.Decimal(14, 3)
  qtyReceived   Decimal? @db.Decimal(14, 3)
  unitCost      Decimal? @db.Decimal(14, 6) // ₹ per base unit, avgCost snapshot at dispatch
  unitPrice     Decimal? @db.Decimal(14, 6) // franchise: unitCost × (1 + markup%); company: = unitCost
  gstPercent    Decimal? @db.Decimal(5, 2)  // franchise only
  shortReason   String?  // "DAMAGED" | "SHORT_SHIPPED" | "EXPIRED" | "OTHER"
  note          String?
  @@index([indentId])
  @@map("indent_lines")
}

model ProductionRecipe {
  id                String   @id @default(uuid())
  tenantId          String
  outputStockItemId String
  outputQty         Decimal  @db.Decimal(14, 3) // base units made by one batch
  note              String?
  active            Boolean  @default(true)
  createdAt         DateTime @default(now())
  updatedAt         DateTime @updatedAt
  lines             ProductionRecipeLine[]
  @@unique([tenantId, outputStockItemId])
  @@map("production_recipes")
}

model ProductionRecipeLine {
  id          String  @id @default(uuid())
  recipeId    String  // cascade
  stockItemId String
  qty         Decimal @db.Decimal(14, 3) // base units per batch
  @@map("production_recipe_lines")
}

model ProductionBatch {
  id           String   @id @default(uuid())
  tenantId     String
  outletId     String
  locationId   String
  number       String   // "PB-0001" (key "PB")
  recipeId     String
  multiplier   Decimal  @db.Decimal(10, 3) // batches made
  outputQty    Decimal  @db.Decimal(14, 3)
  inputs       Json     // [{stockItemId, name, qty, unitCost, cost}] actually consumed
  totalCost    Decimal  @db.Decimal(14, 2)
  unitCost     Decimal  @db.Decimal(14, 6)
  note         String?
  createdById  String
  createdAt    DateTime @default(now())
  @@unique([tenantId, number])
  @@index([outletId, createdAt])
  @@map("production_batches")
}

enum FranchiseStatementStatus { DRAFT ISSUED PAID VOID }

model FranchiseStatement {
  id               String   @id @default(uuid())
  tenantId         String
  outletId         String   // the franchise outlet
  number           String   // "FRS-0001" (key "FRS")
  month            String   // "2026-11"
  periodStart      DateTime @db.Date
  periodEnd        DateTime @db.Date
  netSales         Decimal  @db.Decimal(14, 2)
  royaltyPercent   Decimal  @db.Decimal(5, 2)
  royaltyAmount    Decimal  @db.Decimal(14, 2)
  marketingPercent Decimal  @db.Decimal(5, 2)
  marketingAmount  Decimal  @db.Decimal(14, 2)
  gstPercent       Decimal  @db.Decimal(5, 2) // 18
  cgst             Decimal  @db.Decimal(14, 2)
  sgst             Decimal  @db.Decimal(14, 2)
  igst             Decimal  @db.Decimal(14, 2)
  total            Decimal  @db.Decimal(14, 2)
  amountPaid       Decimal  @db.Decimal(14, 2) @default(0)
  status           FranchiseStatementStatus @default(DRAFT)
  issuedAt         DateTime?
  issuedById       String?
  createdAt        DateTime @default(now())
  updatedAt        DateTime @updatedAt
  receipts         FranchiseReceipt[]
  @@unique([tenantId, number])
  @@unique([outletId, month])   // one live statement per month; a VOID one is renamed month "2026-11#void-<n>"
  @@map("franchise_statements")
}

model FranchiseReceipt {
  id          String   @id @default(uuid())
  tenantId    String
  outletId    String
  statementId String?  // null = on account (e.g. against supply invoices)
  indentId    String?  // supply invoice paid
  date        DateTime @db.Date
  amount      Decimal  @db.Decimal(14, 2)
  method      String   // "BANK" | "CASH" | "UPI"
  reference   String?
  createdById String
  createdAt   DateTime @default(now())
  @@index([outletId, date])
  @@map("franchise_receipts")
}

model MultiOutletConfig {   // one row per tenant
  tenantId                    String  @id
  franchisorStateCode         String  @default("33") // decides CGST+SGST vs IGST on royalty and supplies
  royaltyGstPercent           Decimal @db.Decimal(5, 2) @default(18)
  defaultSupplyGstPercent     Decimal @db.Decimal(5, 2) @default(5)
  allowLiquorInterOutlet      Boolean @default(false) // company outlets only; never to franchises
  updatedAt                   DateTime @updatedAt
  @@map("multi_outlet_configs")
}
```

- `StockItem` gains `supplyGstPercent Decimal? @db.Decimal(5,2)`: GST on supplies to franchises; null means
  `defaultSupplyGstPercent`.
- `StockMovementType` gains `PRODUCTION_IN` and `PRODUCTION_OUT`.
- `JournalSource` gains `INTER_OUTLET`, `FRANCHISE_SUPPLY`, `ROYALTY` and `FRANCHISE_RECEIPT`.

**Invoice series per outlet (fixes a real bug).** Today one `InvoiceCounter` per country profile and period is
shared by every outlet and tenant, so each outlet's series has gaps.
- `InvoiceCounter` gains `seriesKey String @default("")`; the unique becomes
  `(countryProfileId, seriesKey, periodKey)`.
- `Invoice` gains `seriesKey String @default("")`; `invoiceNumber` stops being globally unique, and
  `@@unique([seriesKey, invoiceNumber])` replaces it.
- `seriesKey = "<tenantId>:<invoicePrefix>"` (integration change: outlets that still share a prefix share a series).
- The migration:
  - backfills `Invoice.seriesKey` from the order's tenant/outlet (`"<tenantId>:legacy"` when the order has no
    outlet);
  - seeds a counter per (outlet series, existing period) with `lastSeq` = the old shared counter's value, so no
    number already issued can repeat.

**Chart additions** (`default-chart.ts` + migration insert for existing tenants, same as Phase 8):

| Code | Name | Type | systemKey |
|---|---|---|---|
| 1070 | Franchise receivable | ASSET | FRANCHISE_RECEIVABLE |
| 1150 | Inter-outlet clearing | ASSET | INTER_OUTLET_CLEARING |
| 2080 | Franchisor payable | LIABILITY | FRANCHISOR_PAYABLE |
| 4980 | Royalty income | INCOME | ROYALTY_INCOME |
| 4985 | Franchise marketing fee income | INCOME | MARKETING_FEE_INCOME |
| 4990 | Supply sales to franchisees | INCOME | SUPPLY_SALES |
| 6130 | Royalty & franchise fees | EXPENSE | EXP_ROYALTY |

If a code is taken in a tenant, the migration uses the next free code in the same hundred and reports it. Posting
code looks accounts up by systemKey only.

### 2.2 Permissions, personas, scope guard (M-A)

New keys (`common/permissions/catalog.ts`, group in brackets):

| Key | Group | Levels used | Granted by default |
|---|---|---|---|
| `outlets.manage` | Admin | EDIT | admin |
| `menu.central` | Menu & stock | EDIT | every persona that today has `menu.edit` EDIT (keeps current behaviour) |
| `ho.view` | Reports | VIEW = dashboard; EDIT = also approve from HO | admin EDIT, accountant VIEW |
| `supply.indent` | Menu & stock | VIEW / EDIT | admin, manager, storekeeper EDIT; chef VIEW |
| `supply.dispatch` | Menu & stock | EDIT | admin, manager, storekeeper |
| `supply.production` | Menu & stock | EDIT | admin, manager, storekeeper, chef |
| `franchise.manage` | People & money | VIEW / EDIT | admin EDIT, accountant EDIT |

- The migration grants these to existing personas by the same rules.
- New persona **`outletadmin`** ("Outlet admin"): the admin grants **minus** `outlets.manage`, `ho.view`,
  `franchise.manage`, `menu.central` and every `accounting.*` key.
- Frontend `Perm` constants are added by M-A.

**Franchise scope.** `common/guards/franchise-scope.guard.ts` exports the decorator `@CompanyScope()`.
- On a route with it, the request is refused with **403 `FRANCHISE_SCOPE`** ("Signed in at a franchise outlet, you
  can only work on that outlet.") when the caller's current outlet has `ownership = FRANCHISE`.
- Ownership is cached per outlet for 60 s and cleared by `OutletsService` on update.
- Used on:
  - central menu writes;
  - outlet management;
  - `/ho/*`;
  - franchise statement writes;
  - the company book in accounting.

**Which outlets a person can see at head office** (`hoScope(auth)`, M-A in `common/tenancy/outlet-scope.ts`): the
active outlets where the user has a `UserOutlet` row. Every endpoint taking `outletIds` intersects with this set.
An empty or invalid intersection gives 403 `OUTLET_SCOPE`.

**Book membership** (`isCompanyBook`):
- a journal entry is in the **company book** when `outletId` is null or the outlet is `COMPANY_OWNED`;
- `book=outlet:<id>` selects one outlet's entries.

### 2.3 Pure logic (M-A) — `modules/multi-outlet/multi-outlet-math.ts`, 100 % spec coverage

```ts
effectivePrice(base: Decimal, override: Decimal | null): Decimal
adjustPrice(price: Decimal, percent: Decimal, rounding: 'NONE'|'NEAREST_1'|'NEAREST_5'|'NEAREST_10'): Decimal  // half-up to the step; never below 0
gstSplit(amount: Decimal, percent: Decimal, fromState: string, toState: string | null): { cgst; sgst; igst }    // null/same state → CGST+SGST halves (each rounded, the odd paisa to SGST); else IGST
supplyLine(qty, unitCost, markupPercent, gstPercent, fromState, toState): { cost; price; unitPrice; cgst; sgst; igst; total }
shortage(dispatched, received): { short: Decimal; excess: Decimal }   // received > dispatched → RECEIVE_MORE_THAN_DISPATCHED upstream
royalty(netSales, royaltyPct, marketingPct, gstPct, fromState, toState): { royalty; marketing; base; cgst; sgst; igst; total }
monthRange(month: 'YYYY-MM'): { from: 'YYYY-MM-DD'; to: 'YYYY-MM-DD' }
previousPeriod(from, to): { from; to }               // same length immediately before
changePercent(cur: Decimal, prev: Decimal): Decimal | null  // null when prev = 0; 1 dp
consolidate<T extends Record<string, Decimal|number>>(rows: T[], keys: (keyof T)[]): T   // sums
productionCost(inputs: {qty, unitCost}[], outputQty): { totalCost; unitCost }
suggestFromPar(onHand, par): Decimal                  // max(0, par − onHand), 0 when par = 0
isCompanyBook(ownership: OutletOwnership | null): boolean
```

Worked numbers from the exit test must be specs: 350 + 10 % → 385 (NEAREST_5); supply 20 × 180 × 1.10 = 3,960, GST
5 % 99 + 99; royalty 12,40,000 → 74,400 + 24,800, GST 8,928 + 8,928, total 1,17,056; an inter-state case (IGST).

### 2.4 Outlets & central menu (M-B) — `modules/outlets/**`, `modules/menu-outlets/**` (new), the 86 refactor

**Outlets** (`outlets.manage`, `@CompanyScope()` on writes; `GET` stays as today plus new fields):
- `GET /outlets` → each outlet as today plus `kind`, `ownership`, `legalName`, `gstin`, `stateCode`, `phone`,
  `invoicePrefix`, `franchise` (agreement or null), `counts: { users, tables, devices }`.
- `POST /outlets` body: today's fields plus `kind?`, `ownership?`, `legalName?`, `gstin?`, `stateCode?`, `phone?`,
  `invoicePrefix` (required, 1–8 `[A-Z0-9]`), `franchise?` (required when ownership = FRANCHISE), and
  `cloneFrom?: { outletId, parts: CloneSetupPart[] }`.
  - `CloneSetupPart` = `settings | tax | floor | printers | stockLocations | menu | priceRules | hrConfig |
    stations | shiftTemplates`.
  - Creates the outlet, `OutletSettings` (prefix), and `UserOutlet` rows for every user who holds the `admin`
    persona at any outlet. Then it clones the chosen parts in one transaction.
  - Returns `{ outlet, cloned: { [part]: number } }`.
  - Clone rules:
    - floor copies areas and tables, with fresh ids and the same names;
    - printers copies printer rows marked offline and station routes;
    - stock locations copies the locations and par levels, with on-hand 0;
    - menu copies `ProductOutlet` / `VariantOutletPrice` / `ComboOutlet` rows with `is86 = false`;
    - price rules copies the outlet's own rules;
    - HR copies `HrConfig`, stations and shift templates.
    - Devices, users, stock, orders and journals are never copied.
- `PATCH /outlets/:id` the same fields (not `cloneFrom`). Errors:
  - `OWNERSHIP_LOCKED` (409) when `ownership` changes on an outlet with any journal entry;
  - `INVOICE_PREFIX_TAKEN` (409, also on create and in outlet-settings) when another outlet of the tenant uses the
    prefix;
  - `GSTIN_INVALID` (400);
  - `FRANCHISE_TERMS_REQUIRED` (400).
- `PUT /outlets/:id/franchise` body `FranchiseAgreement` fields → upsert (ownership must be FRANCHISE).
- Invoices: the payment → invoice path passes `seriesKey` and uses the outlet's `legalName`/`gstin` (tenant name
  when null) in the invoice header and PDF.

**Central menu writes** (products, variants, categories, combos, modifiers; create / update / delete / import):
require `menu.central` EDIT **and** `@CompanyScope()`. Product create accepts optional `notListedAt: string[]`
(outlet ids) → `ProductOutlet(listed = false)` rows.

**Outlet menu** (`modules/menu-outlets`):
- `GET /menu/outlet-prices?outletIds=a,b&categoryId=&search=` (`menu.edit` VIEW) →
  `{ outlets: [{id, name, code}], rows: [{ productId, name, categoryId, categoryName, basePrice, cells: [{ outletId, price: string|null, listed, is86 }], variants: [{ variantId, name, basePrice, cells: [{ outletId, price: string|null }] }] }] }`.
  Combos come in a `combos` array with the same cell shape (no is86).
- `PUT /menu/outlet-prices` body
  `{ changes: [{ outletId, productId?, variantId?, comboId?, price?: string|null, listed?: boolean }] }` →
  `{ updated: n }`.
  - Callers with `menu.central` can change any outlet in `hoScope`. Others (`menu.edit` EDIT) only their current
    outlet; anything else gives 403 `OUTLET_SCOPE`.
  - `price: null` clears the override. Audited `menu.outletPrice`.
  - Emits `menu.updated` to each outlet touched.
- `POST /menu/outlet-prices/bulk` body
  `{ outletId, categoryIds?: string[], productIds?: string[], mode: 'PERCENT'|'CLEAR', percent?: string, rounding?: 'NONE'|'NEAREST_1'|'NEAREST_5'|'NEAREST_10', dryRun: boolean }`
  → `{ changes: [{ productId, variantId: string|null, name, from: string, to: string|null }] }`.
  - `PERCENT` applies to the **base** price (not a previous override).
  - Writes when `dryRun = false`.
- **Effective menu everywhere:**
  - `GET /menu/pos`, the guest/QR menu and the order-line resolver use the outlet's price;
  - unlisted products and combos are left out of menus and refused with `ITEM_UNAVAILABLE` when ordered;
  - an unlisted combo or a combo containing an unlisted product is `COMBO_UNAVAILABLE`.
  - `price` in `GET /menu/pos` = the outlet's effective price, plus a new `basePrice`.
- **86 per outlet:** `POST /products/:id/86` acts on the current outlet's `ProductOutlet`. Its response shape and
  event are unchanged.
  - Stock auto-86 and auto-un-86 in `stock-ledger.service.ts` set and clear `ProductOutlet.is86/auto86` for the
    outlet whose stock moved.
  - Every reader of `product.is86` switches to the outlet row: the menu, guest menu, resolver, combos, products
    list (`is86` for the current outlet) and the availability screen API.

### 2.5 Supply chain (M-C) — `modules/supply/**`

All under `/supply`. `current` = the caller's current outlet.

| Method & path | Perm | Who | Effect |
|---|---|---|---|
| `GET /supply/indents?direction=out\|in&status=&from=&to=` | `supply.indent` VIEW (out) / `supply.dispatch` (in) | out: `toOutletId = current`; in: `fromOutletId = current` | list `{data: IndentSummary[]}` |
| `GET /supply/indents/:id` | either side | | `IndentDetail` (lines with stock item name, unit, on hand at both locations) |
| `GET /supply/indents/suggest?toLocationId=&fromOutletId=` | `supply.indent` | requester | `{ lines: [{stockItemId, name, unit, onHand, par, qty}] }`: items below par at that location which the supplier stocks (has a level row) |
| `POST /supply/indents` | `supply.indent` EDIT | requester | `{ fromOutletId, toLocationId, neededBy, note?, lines: [{stockItemId, qty}] }` → DRAFT |
| `PUT /supply/indents/:id` | same | requester, DRAFT | replace header fields and lines |
| `POST /supply/indents/:id/submit` | same | requester, DRAFT | → SUBMITTED; `isFranchise` snapshot; notify the supplier |
| `POST /supply/indents/:id/cancel` | same | requester, DRAFT/SUBMITTED/ACCEPTED | → CANCELLED |
| `POST /supply/indents/:id/accept` | `supply.dispatch` | supplier, SUBMITTED | `{ lines: [{lineId, qtyApproved}] }` (0 allowed) → ACCEPTED |
| `POST /supply/indents/:id/reject` | `supply.dispatch` | supplier, SUBMITTED | `{ reason }` → REJECTED |
| `POST /supply/indents/:id/dispatch` | `supply.dispatch` | supplier, ACCEPTED (or SUBMITTED, implying accept) | `{ fromLocationId, lines: [{lineId, qty}], note? }` → DISPATCHED |
| `POST /supply/indents/:id/receive` | `supply.indent` EDIT | requester, DISPATCHED | `{ lines: [{lineId, qtyReceived, shortReason?, note?}] }` → RECEIVED |
| `GET /supply/board?date=` | `supply.dispatch` | supplier | `{ indents: IndentSummary[] (SUBMITTED/ACCEPTED, by neededBy), pickList: [{stockItemId, name, unit, qty, onHand, indents: n}] }` |
| `GET /supply/recipes` / `POST` / `PUT /:id` / `DELETE /:id` | `supply.production` | | production recipes (`DELETE` = active false) |
| `GET /supply/production?from=&to=` / `POST /supply/production` / `GET /supply/production/:id` | `supply.production` | current outlet | `POST { recipeId, locationId, multiplier, inputs?: [{stockItemId, qty}] (actuals; default recipe × multiplier), note? }` |

**Rules:**
- `fromOutletId ≠ toOutletId`, both active; the supplier is never a FRANCHISE outlet (`SUPPLIER_INVALID`).
  Locations must belong to the right outlet (`LOCATION_INVALID`).
- Liquor stock items (`isLiquor`) are refused with **`LIQUOR_TRANSFER_NOT_ALLOWED`** to franchise outlets always,
  and between company outlets unless `allowLiquorInterOutlet`.
- Dispatch:
  - `qty ≤ qtyApproved` (`QTY_OVER_APPROVED`);
  - stock is checked like existing transfers (`INSUFFICIENT_STOCK`);
  - `unitCost` = the item's `avgCost` now;
  - `unitPrice` and `gstPercent` set for franchises;
  - TRANSFER_OUT movements at `fromLocationId` with `refType 'INDENT'`, `refId` = indent id.
- Receive:
  - `qtyReceived ≤ qtyDispatched` (`RECEIVE_MORE_THAN_DISPATCHED`); a short line needs `shortReason`
    (`SHORT_REASON_REQUIRED`);
  - TRANSFER_IN at `toLocationId` for the received qty (at `unitCost`, so it doesn't move avg cost);
  - for franchises, computes billing and sets `supplyInvoiceNo`.
- Production:
  - PRODUCTION_OUT per input and PRODUCTION_IN for `outputQty = recipe.outputQty × multiplier`, with
    `unitCost = productionCost(...)`;
  - PRODUCTION_IN updates the weighted average like a RECEIPT;
  - liquor inputs refused (`PRODUCTION_LIQUOR`).
  - `StockLedgerService` gets the two types (M-C may edit `stock-ledger.service.ts` for that only, plus the
    `refType` union).
- **Journals** (`AccountingHooks`, new binder `bindSupplyPoster`; inventory and COGS accounts chosen by
  `isLiquor` as today):
  - **dispatch** (`INTER_OUTLET`, sourceId `<indentId>:out`, outlet = supplier): Dr INTER_OUTLET_CLEARING /
    Cr INVENTORY_* at total cost;
  - **receipt, company outlet** (`INTER_OUTLET`, `<indentId>:in`, outlet = requester): Dr INVENTORY_* /
    Cr clearing for the received cost;
  - **shortage** (`INTER_OUTLET`, `<indentId>:short`, outlet = supplier, only when > 0): Dr WASTAGE /
    Cr clearing;
  - **receipt, franchise:**
    - (`FRANCHISE_SUPPLY`, `<indentId>:bill`, outlet = supplier): Dr FRANCHISE_RECEIVABLE total /
      Cr SUPPLY_SALES subtotal / Cr GST output CGST, SGST, IGST;
    - and Dr COGS_* received cost / Cr clearing;
    - plus the shortage entry above;
    - mirror (`FRANCHISE_SUPPLY`, `<indentId>:mirror`, outlet = requester): Dr INVENTORY_* subtotal / Dr GST input
      CGST, SGST, IGST / Cr FRANCHISOR_PAYABLE total.
- Realtime `supply.indent` `{id, number, status}` to both outlets; a Notification to the supplier on submit and to
  the requester on dispatch and reject.

### 2.6 Head office, franchise statements, books (M-D) — `modules/ho/**`, `modules/franchise/**`, accounting `book`

**Head office** (`ho.view` VIEW, `@CompanyScope()`; `outletIds` optional, comma-separated, default `hoScope`):
- `GET /ho/outlets` →
  `{ data: [{ id, name, code, kind, ownership, timezone, businessDate, dayStatus: 'NOT_STARTED'|'OPEN'|'LOCKED', openOrders, occupiedTables, netSalesToday }] }`.
  It also serves the outlet picker's live line.
- `GET /ho/summary?from=&to=&outletIds=` →
  `{ from, to, compareFrom, compareTo, totals: Metrics, outlets: [{ outletId, name, code, kind, ownership, ...Metrics }] }`.
  - `Metrics = { netSales, grossSales, tax, discounts, serviceCharge, orders, covers, perCover, voidCount, voidAmount, foodSales, liquorSales, beverageSales, otherSales, labourPercent: string|null, prevNetSales, changePercent: string|null }`,
    all money as strings.
  - Uses the same definitions as the existing dashboard and day close:
    - paid orders by outlet business date;
    - net = after discounts, before tax, excluding service charge and tips;
    - the food/liquor split by tax class `isLiquor` and category as the Z report does;
    - labour = HR worked hours × `hourlyCost` / net sales, null without HR data.
- `GET /ho/sales-by-hour?date=&outletIds=` → `{ hours: [0..23], series: [{ outletId, name, values: string[24] }] }`
  (outlet-local hours).
- `GET /ho/top-products?from=&to=&outletIds=&limit=10` →
  `{ data: [{ productId, name, categoryName, qty, revenue, byOutlet: [{ outletId, qty, revenue }] }] }`.
- `GET /ho/day-close?date=&outletIds=` →
  `{ data: [{ outletId, name, status, cashVariance: string|null, lockedAt, lockedBy }] }`.
- `GET /ho/alerts?outletIds=` → `{ data: [{ outletId, outletName, kind: 'STOCK'|'DEVICE'|'APPROVAL'|'INDENT'|'DAY', text, ref }] }`:
  - stock below par (top 5 per outlet);
  - devices offline > 10 min;
  - pending approvals;
  - indents waiting for the supplier;
  - yesterday's day not locked.
- `GET /ho/approvals?outletIds=` → pending approvals with `outletId`, `outletName` plus today's approval fields.
- `POST /ho/approvals/:id/decide` (`ho.view` EDIT) → the same body and result as `POST /approvals/:id/decide`.
  - The decider's persona **at the approval's outlet** must grant the permission that approval needs; otherwise
    403 `APPROVAL_FORBIDDEN`.
  - It reuses `ApprovalsService` (add a method that takes an explicit outlet/persona context; don't fork the
    logic).
- `GET /ho/export?from=&to=&outletIds=` → `.xlsx` with sheets Summary, Outlets, Top products, Day close.

**Franchise** (`franchise.manage`; writes `@CompanyScope()`):
- A franchise-outlet session with `franchise.manage` VIEW sees only its own outlet's statements and statement of
  account.
- `POST /franchise/statements/preview` `{ outletId, month }` →
  `{ outletId, month, periodStart, periodEnd, netSales, royaltyPercent, royaltyAmount, marketingPercent, marketingAmount, gstPercent, cgst, sgst, igst, total, unlockedDays: string[], supplyInvoices: [{ indentId, number, date, total, paid }] }`.
  - Net sales come from **locked** day closes in the month (from the agreement start date).
  - Unlocked dates are listed.
- `POST /franchise/statements` `{ outletId, month }` → DRAFT (recomputed; `STATEMENT_EXISTS` 409 when a live one
  exists).
- `GET /franchise/statements?outletId=&status=` → `{ data }`; `GET /franchise/statements/:id`.
- `POST /franchise/statements/:id/issue` → refuses `DAYS_NOT_CLOSED` (with `details.dates`), recomputes, and
  posts:
  - `ROYALTY` `<id>` (outlet null): Dr FRANCHISE_RECEIVABLE / Cr ROYALTY_INCOME, Cr MARKETING_FEE_INCOME,
    Cr GST output;
  - `ROYALTY` `<id>:mirror` (outlet = franchise): Dr EXP_ROYALTY, Dr GST input / Cr FRANCHISOR_PAYABLE.
  - → ISSUED.
- `POST /franchise/statements/:id/void` (ISSUED with no receipts) → reverses both entries → VOID.
- `POST /franchise/receipts` `{ outletId, statementId?, indentId?, date, amount, method, reference? }`:
  - `FRANCHISE_RECEIPT` `<receiptId>`: Dr BANK or CASH (UPI → BANK) / Cr FRANCHISE_RECEIVABLE, outlet null;
  - mirror `<receiptId>:mirror`: Dr FRANCHISOR_PAYABLE / Cr BANK or CASH, outlet = franchise.
  - Updates `amountPaid` → PAID when fully paid.
  - Overpaying a statement gives `AMOUNT_OVER_DUE`.
- `GET /franchise/account?outletId=` →
  `{ rows: [{ date, kind: 'SUPPLY'|'STATEMENT'|'RECEIPT', number, debit, credit, balance }], balance }`.
- `GET /franchise/statements/:id/pdf` → PDF using the library `invoice-pdf.service.ts` uses: the franchisor's
  name, the franchisee's legal name and GSTIN, lines and tax.

**Books in accounting.** Every accounting report and export endpoint that takes `outletId` also takes
`book=company|outlet:<id>` (default `company`). This covers the trial balance, P&L, balance sheet, ledger, day
book, GST, receivables/payables lists and exports.
- `company` = `isCompanyBook` entries; it needs `@CompanyScope()`-equivalent logic: a franchise session is forced
  to `outlet:<its id>`.
- The existing `outletId` filter keeps working inside the chosen book.

### 2.7 Frontend (M-E admin and head office; M-F supply and franchise)

**M-E:**
- **Outlets** (`/settings/outlets`, extend `outlets_screen.dart`):
  - cards with kind and ownership badges, GSTIN and counts;
  - **New outlet** wizard: details → type & ownership → franchise terms (if franchise) → copy setup from (outlet +
    part checkboxes, all checked) → review → create, then a "Copied: 3 areas, 24 tables, …" toast;
  - edit sheet; franchise terms panel.
- **Menu → Outlet prices** (new tab in the menu area, `/menu/outlet-prices`):
  - matrix ≥ 1000 px (products down, outlets across; a cell shows the price or "Base ₹350", a strike-through when
    not listed, an 86 dot);
  - inline edit of the price and the listed toggle; a pending-changes bar with Save (one `PUT`);
  - **Adjust prices** dialog (outlet, categories, percent, rounding → preview table → apply).
  - Phone: pick an outlet → list.
  - A user without `menu.central` sees only their current outlet's column.
- **Outlet picker:** an **All outlets (head office)** card when the person has `ho.view` at any of their outlets,
  plus live lines from `GET /ho/outlets` (hidden without `ho.view`).
- **Header switcher:** an "All outlets" item. `session` gains a local `headOffice` flag; the router goes to `/ho`.
  Switching to an outlet clears the flag.
- **`/ho` Head office:**
  - period chips Today / Yesterday / This week / This month / Custom; an outlet filter;
  - KPI tiles with change;
  - the outlet comparison table (cards < 1000 px);
  - sales by hour (one line per outlet, kit chart, or a simple bars fallback);
  - top products with per-outlet qty;
  - a day-close strip;
  - alerts;
  - an **Approvals** card (approve/decline through `/ho/approvals/:id/decide`);
  - Export.
- **Phone dashboard:** the existing dashboard gets **outlet chips** (each assigned outlet + All). "All" uses
  `/ho/summary` for today.

**M-F:**
- **`/supply` Supply** (nav "Supply", `supply.indent` VIEW or `supply.dispatch`). Tabs:
  - **Requests:** my indents; New request: supplier, receiving location, needed by, lines, **Suggest from par**;
    submit; receive dialog with qty and short reason per line.
  - **Incoming** (supplier): accept with editable qty, reject, dispatch with from-location and on-hand per line.
  - **Dispatch board:** by needed-by date, plus the pick list.
  - **Production:** recipes (list and editor) and Record batch (recipe, multiplier, actual inputs, cost preview);
    batch history.
  - At a central-kitchen outlet the default tab is Incoming, and the router's home for a `CENTRAL_KITCHEN` outlet is
    `/supply`.
- **`/franchise` Franchise** (`franchise.manage`):
  - statements list with filters;
  - New statement (outlet, month → preview with unlocked-day warning) → create → issue;
  - statement detail with receipts, Record receipt and PDF;
  - statement of account per franchise outlet.
  - A franchise session sees its own outlet only.
- **Accounting book selector:** a "Book" dropdown (Company · each outlet) in the accounting screens' report filters
  that sends `book`. Hidden in franchise sessions.

---

## 3. Workstreams

### M-A — Data model, permissions, personas, scope helpers, invoice series, math, seed (backend; wave 1)
Owns:
- `prisma/schema.prisma` and the migration;
- `common/permissions/catalog.ts`;
- `common/guards/franchise-scope.guard.ts`;
- `common/tenancy/outlet-scope.ts`;
- `modules/multi-outlet/**` (math, the `MultiOutletConfig` service with `GET/PUT /multi-outlet/config`
  (`outlets.manage`), module);
- `modules/accounting-config/default-chart.ts`;
- `modules/invoice/invoice-number.service.ts` and `invoice.service.ts` (`seriesKey` only);
- `payments.service.ts` (pass `seriesKey`);
- `prisma/seed.ts`;
- frontend `core/auth/permission_keys.dart`.

Schema changes break existing code: dropping `Product.is86` and `invoiceNumber` unique. M-A **must not** fix the
readers (M-B owns them) **except** that compile errors outside M-B's files are M-A's to fix minimally. List every
file you touched outside your list.

Seed (idempotent):
- outlets ROOF (Rooftop bar, prefix RTB), CK (Central kitchen Peelamedu, `CENTRAL_KITCHEN`, prefix CKT) and POL
  (Pollachi, franchise as in the exit test, prefix POL);
- stock locations for each;
- par levels at ROOF and POL for Gravy base and Burger patty (create these stock items, not liquor) and stock at CK;
- production recipes for Gravy base (10 kg per batch) and Burger patty (40 pc per batch) from existing raw items;
- Rooftop overrides (cocktails +10 % rounded to 5); POL not listing liquor categories;
- users:
  - `admin` at every outlet;
  - `priya` manager at MAIN + ROOF;
  - new `karthik` storekeeper at CK (`Store@123`, PIN 7813) and `selvi` chef at CK (`Chef@123`, PIN 7824);
  - `gopal` with the admin persona at POL only (`Franchise@123`, PIN 7835);
- one SUBMITTED indent ROOF → CK;
- demo paid orders at ROOF and POL for the last 7 days **only if** the seed already has a demo-order helper.

Report the logins.

### M-B — Outlets, clone setup, central and outlet menu, 86 per outlet (backend)
Owns:
- `modules/outlets/**`, `modules/outlet-settings/**` (prefix uniqueness);
- `modules/menu-outlets/**` (new), `modules/menu/**`, `modules/products/**`, `modules/categories/**`,
  `modules/combos/**`, `modules/modifiers/**` (guards only);
- `modules/orders/order-line-resolver.ts` + its repository reads;
- `modules/guest/guest-menu.service.ts`;
- `modules/stock-core/stock-ledger.service.ts` auto-86 parts **only** (M-C adds movement types in the same file:
  keep edits to the auto-86 functions);
- `modules/invoice/invoice-pdf.service.ts` + the header source (legal name/GSTIN);
- the related specs.

### M-C — Supply chain and production (backend)
Owns:
- `modules/supply/**`;
- `stock-ledger.service.ts` (movement types only) + `stock-math.ts` if needed;
- `modules/accounting/accounting-hooks.ts` (`bindSupplyPoster`) + a new `modules/accounting/supply-posting.ts`;
- specs.

### M-D — Head office, approvals across outlets, franchise statements, books (backend)
Owns:
- `modules/ho/**`, `modules/franchise/**`;
- `modules/approvals/**` (the explicit-context method only);
- `modules/accounting/reports.service.ts`, `ledger.controller.ts` and `export/**` (the `book` parameter);
- `modules/accounting/accounting-hooks.ts` is M-C's: put franchise postings in `modules/franchise/` and call
  `LedgerService` directly.

### M-E — Outlets, outlet prices, head office, picker and switcher (frontend)
Owns:
- `features/outlets/**`, `features/ho/**` (new), `features/menu/presentation/outlet_prices_*` + the tab entry;
- `features/auth/presentation/outlet_picker_screen.dart`;
- `core/shell/app_shell.dart` (switcher), `core/auth/session*.dart` (`headOffice` flag);
- `features/reports/presentation/dashboard_screen.dart` (chips);
- router entries for its routes; ARB `mo_*`; tests.

### M-F — Supply, production, franchise, accounting book selector (frontend)
Owns:
- `features/supply/**`, `features/franchise/**` (new);
- `features/accounting/presentation/*` (the book selector only);
- router/nav entries for its routes; ARB `sup_*`; tests.

**Shared files:** `app_router.dart` and the nav list are edited by M-E and M-F. Add your entries in one contiguous
block marked `// phase 9 M-E` or `// phase 9 M-F`, and the planner merges them. ARB files are merged as JSON by the
planner.

### Planner (integration & QA)
- Merges the branches and fixes seams.
- Runs CI to green.
- Writes `docs/phase-9/INTEGRATION.md` with the pilot script.
- Opens the PR.

## 4. Build order
1. **Wave 1:** M-A alone (schema, migration, guard, scope, math, permissions, seed). The planner merges it and runs
   CI.
2. **Wave 2:** M-B, M-C, M-D, M-E and M-F in parallel, each branched from wave 1. Frontend agents code against
   section 2 and their mocks.
3. **Integration:** the planner merges, fixes seams and runs CI. Fix rounds go back to the same agent.

## 5. Non-functional requirements
- `/ho/summary` for 10 outlets × 31 days < 1.5 s: aggregate in SQL per outlet; no per-order loops in TS.
- The price matrix loads 500 products × 10 outlets in one call.
- Every write is audited (`AuditLog`) with outlet id.
- Tenant isolation: every query filters `tenantId`. Cross-outlet reads always pass through `hoScope`.

## 6. Decisions (taken by the planner)

- **D-1 Head office is a view, not a token.** `AuthUser.outletId` stays required; `/ho/*` takes `outletIds` and
  checks them against the user's outlets. No "null outlet" session.
- **D-2 One central menu.** Outlets override price and listing and 86 per outlet; they don't own products.
  Central edits need `menu.central`. Existing personas keep what they could do.
- **D-3 86 moves to the outlet.** `Product.is86/auto86` are dropped after copying to every outlet, so nothing can
  read the old global flag.
- **D-4 Franchise outlets live in the same tenant**, separated by:
  - the book (their journals);
  - the scope guard (no central menu, head office, company book or outlet management from a franchise session).
  CRM customers and loyalty stay shared across all outlets, franchises included.
- **D-5 Invoice numbering per prefix** (`seriesKey = tenant:prefix`, changed at integration from tenant:outlet), with invoice prefixes unique per tenant for new outlets. Outlets that still share a prefix share one gap-free series, so a number can never repeat.
  Numbers continue from the old shared counter, so there's a one-time jump, never a repeat.
- **D-6 Company outlets move stock at cost** through Inter-outlet clearing, with a shortage booked as wastage at the
  supplier. **Franchise supplies are sales:** cost + markup + GST, billed on **received** qty at receipt (supply
  invoice `SUP-`).
- **D-7 Liquor never goes to a franchise**, and moves between company outlets only when
  `allowLiquorInterOutlet` is on (state excise licences are per premises).
- **D-8 Royalty base = net sales from locked day closes** (after discounts, before tax, excluding service charge
  and tips). Issuing needs every day of the month (from the agreement start) locked. GST 18 % on royalty +
  marketing fee; CGST+SGST when the franchisee's state = `franchisorStateCode`, else IGST.
- **D-9 One indent = one dispatch.** Trimming at accept or dispatch is allowed; the remainder is not back-ordered.
  Raise a new indent.
- **D-10 Production** posts stock movements only (inventory to inventory at the same outlet); no journal. Liquor
  can't be a production input.
- **D-11 Stock cost stays tenant-wide** (`StockItem.avgCost`). A franchise's food cost uses the franchisor's
  cost, not the billed price; its *books* carry the billed price. This is a known gap.
- **D-12 New outlet access:** every user holding the admin persona anywhere gets the admin persona at a new outlet.
  Everyone else is assigned in Users & roles as today.
- **D-13 Out of scope:**
  - subscription gating ("Needs the Enterprise plan");
  - back-orders;
  - transfer pricing for company outlets;
  - inter-company GST e-invoicing / e-way bills;
  - per-outlet stock costing;
  - outlet-specific menus that don't exist centrally;
  - a central kitchen selling over the POS.
