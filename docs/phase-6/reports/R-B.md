# R-B report: CRM backend, loyalty, POS + payments integration

## Files changed
New, all under `backend/src/modules/crm/`: `crm.module.ts`, `crm.controller.ts` (`CrmController` + `CrmOrdersController`), `crm.service.ts`, `crm.repository.ts`, `crm-import.service.ts`, `crm-hooks.ts`, `crm-view.ts`, `crm-phone.ts`, `csv.ts`, `dto/crm.dto.ts`, `crm-test-kit.ts`, and specs `csv.spec.ts`, `crm.service.spec.ts`, `crm-loyalty.spec.ts`, `crm-import.service.spec.ts`, `crm-hooks.spec.ts`.

Edited **outside** `modules/crm/` (every block is marked `// Phase 6 R-B`):
- `backend/src/app.module.ts`: import + `CrmModule` after `ReservationConfigModule`.
- `backend/src/modules/payments/payments.service.ts`: import `CrmHooks`; new last optional ctor param `@Optional() crmHooks?: CrmHooks` (after `guestHooks`); LOYALTY validation + redeem call in the create loop; tip skips the LOYALTY line; `crmHooks?.onOrderPaid` right after `tabs.onOrderPaid`; refund ratios computed before the refund row + `onRefund` after it; a comment at `hasCash` (no logic change).
- `backend/src/modules/payments/dto/payment.dto.ts`: `PaymentLineDto.points?`.
- `backend/src/modules/payments/payments.loyalty.spec.ts` (new).
- `backend/src/modules/orders/order-view.ts`: `ViewContext.customer?`, `customer` on the view.
- `backend/src/modules/orders/orders.repository.ts`: `viewContext` loads the customer.
- `backend/src/modules/orders/order-view.customer.spec.ts` (new).
- `backend/src/modules/queue/queue.service.ts`: import, new last optional ctor param `@Optional() crm?: CrmHooks`, one `findOrCreateByPhone` call in `createEntry`.
- `backend/src/modules/queue/queue.crm-link.spec.ts` (new).
- `backend/src/modules/guest/guest-ordering.service.ts`: new last optional ctor param `@Optional() crm?: CrmHooks`; `attachGuestOrder` after a new QR order is created.

Merge hot spots with R-C: `payments.service.ts` (ctor tail, create loop, refund) and `queue.service.ts` (ctor tail, `createEntry`).

## CrmHooks (`modules/crm/crm-hooks.ts`, global module `CrmHooksModule`, bound by `CrmService.onModuleInit`)
```ts
type CrmSource = 'STAFF'|'POS'|'RESERVATION'|'QUEUE'|'IMPORT'|'GUEST_QR';
class CrmHooks {
  onOrderPaid(tx, orderId): Promise<void>;                                  // no-op unbound
  onRefund(tx, orderId, refundRatio, previousRatio = 0): Promise<void>;     // cumulative ratios 0..1
  redeem(tx, { orderId, paymentId, points, amount, amountDue, createdById }): Promise<void>; // throws LOYALTY_*; unbound -> LOYALTY_NO_CUSTOMER
  findOrCreateByPhone(tx, { tenantId, name, phoneE164, source }): Promise<{ id: string; created: boolean } | null>; // null if CRM not loaded
  attachGuestOrder(orderId, phone): void;                                   // fire-and-forget
}
```
**For R-C:** `findOrCreateByPhone(tx: Prisma.TransactionClient, { tenantId: string; name: string; phoneE164: string /* E.164 */; source: CrmSource }) -> Promise<{id, created} | null>`. Inject `@Optional() private crm?: CrmHooks` (import from `../crm/crm-hooks`, never CrmModule). It is also on `CrmService` (exported by CrmModule). Existing profile is returned untouched (never renamed); a new one gets consent off and the first tier. Race-safe (`createMany skipDuplicates` then re-read). Store the returned `id` as `Reservation.customerId`.

## Decisions
- **Order routes in the CRM module.** `PUT /orders/:id/customer` and `GET /orders/:id/loyalty` live in `CrmOrdersController` (`@Controller('orders')`), not `OrdersController`, so OrdersModule never imports CrmModule. CrmModule imports OrdersModule (for `OrdersService.findOne`, which now returns `customer`). Order-view `customer.tier` is the tier **key** string (`{id,name,tier,pointsBalance}`), like `ReservationView.customer.tier`.
- **Liquor:** `readStoredTax(item.taxBreakdown).snapshot.isLiquor` per non-voided item, amount = `lineTotal`; `total` = order `grandTotal`; `paidByPoints` = sum of positive PAID LOYALTY payments. Uses R-A's `eligibleAmount`/`earnPoints`.
- **Earn** uses the multiplier of the tier held **before** the order. Tier moves **up only** on payment (D-3); refunds never change the tier.
- **Redeem** (inside settle, right after the LOYALTY payment row is created): customer must exist and not be erased; `|amount - points x pointValue| <= 0.01`; `minRedeemPoints <= points <= maxRedeemable cap` where the cap is a share of the amount due before this payment (`dueNow`); then guarded `updateMany ... pointsBalance >= points` with `count === 1` else `LOYALTY_INSUFFICIENT` (409). REDEEM ledger line carries `paymentId`. One LOYALTY line per payment call.
- **New error codes** (additions, not renames): `LOYALTY_POINTS_MISMATCH` 400 (amount does not match points, missing/zero points), `REASON_REQUIRED`, `EMAIL_INVALID`, `BIRTHDAY_INVALID`, `ROW_FAILED` (import). `LOYALTY_OVER_LIMIT` is also used for "loyalty switched off", the minimum, and a second LOYALTY line.
- **Refund:** payments computes the cumulative refunded share of the original positive payments (`before`/`after`, from `b.payments` read before the new row). CRM keeps reversals idempotent against the ledger: take-back and give-back are `reverseFor(cumulative)` minus the REVERSE rows already written for the order (negative = earn take-back, positive = redeem give-back). Spend is reduced by `(grandTotal - paidByPoints) x (after - before)`, floored at 0. Visits kept. Take-back is capped at the current balance (balance never goes negative), so the ledger still equals the balance.
- **Segments:** `lapsed` = `lastVisitAt <= now - lapsedDays` (never-visited customers excluded, erased excluded); `birthday_week` loads `(id, birthday)` of customers with a birthday and filters in memory with `birthdayInWeek` in the outlet timezone, then queries by id.
- **CSV import:** hand-written RFC 4180 parser (`csv.ts`), no new dependency. Blank mobile creates a phone-less profile. Existing phone: only empty email/birthday are filled; name and consent are never touched; `updated` counts only rows that changed something. `errors[].row` is the line number in the file (header = line 1). Per-row failures become `ROW_FAILED`. >2 MB (multer limit) / >5000 rows / no `name` header / bad quoting are `CSV_INVALID`.
- **Erase** also updates the customer's reservations (matched by `customerId` or the old `phoneHash`): `guestName` "Erased customer", `phoneE164`/`phoneHash` null (direct Prisma update in `CrmRepository.erase`, R-C owns the module). Queue entries are not touched.
- **Ledger / POST points / erase / import** return 200 (not 201); only `POST /crm/customers` returns 201.
- `POST /crm/customers` accepts an optional `source: 'STAFF' | 'POS'` (POS chip quick-create).
- `GET /crm/customers/:id` -> `reservationsUpcoming` is a **slim** shape (`id, guestName, partySize, startAt, endAt, status, deposit:{status,amount}`), not R-C's full `ReservationView` (avoids importing R-C code). Planner/R-C can swap it later.
- Guest QR: `attachGuestOrder` runs only when a new order is created for a round; it normalises the participant phone with `normalisePhone` and attaches an existing, non-erased customer. No profile is created.

## Deviations / things to look at
- `CrmHooks.onRefund` has a 4th argument `previousRatio` (default 0) beyond the contract's `(tx, orderId, refundRatio)`.
- `RedeemInput.amountDue` is the order's balance due **before** the payment (same basis as `GET /orders/:id/loyalty`).
- Hook errors are not swallowed: a CRM failure inside `onOrderPaid`/`findOrCreateByPhone` rolls the surrounding transaction back (a swallowed SQL error would leave the Postgres transaction aborted anyway). `legacyRefund` (old `/payments/:id/refund`) does not call the CRM.
- Day-close groups payments by method string, so LOYALTY shows as its own method row; I did not touch day-close.
- Not done: a spec for the guest-ordering attach call (the hook itself is covered in `crm.service.spec.ts` and `crm-hooks.spec.ts`).

## Untested
No toolchain: nothing compiled or run (tsc, prisma generate, jest). I checked every import and Prisma field by reading the schema (`Customer`, `LoyaltyEntry`, `Order.customerId`, `Reservation`) and the real types of the payments/orders code. Things CI may flag: `orderBy: { lastVisitAt: { sort, nulls } }` (needs Prisma >= 5.? with the GA `nulls` option; installed range is `^5.10`), `createMany({ skipDuplicates })` through the tenant extension, and `Customer` etc. not being in `TenantScopedDelegate` (I always pass `tenantId` on creates).
