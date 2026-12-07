# N-A report: foundations (data model, permissions, accounts, math, secret box, hooks, seed)

Branch `phase10/n-a`. Nothing could be compiled or run here (no toolchain); CI is the first compile. Every Prisma
name was read from `schema.prisma` and the Phase 9 migration was used as the SQL template.

## Built
- **Schema** (`backend/prisma/schema.prisma`): the section 2.1 enums and models exactly as specified, plus
  `Product.channels` / `foodType`, `Order.channelId` / `onlineOrderId` (unique) / `ecoTax`, and the new enum values
  (`PaymentMethod.AGGREGATOR`, `OrderSource.AGGREGATOR|ONLINE`, `QueueMessageKind.ONLINE_OTP|ONLINE_UPDATE`,
  `JournalSource.AGGREGATOR_SETTLEMENT`). Only one relation is declared: `OnlineOrderEvent.onlineOrder`
  (FK, ON DELETE CASCADE). Everything else is plain ids, as the plan has it.
- **Migration** `20261219100000_online_channels/migration.sql`, hand-written in the Phase 9 style. New enum values are
  added but never used in data statements. Data steps: `DELIVERY` added to `products.channels` for every active,
  non-deleted product with a category and price > 0 whose tax class (product's, else category's) is not liquor;
  permissions and persona grants for existing tenants; chart accounts via the next-free-code DO block.
- **Permissions** (`catalog.ts`, sort orders 38-40): `online.orders` (Sales), `online.manage` (Admin),
  `online.settlements` (People & money). Grants per the N-A table; `outletadmin` gets `online.orders` and
  `online.manage` only (so `online.settlements` joins its exclusion list). SQL grants and the Dart constants
  (`Perm.onlineOrders|onlineManage|onlineSettlements`) match. `catalog.spec.ts` updated and extended.
- **Chart accounts** (`default-chart.ts` + migration): 1080 Aggregator receivable (AGGREGATOR_RECEIVABLE),
  1210 TDS receivable (TDS_RECEIVABLE), 4910 Delivery & packaging charges (DELIVERY_CHARGES),
  6140 Aggregator commission (EXP_AGGREGATOR_COMMISSION), 6150 Aggregator other deductions (EXP_AGGREGATOR_OTHER).
  Parents are 1000 / 1000 / 4000 / 6000 / 6000 (1210 is not under the GST input group 1200). Spec added.
- **`modules/online/online-math.ts`** + spec (every exit number, hours past midnight, all branches), reusing
  `adjustPrice` and `gstSplit` from `multi-outlet-math.ts` and `zonedInstant` from `reservation-math.ts`.
- **`common/crypto/secret-box.ts`** + spec: AES-256-GCM, `encrypt`, `decrypt`, `isConfigured`, format
  `v1:<iv>:<tag>:<cipher>` (base64 parts). Each function takes an optional env object (default `process.env`) so
  callers and specs need no global state.
- **`modules/online/online-hooks.ts`** (`OnlineHooks` + `@Global()` `OnlineHooksModule`) and `online.module.ts`
  skeleton registered in `app.module.ts`, after FranchiseModule. Spec for the hooks.
- **Seed** `seedOnlineChannels` (after `seedMultiOutlet`), idempotent.
- `TENANT_MODELS` gets OnlineChannel, ChannelCredential, OnlineChannelItem, OnlineOrder, ChannelSyncJob,
  AggregatorSettlement (not OnlineOrderEvent: no tenantId). As in Phase 9 they are not in `TenantScopedDelegate`,
  so creates must pass `tenantId` explicitly (rule 0.3).

## Files touched outside my list
- `backend/src/common/tenancy/tenant-scope.extension.ts` (TENANT_MODELS, as Phase 9 did).
- `backend/src/modules/queue-messaging/queue-templates.ts`: placeholder `ONLINE_OTP` / `ONLINE_UPDATE` entries
  marked `// N-E replaces` (the only exhaustive `Record<Enum, ...>` that broke; `meta.provider.ts` uses `Partial`).
- `backend/src/app.module.ts`: import and registration of `OnlineModule`.
- `backend/src/modules/accounting-config/accounting-setup.service.spec.ts`: one test for the five accounts.
- `backend/src/common/permissions/catalog.spec.ts`: the exact `outletadmin` removed-keys list now includes
  `online.settlements`, plus two new tests.
- `backend/src/modules/modifiers/dto/modifier-group.dto.ts`: `MODIFIER_CHANNELS` now includes `DELIVERY` so
  `showOn` accepts it (PLAN 2.1).
- `backend/src/modules/accounting/posting-rules.ts` was NOT touched: `paymentAccountKey` falls back to SUSPENSE for
  `AGGREGATOR` until N-D maps it to `AGGREGATOR_RECEIVABLE`.

## Seeded (tenant `default`, outlet MAIN)
- Channels SWIGGY and ZOMATO: MOCK, enabled, `storeRefId` = `MAIN`, accept-within 180 s, prep 20 min, auto-accept
  off; Swiggy markup 10 % NEAREST_5, Zomato 0 %. OWN: provider NONE, enabled, pickup + delivery, pincodes
  641002 and 641004, fee 40, free above 1,000, minimum 200, packaging 20, prep 20, delivery 30, schedule days 0,
  hours 11:00-23:30 every day (hours only on OWN).
- No `ChannelCredential` rows (none needed for Mock). No new logins.
- `foodType`: Chicken Biryani NON_VEG, Paneer Butter Masala VEG, Chicken Wings (8 pc) NON_VEG, Masala Peanuts VEG,
  Chocolate Brownie EGG, Paneer Tikka VEG. All six get `DELIVERY` in `channels`.
- Images: the seed sets `Product.imageUrl` to `/demo-images/<slug>.jpg` on five items and leaves the brownie
  without one. These files do not exist; the value only makes "has image" true. N-B must compute `hasImage` as
  `imageUrl` set OR a `ProductImage` row, otherwise nothing but a real upload would pass.
- Existing products are only filled where empty (foodType null, imageUrl null), so admin edits survive a re-seed.

## Deviations and interpretations
1. `realisation` takes three arguments `(net, commission, otherDeductions)`, not the single "commission+deductions"
   of the plan sketch: the exit numbers need 22.0 % from the commission alone and 73.0 % after commission, GST,
   TDS and other (263 / 1,195 and 872.66 / 1,195). `otherDeductions` = commission GST + TDS + other.
2. `canTransition` also allows FOOD_READY -> COMPLETED for self-delivered orders (own pickup, PLAN 2.5 `complete`
   says pickup goes FOOD_READY -> COMPLETED). `kind === 'OWN'` always counts as self-delivered. Platform-driven
   cancels of PARTNER orders after ACKNOWLEDGED (webhooks) are not allowed by this function; N-C/N-B must not use
   `canTransition` to gate those (PLAN 2.5 says they void the POS order).
3. `slotTimes` returns `[]` when `scheduleDays` is 0 (ASAP only). For n > 0 it lists 15-minute slots from
   now + prep + delivery (rounded up) through the end of the local day n days ahead, inside the hours, as ISO
   instants. Pass `deliveryMinutes` 0 for pickup.
4. `isOpen.opensAt` is the outlet-local "HH:MM", prefixed with the weekday ("Fri 18:00") when not today; for PAUSED
   it is when the pause ends. Hours `null` = always open, `[]` = never. A window with close <= open runs past
   midnight (equal = 24 h).
5. `ownQuote` takes `taxRate` as a percent (5 = 5 %); `modifiers[].price` is per line unit, optional `qty` (default
   1); packaging is charged only for a non-empty cart; `OwnQuote` also returns `taxable`.
6. `aggregatorTotals` never returns a negative total (clamped at 0).
7. `OnlineHooks` swallow and log handler errors (they run after the main commit). `notify(order, event)` is on
   `OnlineHooks` with `OnlineNotifier { notify(order, event) }` and events
   `ACCEPTED | READY | DISPATCHED | DELIVERED | CANCELLED`. `onPlaced(onlineOrderId)` carries only the id.
8. `OnlineModule` imports only the hooks module; N-B..N-E add their modules on the marked lines.

## Requests
- N-D: map `AGGREGATOR` to `AGGREGATOR_RECEIVABLE` in `paymentAccountKey` (posting-rules.ts) and handle the new
  `OrderSource` values wherever sources are listed.
- N-B: expose `isAggregatorKind`, `CANCEL_REASON_CODES`, `OnlineLine`, `OpeningHour` from `online-math.ts` for
  validation DTOs; the 86 hook call is `OnlineHooks.onAvailabilityChanged(outletId, productIds, available)`.
- Planner: product DTOs/editor need `channels` and `foodType` (N-F, plus whoever owns `products.service`);
  `ModifierGroup.showOn` now accepts `DELIVERY` (no validation was changed here, check the DTO's allowed list).
- Planner: if CI drift check complains, the usual suspects are the `Product.channels` default and the TEXT[] defaults
  in `online_channels`; both follow the Phase 2 / Phase 9 spelling.
