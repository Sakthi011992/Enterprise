# M-A report: foundations (schema, permissions, scope, math, invoice series, seed)

Branch `phase9/m-a`. No toolchain was available, so nothing was compiled or run: CI is the first compiler. I checked the
migration against the schema by script (column names and nullability of every new table) and by hand (indexes, FKs).

## What was built

- **Schema + migration** `backend/prisma/migrations/20261212100000_multi_outlet/migration.sql`:
  all models and enums of PLAN 2.1; Outlet (`kind, ownership, legalName, gstin, stateCode, phone, franchise`);
  `StockItem.supplyGstPercent`; `StockMovementType` +`PRODUCTION_IN/OUT`; `JournalSource` +`INTER_OUTLET, FRANCHISE_SUPPLY,
  ROYALTY, FRANCHISE_RECEIPT`; `InvoiceCounter.seriesKey` and `Invoice.seriesKey`.
  Data steps, in order: create tables, copy `is86 = true` products into `product_outlets` for every active outlet of the
  tenant (with `auto86`), drop `products.is86/auto86`, backfill `invoices.seriesKey` from the order
  (`<tenantId>:<outletId>` or `<tenantId>:legacy`), seed one counter per (outlet, existing period) with the old shared
  `lastSeq` (country picked from `outlet_settings.countryCode`, default IN), delete the old `''` counters, swap the unique
  indexes, insert the 7 permissions, grant them (rules below), create the `outletadmin` persona for every tenant and copy the
  admin grants minus the excluded keys, insert the 7 chart accounts per tenant that has a chart.
- **Permissions** `common/permissions/catalog.ts`: 7 keys (sortOrder 31-37, appended; deviation: no renumbering),
  grants per PLAN 2.2 for admin, manager, storekeeper, chef, accountant, plus persona `outletadmin` (derived in code from the
  admin matrix, so they cannot drift). `menu.central` goes to every persona with `menu.edit` EDIT (admin, manager; in SQL it is
  data driven so custom personas keep their behaviour). Spec: `catalog.spec.ts`.
- **Flutter** `frontend/lib/core/auth/permission_keys.dart`: `Perm.outletsManage, menuCentral, hoView, supplyIndent,
  supplyDispatch, supplyProduction, franchiseManage`.
- **Scope guard** `common/guards/franchise-scope.guard.ts`: `@CompanyScope()`, `FranchiseScopeGuard` (global `APP_GUARD`,
  registered after `PermissionGuard`; skips `@Public`; 403 `FRANCHISE_SCOPE`), 60 s per-outlet cache,
  `clearOutletOwnershipCache(outletId?)`. Spec included.
- **Outlet scope** `common/tenancy/outlet-scope.ts` (+ `.repository.ts`, `.module.ts`): `OutletScopeService` (injectable,
  from the `@Global()` `OutletScopeModule`) with `hoScope(auth)` and `resolveOutletIds(auth, requested?)`; pure helper
  `intersectOutletIds(accessible, requested)`; `isCompanyBook` re-exported from the math module. 403 `OUTLET_SCOPE` on an empty
  intersection. Spec included.
- **`modules/multi-outlet/`**: `multi-outlet-math.ts` with the exact 2.3 signatures (inputs also accept number/string) and a
  spec with every worked number (385; 3,960 + 99 + 99 = 4,158; 74,400 + 24,800; 8,928 + 8,928; 1,17,056; IGST cases).
  `MultiOutletConfigService.get(tenantId)` (defaults when no row, 5 s cache), `GET/PUT /multi-outlet/config`
  (`outlets.manage`; PUT also `@CompanyScope()`, audited `multiOutlet.config`). Module registered in `app.module.ts`.
- **Invoice series**: `InvoiceNumberService.next(tx, countryProfileId, seriesKey, prefix, resetPeriod)` (now one atomic
  upsert+increment); `invoiceSeriesKey(tenantId, outletId)`; `InvoiceService.generate/issueForOrder` and
  `PaymentsService.settle` pass `"<tenantId>:<outletId>"`. Spec: `invoice-number.service.spec.ts`. No code used
  `findUnique({ where: { invoiceNumber } })` (grepped whole backend, seed included).
- **Chart** `default-chart.ts` + a spec case; **tenant extension** `TENANT_MODELS` gets the 10 new tenant models (not
  `IndentLine` / `ProductionRecipeLine`).
- **Seed** (idempotent, `prisma/seed.ts` `seedMultiOutlet`): see below.

## Account codes used

| Code | Name | systemKey |
|---|---|---|
| 1070 | Franchise receivable | FRANCHISE_RECEIVABLE |
| 1150 | Inter-outlet clearing | INTER_OUTLET_CLEARING |
| 2080 | Franchisor payable | FRANCHISOR_PAYABLE |
| 4980 | Royalty income | ROYALTY_INCOME |
| 4985 | Franchise marketing fee income | MARKETING_FEE_INCOME |
| 4990 | Supply sales to franchisees | SUPPLY_SALES |
| 6130 | Royalty & franchise fees | EXP_ROYALTY |

The SQL looks accounts up by systemKey; if a code is taken in an existing tenant it uses the next free code in the same
hundred and emits a `RAISE NOTICE`. Tenants without a chart get them from `DEFAULT_CHART`.

## Deviations from the plan (with reasons)

1. **`Order.invoiceNumber` is no longer globally unique**: `@unique` became `@@unique([outletId, invoiceNumber])`
   (index `orders_outletId_invoiceNumber_key`). Reason: with per-outlet counters two tenants (or outlets) with the same
   prefix issue the same number, and the old unique on `orders` would reject the second payment. `Invoice` is
   `@@unique([seriesKey, invoiceNumber])` as planned.
2. **Extra FK relations**: `Indent.fromOutlet/toOutlet`, `IndentLine.stockItem`, `ProductionRecipe.outputStockItem`,
   `ProductionRecipeLine.stockItem/recipe`, `ProductionBatch.recipe`, `FranchiseStatement.outlet`,
   `FranchiseReceipt.statement`, plus the planned cascades. Included so M-C/M-D can `include` them; all in SQL. Also extra
   indexes `combo_outlets_outletId_idx`, `franchise_receipts_statementId_idx`, `production_recipe_lines_recipeId_idx`.
   No relation on `Indent.toLocationId/fromLocationId`, `ProductionBatch.outletId/locationId`, `FranchiseReceipt.outletId`.
3. **hoScope / resolveOutletIds are methods of `OutletScopeService`**, not free functions (they need the database). Inject
   it (it is global). The pure part is `intersectOutletIds`.
4. **Config percentages are strings** (`"18.00"`, `"5.00"`), like money; PUT accepts numbers.
5. **Old shared invoice counters are deleted** after seeding the per-outlet ones (nothing reads the `''` series).
6. **Seed: raw items are new** (Onion, Tomato, Curry masala, Minced chicken, Bread crumbs, Burger spice mix) instead of
   "existing raw items", because the existing ones have cost 0, so the recipes could not reproduce INR 180/kg. Units are base
   units: gravy base in g (6 kg = 6000), patties in pc.
7. **Liquor categories** hidden at POL: Spirits, Beer & draught, Cocktails **and Wine** (wine is liquor, VAT class). Liquor
   combos are also unlisted there.
8. No demo paid orders: the seed has no demo-order helper.

## Seeded data worth knowing

- Outlets (tenant slug `default`): `ROOF` Rooftop bar (prefix RTB), `CK` Central kitchen Peelamedu (CENTRAL_KITCHEN, CKT),
  `POL` Pollachi (FRANCHISE, POL, legal name Green Valley Hospitality LLP, GSTIN 33AAAAA0000A1Z5, state 33).
  Agreement: royalty 6 %, marketing 2 %, markup 10 %, start 2026-11-01. `MAIN` unchanged (prefix INV).
- Locations: ROOF Main store / Bar / Kitchen; CK Central store / Production kitchen; POL Main store / Kitchen.
- Stock items (g, pc): Gravy base (avg 0.18/g, GST 5 %), Burger patty (45/pc, GST 5 %) and the raw items.
  CK stock: gravy 18,000 g, patty 100 pc, raw items at Production kitchen. Par: ROOF Kitchen gravy 8,000 (on hand 2,000 ->
  suggest 6,000), patty 50 (on hand 10 -> suggest 40); POL Kitchen gravy 20,000, patty 40, both on hand 0.
- Production recipes: Gravy base 10,000 g/batch (onion 6,000, tomato 3,000, masala 1,000 = INR 1,800), Burger patty 40/batch
  (minced chicken 5,000, crumbs 1,000, spice 300 = INR 1,800).
- ROOF: Classic Mojito 385, Old Fashioned 465 (`ProductOutlet.price`). POL: `ProductOutlet.listed = false` for all liquor
  products.
- Logins: `admin` (Admin@123) has the admin persona at MAIN, ROOF, CK, POL. `priya` (Manager@123) manager at MAIN + ROOF.
  `storekeeper1` (Storekeeper@123) is also storekeeper at ROOF (added, for the indent demo). New: `karthik` / `Store@123`, PIN
  7813, storekeeper at CK; `selvi` / `Chef@123`, PIN 7824, chef at CK; `gopal` / `Franchise@123`, PIN 7835, admin persona at
  POL only (franchise session).
- Indent `IND-0001` ROOF -> CK, SUBMITTED, gravy 6,000 g + patty 40 pc, needed by tomorrow; `DocumentCounter IND = 1`.
- Persona `outletadmin` is created by the persona loop (not seeded to any user).

## Files touched outside my list

Compile fixes for the dropped `Product.is86/auto86` (all marked `TODO(M-B)`, **M-B replaces each**):

- `backend/src/modules/stock-core/stock-ledger.repository.ts`: `findProductsForEightySix` now returns `is86: true,
  auto86: false` for every product (so the service's auto-86 and auto-un-86 loops skip them); `auto86ProductsUsing` returns
  `[]`; `setEightySix` is a no-op. `stock-ledger.service.ts` is untouched and its spec (fake repo) still applies.
- `backend/src/modules/orders/order-line-resolver.ts`: the `ITEM_86` check and the combo `p.is86` check removed.
- `backend/src/modules/menu/menu.service.ts`: `is86: false` in `GET /menu/pos`.
- `backend/src/modules/products/products.service.ts`: `set86` no longer writes or emits (returns the product); the
  `outletEvent` import is now unused.
- `backend/src/modules/guest/guest-menu.service.ts`: `available: true`.
- `backend/src/modules/menu/menu.service.spec.ts`: one test `it.skip` (`TODO(M-B)`: 86 products flagged in the POS menu).
- `backend/src/common/tenancy/tenant-scope.extension.ts` (10 models added to `TENANT_MODELS`), `backend/src/app.module.ts`
  (module imports, `APP_GUARD`), `backend/src/modules/accounting-config/accounting-setup.service.spec.ts` (one chart test).
- `ProductDto.is86` (`products/dto/product.dto.ts`) is only the request body of `POST /products/:id/86`, left as is.

## Open risks

- Never compiled or migrated. Most likely CI failures: drift on a name I mis-typed, a Prisma input type in `seed.ts`
  (unchecked create variants for `Indent`, `ProductionRecipe`), or `Object.fromEntries` typing in `catalog.ts`.
- Existing tenants whose outlets share the default prefix `INV`: each outlet's counter starts at the old shared value, so two
  outlets of one tenant can now issue the same number (the outlet-scoped uniques allow it). M-B's `INVOICE_PREFIX_TAKEN` only
  guards new prefixes; the pilot data has one outlet, so it is not hit.
- `GET /multi-outlet/config` needs `outlets.manage` VIEW; supply/franchise services should read it with
  `MultiOutletConfigService.get(tenantId)` (import `MultiOutletModule`), not over HTTP.

## Requests

- **M-B**: replace every `TODO(M-B)` above; call `clearOutletOwnershipCache(outletId)` from `OutletsService.update`; put
  `@CompanyScope()` on outlet/central-menu writes; enforce `INVOICE_PREFIX_TAKEN`; re-enable the skipped menu test against the
  outlet row. `Order`/`Invoice` header: use `Outlet.legalName/gstin`.
- **M-C**: create `Indent*`/`Production*` rows with `tenantId` passed explicitly (they are in `TENANT_MODELS` but not in
  `TenantScopedDelegate`). `IndentLine`/`ProductionRecipeLine` have no `tenantId`. Add `PRODUCTION_IN/OUT` to `StockLedgerService`.
- **M-D**: `OutletScopeService.hoScope/resolveOutletIds` for every `outletIds` parameter; `isCompanyBook` from
  `common/tenancy/outlet-scope` (or the math module); `monthRange`, `previousPeriod`, `changePercent`, `consolidate`, `royalty`
  are ready in `multi-outlet-math.ts`.
- **M-E / M-F**: `Perm.*` constants exist; `GET/PUT /multi-outlet/config` returns
  `{ franchisorStateCode, royaltyGstPercent: "18.00", defaultSupplyGstPercent: "5.00", allowLiquorInterOutlet }`.
- **Planner**: the migration will log `NOTICE`s only for tenants whose chart codes collide.
