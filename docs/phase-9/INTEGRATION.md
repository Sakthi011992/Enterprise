# Phase 9 — integration notes and pilot test script

Plan: `docs/phase-9/PLAN.md`. Workstream reports: `docs/phase-9/reports/M-A..F.md`. Built by six Sonnet agents
(M-A…M-F) and integrated by the planner.

Nobody has run it end to end on devices yet; the pilot script below is that run.

## What landed

| Area | Backend | Frontend |
|---|---|---|
| Data model | outlet kind/ownership/legal name/GSTIN/state, `franchise_agreements`, `product_outlets`, `variant_outlet_prices`, `combo_outlets`, `indents`/`indent_lines`, `production_recipes`/`_lines`/`_batches`, `franchise_statements`/`_receipts`, `multi_outlet_configs`; movement types PRODUCTION_IN/OUT; 4 journal sources; 7 ledger accounts (migration `20261212100000_multi_outlet`) | — |
| Permissions | `outlets.manage`, `menu.central`, `ho.view`, `supply.indent/dispatch/production`, `franchise.manage`; **outletadmin** persona; `@CompanyScope()` guard (403 `FRANCHISE_SCOPE`); head-office scope (403 `OUTLET_SCOPE`) | nav: Supply, Franchise, Head office, Outlet prices |
| Outlets (M-B) | extended outlets API, franchise terms, new outlet with **copy setup** (10 parts), prefix/GSTIN/ownership rules | outlet cards, edit, 5-step wizard |
| Menu (M-B) | central menu writes need `menu.central`; per-outlet price, listing and **86**; matrix + bulk adjust; POS, QR menu and order lines use the outlet's price | Outlet prices matrix with pending bar and Adjust prices (preview → apply); phone list |
| Supply (M-C) | indents (draft → submit → accept/reject → dispatch → receive), suggest from par, dispatch board with pick list, production recipes and batches; inter-outlet and franchise-supply journals | `/supply`: Requests, Incoming, Dispatch board, Production |
| Head office (M-D) | `/ho/outlets`, summary with previous-period change, sales by hour, top products, day close, alerts, approvals across outlets, xlsx export | "All outlets" card in the picker and the header switcher, `/ho` dashboard, outlet chips on the dashboard |
| Franchise (M-D) | royalty statements (preview, create, issue, void, PDF), receipts, statement of account; `book=company\|outlet:<id>` on accounting reports | `/franchise`: statements, receipts, statement of account; **Book** selector in Accounting |
| Invoices (M-A) | numbering series per prefix; the outlet's legal name and GSTIN on the bill and PDF | — |

## Integration decisions and fixes made by the planner

- **Invoice numbering per prefix, not per outlet.** The plan said one series per outlet. Existing tenants whose
  outlets all use `INV` would then have repeated numbers under one GSTIN.
  - Series are now keyed by tenant + prefix, so outlets that share a prefix share one gap-free series.
  - New outlets must have a unique prefix (`INVOICE_PREFIX_TAKEN`), so each gets its own series.
  - The migration starts every series at the old shared counter, so no number already issued can repeat.
- **Session outlets now carry `kind`, `ownership` and `hoView`.** The picker shows "All outlets" from the person's
  real `ho.view` grant, and never from a franchise outlet.
- **`GET /supply/suppliers` and `GET /franchise/outlets`.** `GET /outlets` only returns the caller's own outlets, so a
  Rooftop storekeeper couldn't pick the central kitchen as a supplier.
- **Fixes after merging:**
  - production movement types added to variance math;
  - product-create typing in the transaction;
  - spec typing (approval grants, statement-of-account list);
  - a franchise test fixture that leaked between tests;
  - a supply fixture with too little stock for the 20 kg test;
  - a fake repo that ignored the category filter;
  - missing test helpers;
  - a const key;
  - a mock null check;
  - a toast covering the Save button in a test;
  - the wizard toast text;
  - session JSON round-trip.
- **Merging:** ARB files merged as JSON (`mo_*` + `sup_*`, no clashes); router and nav blocks merged side by side.

## Decisions taken during the build (on top of PLAN section 6)

- Clone "settings" copies the order prefix, country and timezone; "tax" copies the service charge and rounding.
  Tax classes are shared by the business, so there are no per-outlet tax rows to copy.
- Switching an outlet back to company-owned deactivates its franchise agreement. Ownership can't change once the
  outlet has journal entries.
- A franchise session is limited to its own outlet in the price matrix, even with `menu.central`.
- **Supply:**
  - Omitted lines default to the requested qty at accept, the approved qty at dispatch and the full qty at receive.
  - A franchise requester never sees the supplier's cost.
  - The franchisor's COGS sits inside the supply-bill journal (one balanced entry at the supplier).
  - Liquor can't be a production input or output.
- **Head office** includes franchise outlets the caller is assigned to, each marked with ownership, so the owner sees
  franchise sales. Filter outlets to compare company outlets only.
- **The `book` filter** covers accounts, ledger, journals, P&L, trial balance and the exports. Payables, receivables,
  expenses, cash and bank are tenant-wide and not split by book yet (see gaps).

## Before running

```bash
cd backend && npx prisma migrate deploy && npx prisma generate && npm run seed
```

The seed adds:
- outlets Rooftop bar (ROOF, prefix RTB), Central kitchen Peelamedu (CK, prefix CKT) and Pollachi (POL, franchise,
  Green Valley Hospitality LLP, GSTIN 33AAAAA0000A1Z5, royalty 6 %, marketing 2 %, markup 10 %);
- stock locations;
- Gravy base and Burger patty, with par levels at ROOF and POL and stock at CK;
- production recipes;
- Rooftop cocktails +10 %, and Pollachi not listing liquor;
- indent IND-0001 from ROOF to CK.

Logins (password / PIN):

| User | Where | Persona | Password | PIN |
|---|---|---|---|---|
| `admin` | all four outlets | admin | (as before) | |
| `priya` | MAIN + ROOF | manager | `Manager@123` | 3579 |
| `storekeeper1` | ROOF (+ as before) | storekeeper | (as before) | |
| `karthik` | CK | storekeeper | `Store@123` | 7813 |
| `selvi` | CK | chef | `Chef@123` | 7824 |
| `gopal` | POL only | admin (franchise-scoped) | `Franchise@123` | 7835 |

The seed has no demo sales. Take a few bills at Rooftop and Pollachi and close their days to fill the head-office
and royalty screens.

## Pilot test script

The exit test from PLAN.md:

1. **Admin → Settings → Outlets:**
   - check the four cards;
   - New outlet → "Lounge", company-owned, prefix LNG, copy setup from Main (all parts);
   - the toast lists what was copied; Lounge has Main's floor and printers (offline).
   - Try prefix INV → `INVOICE_PREFIX_TAKEN`.
2. **Menu → Outlet prices:**
   - Adjust prices: Rooftop, Cocktails, +10 %, round to ₹5 → the preview shows Mojito 350 → 385 → apply;
   - Pollachi's liquor cells are struck through;
   - the Rooftop POS shows ₹385 and Main ₹350;
   - Pollachi's POS and QR menu show no liquor;
   - 86 Chicken Wings at Rooftop → still available at Main.
3. **Supply** as `storekeeper1` at Rooftop → New request → supplier Central kitchen → Suggest from par → submit.
   - As `selvi` at CK → Production → record a Gravy base batch → stock +10 kg at the cost of the inputs.
   - As `karthik` → Incoming → accept, dispatch → back at Rooftop → Receive with 2 patties short (reason Damaged).
   - Accounting → Ledger: Inter-outlet clearing nets to 0; the shortage is in Wastage at CK.
4. **Franchise supply:** as `gopal` at Pollachi, request 20 kg gravy base. CK dispatches, Pollachi receives →
   SUP-0001 ₹4,158 (3,960 + 99 + 99). Liquor items are refused for Pollachi (`LIQUOR_TRANSFER_NOT_ALLOWED`).
5. **Franchise** as admin:
   - New statement for Pollachi, last month;
   - the preview lists unlocked days and Issue is refused until they're locked;
   - issue → Record receipt → PAID;
   - the statement of account still shows SUP-0001 open;
   - download the PDF.
6. **Head office:**
   - the picker or header switcher → All outlets;
   - totals and per-outlet table with change; sales by hour; top products; day close; alerts;
   - raise a void at Rooftop and approve it from the Approvals card without switching outlet;
   - Export.
   - On the phone dashboard, the chips switch Main / Rooftop / All.
7. **Books and scope:**
   - Accounting → P&L with Book = Company excludes Pollachi's sales and includes Royalty income;
   - Book = Pollachi shows Pollachi's sales and the royalty expense;
   - as `gopal`, the central menu, outlets, head office and the company book are refused (`FRANCHISE_SCOPE`), and
     the Book selector is hidden.
8. **Invoices:**
   - a Rooftop bill gets `RTB/…/000001`, while Main continues its own series;
   - a Pollachi bill prints Green Valley Hospitality LLP and its GSTIN.

## Known gaps

- **Stock cost** stays one figure for the whole business, so a franchise's food cost % uses the franchisor's cost,
  not what it was billed (D-11).
- **Not split by book yet:** payables, receivables, house accounts, expenses, cash and bank are tenant-wide. A
  franchise user with accounting access can still read the company's vendor bills and house accounts. A follow-up
  should scope or hide them in franchise sessions.
- **Supply invoice series:** `SUP-` is one series for the business. If company outlets have different GSTINs, each
  should have its own series.
- **Central kitchen home:** a central-kitchen outlet doesn't open on Supply automatically (the persona's home screen
  decides). Set `selvi`'s and `karthik`'s home screen to Supply in Personas.
- **Realtime:** `supply.indent` events are sent but the Supply screen doesn't listen yet; pull to refresh.
- **Book selection** isn't reset when switching outlet.
- **Picker live line:** the picker's per-outlet live line ("Open since…") needs a `live` field the login response
  doesn't send yet. The head-office dashboard has the live data.
- **Translations:** Tamil and Hindi strings are English copies.
- **Out of scope** (D-13):
  - subscription gating;
  - back-orders;
  - e-way bills and e-invoicing;
  - per-outlet stock costing;
  - outlet-only menu items.
