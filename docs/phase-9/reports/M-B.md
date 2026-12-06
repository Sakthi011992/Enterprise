# M-B report: outlets, clone setup, central and outlet menu, 86 per outlet

Branch `phase9/m-b`. No toolchain could be used (npm registry unreachable here), so nothing was compiled or run: CI is the
first compiler. I re-read every Prisma model and helper I used and checked the new specs by hand against the code.

## What was built

- **Outlets** (`modules/outlets/**`)
  - `GET /outlets`: today's fields plus `kind, ownership, legalName, gstin, stateCode, phone, invoicePrefix, franchise, counts`.
  - `POST /outlets`: the whole create (outlet, `OutletSettings` with the prefix, admin-persona `UserOutlet` rows for every
    user who holds the `admin` persona anywhere (D-12), agreement for a franchise, clone, audit) runs in one transaction.
    Returns `{ outlet, cloned }`.
  - `PATCH /outlets/:id`, `PUT /outlets/:id/franchise`.
  - Errors: `OWNERSHIP_LOCKED` 409, `INVOICE_PREFIX_TAKEN` 409, `GSTIN_INVALID` 400, `FRANCHISE_TERMS_REQUIRED` 400.
    Extra: `STATE_CODE_INVALID` 400, `DATE_INVALID` 400, `OUTLET_NOT_FRANCHISE` 409 (PUT franchise on a company outlet).
  - Writes need `outlets.manage` EDIT and `@CompanyScope()`. `update` calls `clearOutletOwnershipCache(id)`. Every write is
    audited (`outlet.create`, `outlet.update`, `outlet.franchise`) with the outlet id.
  - `clone-setup.ts` is a pure planner (`buildClonePlan`), 100 % specced; the repository only reads the source and writes the plan.
- **Outlet settings**: `PUT /outlet-settings` refuses a prefix another outlet uses (`INVOICE_PREFIX_TAKEN`). Only when the prefix
  changes, so tenants whose outlets already share `INV` can still save other settings. An outlet with no settings row counts as
  using `INV`.
- **Central menu writes** (products incl. variants, modifier-groups, status, delete, image, import; categories; combos;
  modifier groups): `menu.central` EDIT + `@CompanyScope()` (was `menu.edit` EDIT). Reads still `menu.edit` VIEW. Existing
  `@Roles('ADMIN')` kept. `POST /products` accepts `notListedAt: string[]` (outlet ids, validated against the tenant) and
  creates `ProductOutlet(listed = false)` in the same transaction.
- **`modules/menu-outlets`**: `GET/PUT /menu/outlet-prices`, `POST /menu/outlet-prices/bulk` (shapes below).
- **Effective outlet menu**: `GET /menu/pos`, guest/QR menu (through `MenuService.pos`), the order-line resolver
  (`ITEM_UNAVAILABLE`, `ITEM_86`, `COMBO_UNAVAILABLE`, outlet price, variant outlet price, combo outlet price).
- **86 per outlet**: `POST /products/:id/86` upserts the current outlet's `ProductOutlet` (a manual change clears `auto86`);
  same event (`menu.item86 { productId, name, is86, auto: false }`) and outlet notification, only when the flag changes.
  Stock auto-86 / auto-un-86 write `ProductOutlet` for `ctx.outletId`.
- **Invoice header**: the invoice PDF gets a seller block (outlet `legalName`, tenant name when null; GSTIN; outlet name and address) through the new
  pure `invoice-header.ts`. The printed bill (`print-renderer.ts` / `print.service.ts`) also prints the legal name above the outlet name (when it differs) and
  `GSTIN: ...` under the address. `Invoice.seriesKey` was already wired by the integration change.
- `grep` of the whole backend: no `TODO(M-B)` left, no read of `Product.is86/auto86`.

## Response shapes (exact)

`GET /outlets` item (also the `outlet` of POST and the PATCH response):
```
{ id, name, code, address, timezone, isActive, kind, ownership, legalName, gstin, stateCode, phone, invoicePrefix,
  franchise: { id, franchiseeName, contactName, phone, email, startDate: "2026-11-01", royaltyPercent: "6.00",
               marketingFeePercent: "2.00", supplyMarkupPercent: "10.00", active } | null,
  counts: { users, tables, devices } }
```
`franchise` is `null` for callers without `outlets.manage` or `franchise.manage` (VIEW) permission (royalty terms are not for the picker), and
for outlets without an agreement. `counts.tables` counts active tables, `users` counts `UserOutlet` rows.

`POST /outlets` body: as the plan, `franchise` = `{ franchiseeName, contactName?, phone?, email?, startDate: "YYYY-MM-DD",
royaltyPercent, marketingFeePercent?, supplyMarkupPercent?, active? }` (numbers or numeric strings). `franchise` is ignored when
ownership is COMPANY_OWNED. Response `{ outlet, cloned }`; `cloned` has one key per selected part (0 when nothing to copy) and the
extra key **`areas`** next to `floor` (`floor` = tables copied, `areas` = areas copied) for the "Copied: 3 areas, 24 tables" toast.
`PUT /outlets/:id/franchise` returns the franchise object above.

`GET /menu/outlet-prices?outletIds=&categoryId=&search=`:
```
{ outlets: [{ id, name, code }],
  rows: [{ productId, name, categoryId, categoryName, basePrice: "350.00",
           cells: [{ outletId, price: "385.00" | null, listed, is86 }],
           variants: [{ variantId, name, basePrice, cells: [{ outletId, price: string | null }] }] }],
  combos: [{ comboId, name, basePrice, cells: [{ outletId, price: string | null, listed }] }] }
```
`price` in a cell is the **override** (null = base price). Combos are omitted when `categoryId` is given. `cells` follow the order of `outlets`.
Without `menu.central` (or in a franchise session) the matrix has the caller's current outlet only.

`PUT /menu/outlet-prices` body as the plan; `price` is a decimal string (max 2 dp) or `null`; `listed` is for products and combos only
(`CHANGE_INVALID` on a variant). Each change needs exactly one of `productId|variantId|comboId` (`CHANGE_TARGET_INVALID`) and a
`price` or `listed` (`CHANGE_INVALID`). Unknown ids: `PRODUCT_NOT_FOUND` / `VARIANT_NOT_FOUND` / `COMBO_NOT_FOUND` (400). Several changes
of one target merge, last value per field wins; `updated` = number of merged targets. One audit row `menu.outletPrice` per outlet
touched (`entity: Outlet`, metadata `{ outletId, count, changes[<=200] }`), one `menu.updated { reason: 'outletPrice' }` event per outlet.

`POST /menu/outlet-prices/bulk` -> `{ changes: [{ productId, variantId: string | null, name, from: "350.00", to: "385.00" | null }] }`:
- `from` is the outlet's **current effective** price, `to` the new override (null = clear).
- Variant rows are named `"<product> (<size>)"`.
- `PERCENT` is applied to the base price, rows whose new price equals the current effective price are skipped.
- `CLEAR` lists only existing overrides.
- No `categoryIds`/`productIds` = every active product.
- `PERCENT` without `percent` is `PERCENT_REQUIRED`.
- `percent < -100` is `PERCENT_INVALID`.
- Combos are not part of bulk.

`GET /menu/pos` product: `price` = effective (outlet) price, new `basePrice`, `is86` of the current outlet; variants also get `basePrice`; combos get
`basePrice` and the outlet `price`. Unlisted products, unlisted combos and combos with an unlisted part are left out.

`GET /products` and `GET /products/:id`: each product has `is86` for the current outlet. `POST /products/:id/86` returns the product with `variants` and the new `is86`.

## Deviations (with reasons)

1. **Clone part meaning**: the plan names `settings` and `tax` but the schema has no per-outlet tax rows (tax classes are tenant-wide). I split
   `OutletSettings`: `settings` = order prefix + country code (+ the source timezone when the request names none), `tax` = service charge %, its order
   types and rounding mode. The invoice prefix is never copied (it must be unique).
2. **`floor` copies only active areas and tables**; `stockLocations` copies active locations and only stock levels with a par > 0 (on hand 0); `printers` copies active printers
   offline plus all station routes (a route pointing at a printer outside the copy keeps a null printer).
3. **Franchise terms hidden from the picker list** (see above) for callers without `outlets.manage`/`franchise.manage` VIEW.
4. **A franchise session never gets multi-outlet price access**, even with `menu.central`: `allowedOutletIds` = its own outlet (needed because
   the outlet-prices routes are not `@CompanyScope()`, a franchise admin may set its own prices).
5. **Ownership change to COMPANY_OWNED deactivates the agreement** (`active = false`), it is not deleted.
6. **Printed bill** also carries the legal name and GSTIN (files in `modules/printing`, outside my list, minimal and optional fields); pilot step 8 says "Pollachi bills carry ...".
7. `ProductsService.findAll/findOne/create` now take `auth` (signature change; only the controller calls them).
8. Audit for outlet-price writes is one row per outlet per request (not per cell) to keep bulk requests small.

## Files touched outside my list

`modules/printing/{print-renderer,print.service,printing.repository}.ts` and the renderer spec (legal name and GSTIN on the bill);
`app.module.ts` (registers `MenuOutletsModule`); `modules/orders/orders.repository.ts` (outlet-row reads for the resolver, my "repository reads").

## Specs

`order-line-resolver.spec.ts` (new), `menu.service.spec.ts` (un-skipped and rewritten + outlet cases), `stock-ledger.service.spec.ts` (outlet scope of the
auto-86 writes), `products.service.spec.ts`, `menu-outlets.service.spec.ts`, `outlets.service.spec.ts`, `clone-setup.spec.ts`, `outlet-rules.spec.ts`,
`outlet-settings.service.spec.ts`, `invoice-header.spec.ts`, `print-renderer.spec.ts` (+1 case).

## Open risks

- Never compiled. Most likely CI failures: a Prisma input type in `outlets.repository.ts` (`readCloneSource` result vs `SourceSetup`, the `createMany` inputs in
  `clone-setup.ts`), `toThrow(expect.objectContaining(...))` in `outlet-rules.spec.ts`, or the `jest.spyOn` on `clearOutletOwnershipCache` in `outlets.service.spec.ts`
  (if ts-jest emits non-configurable exports, spy on the module differently).
- Stock auto-86: `auto86ProductsUsing` filters on the product's recipes (any variant), as before, but now per outlet row. A product without a `ProductOutlet` row for the outlet
  cannot be auto-86'd-and-restored before it is 86'd once (the row is created at the first auto-86, which is fine).
- Existing tenants whose outlets share the prefix `INV` keep sharing a series (see M-A); `INVOICE_PREFIX_TAKEN` only guards changes.

## Requests

- **M-E**: use the shapes above. `GET /outlets` already carries everything for the cards; a wizard's "copy setup" step sends
  `cloneFrom: { outletId, parts }` with `parts` from the ten names (all checked by default). The menu matrix `cells[].price` is the override (null = base),
  so show "Base ₹<basePrice>". The `menu.central` check for "only your column" can be mirrored client-side, the server enforces it (`OUTLET_SCOPE` 403).
  `GET /products` rows have `is86` for the current outlet (the availability screen and product editor keep working unchanged).
- **M-C**: `StockLedgerRepository.setEightySix(tx, productId, is86, auto86, { outletId, tenantId })`, `findProductsForEightySix(tx, ids, outletId)` and
  `auto86ProductsUsing(tx, itemIds, outletId)` gained the outlet argument; if you add fake-repo methods in `stock-ledger.service.spec.ts` keep those signatures.
- **M-D**: nothing needed. `OutletView.franchise` / `FranchiseAgreement` rows are written with `outletId` unique; deactivation sets `active = false`.
- **Planner**: merge note: `stock-ledger.service.ts` has 4 one-line edits in the auto-86 functions only.
