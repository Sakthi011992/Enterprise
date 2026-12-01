# R-C report: reservations backend + messaging extension

## Files
New, `backend/src/modules/reservations/`:
- `reservations.module.ts`, `reservations.controller.ts` (host API + `GET /orders/:id/reservation-deposit`), `reservations-public.controller.ts`
- `reservations.service.ts` (create/update/transitions/seat/deposit/remind/hooks), `reservations-public.service.ts`, `reservations-jobs.service.ts`
- `reservations.repository.ts`, `reservation-hooks.ts` (`ReservationHooks` + global `ReservationHooksModule`), `reservation-rate-limiter.ts`
- Pure: `reservation-time.ts`, `reservation-vars.ts`, `reservation-view.ts`, `reservations.types.ts`; `dto/reservations.dto.ts`
- Specs: `reservations.service.spec.ts`, `reservations-jobs.service.spec.ts`, `reservations-public.service.spec.ts`, `reservation-time.spec.ts` (also covers vars and view), `reservations.controller.spec.ts`; `reservations-test-kit.ts` (jest-free fakes)

Edited outside `modules/reservations/`:
- `backend/src/app.module.ts`: `ReservationsModule` after `ReservationConfigModule`
- `backend/src/modules/payments/payment-references.ts`: `RESERVATION_DEPOSIT_REFERENCE`
- `backend/src/modules/payments/payments.service.ts` (`// Phase 6 R-C` blocks): optional `ReservationHooks` as the last constructor param; `applyDeposit` per deposit line before the payment rows are written; `hasCash` ignores the new reference; `reservationHooks.onOrderPaid` right after `tabs.onOrderPaid`
- `backend/src/modules/payments/payments.service.spec.ts`: `build()` takes an optional hooks arg; new describe
- `backend/src/modules/queue/queue.service.ts`: optional `ReservationHooks` as the last constructor param; `suggestions` and `onTableFreed` skip protected tables
- `backend/src/modules/queue/queue.service.spec.ts`: protection tests
- `backend/src/modules/queue/queue.types.ts`: `QueueInboundResult.handled` gains `'CONFIRM'`, new optional `reservationId`
- `backend/src/modules/queue-messaging/`: `queue-messaging.service.ts` (`enqueueReservation`), `queue-messaging.repository.ts` (`reservationId` on create/inbound, `findReservation`, `findUpcomingReservationsByPhoneHash`), `queue-sender.service.ts` (booking variable rebuild, SMS fallback keeps `reservationId`), `queue-inbound.service.ts` (routing), `queue-templates.ts`, `providers/meta.provider.ts`, plus their specs
- `backend/.env.example`: `WHATSAPP_TPL_RES_CONFIRMED`, `WHATSAPP_TPL_RES_REMINDER`

## `ReservationHooks` (file `reservations/reservation-hooks.ts`)
Same pattern as `QueueHooks`: a plain injectable in a `@Global()` module (`ReservationHooksModule`, imported by `ReservationsModule`); `ReservationsService.onModuleInit` calls `bind(...)`. Consumers inject it `@Optional()`.
```ts
protectedTableIds(outletId: string, now?: Date): Promise<Set<string>>      // never throws; empty set when unbound
applyDeposit(tx, { orderId, outletId, method: PaymentMethod, amount }): Promise<void>  // throws apiError; unbound -> 409 RESERVATION_DEPOSIT_UNAVAILABLE
onOrderPaid(tx, orderId): Promise<void>                                    // no-op when unbound
guestReply(reservationId, action: 'CONFIRM'|'CANCEL'|'STATUS'|'UNKNOWN', lastReply: string, now?): Promise<void>
```
Used by: `PaymentsService` (applyDeposit, onOrderPaid), `QueueService` (protectedTableIds), `QueueInboundService` (guestReply).

## Decisions
- **D-9: SEATED auto-completes.** `onOrderPaid` (called in the paid transaction, after the order is PAID) finds SEATED bookings on the order's table seated in the last 24 h; if no order on any of their tables created since `seatedAt` is still unsettled (status not PAID/CLOSED/VOID/REFUNDED), it moves them to COMPLETED (`closedReason 'paid'`). The manual `/complete` stays. Caveat: the realtime event goes out inside the payment transaction, before commit; the client just refetches.
- **Double-booking guard:** in the create/update transaction, `lockTables` runs `SELECT "id" FROM "dining_tables" WHERE "id" = ANY($1::text[]) ORDER BY "id" FOR UPDATE` first (explicit tables, or all bookable tables of the outlet when auto-assigning), then overlaps are re-read, then the insert. Spec asserts `lock` precedes `insert`. Auto-assign serialises bookings per outlet (fine at this volume).
- **Deposit on the bill:** line `{method: <depositMethod>, amount, reference: RESERVATION_DEPOSIT}`. `applyDeposit` finds the SEATED booking (last 24 h) on the order's table with a PAID deposit, requires the same method, `0 < amount <= deposit`, then compare-and-sets PAID to APPLIED with `depositOrderId`. An amount below the deposit still consumes the whole deposit (the rest is for staff to settle). Errors: `RESERVATION_DEPOSIT_UNAVAILABLE` 409, `DEPOSIT_METHOD_MISMATCH` 400, `DEPOSIT_EXCEEDS` 400, `DEPOSIT_ALREADY_APPLIED` 409. Never opens the drawer. Day close counts the line as its own method (no change needed; same as the tab deposit).
- **Cash drawer paid-in:** the cash-drawer module has only a "no sale" open; there is no paid-in or `CashMovement` concept. **Known gap:** a CASH deposit taken at booking is not recorded as cash in; applying it on the bill also isn't a drawer event.
- **Released tables:** the schema has no "reserved by booking" marker. Cancel/no-show frees a table only when (a) the booking's reserve window had begun (`now >= startAt - reserveTableBeforeMinutes`, so the job may have set it), (b) the table is still RESERVED, and (c) no other open booking on it starts within the reserve window from now. A table a host set to RESERVED by hand inside that window would also be freed. After commit `QueueHooks.tableFreed` is called for each freed table.
- **Phone and consent (host API):** a phone is kept without WhatsApp consent (it links the customer profile); only the messages need consent. `CONSENT_REQUIRED` is therefore raised only by the public booking, not `POST /reservations` (deviation from 2.5, which lists it for the host API too).
- **Consent snapshot:** `whatsappConsent` is stored false when there is no phone.
- **Messages:** RES_CONFIRMED on create when CONFIRMED, on confirm (unless a RES_CONFIRMED or RES_CONFIRM_ACK already went out), and on PATCH status to CONFIRMED. UNCONFIRMED online bookings get no message until the reminder (which tells them to reply CONFIRM) or a host confirm. STATUS reply re-sends the RES_CONFIRMED text. Reply UNKNOWN gets the queue's HELP text (its wording mentions "5 MIN" and the queue; no booking-specific help copy in the contract).
- **Template mode (Meta):** RES_CONFIRMED params `name, party, outlet, date, time, statusUrl`; RES_REMINDER params `party, outlet, time` (documented in `queue-templates.ts` and `.env.example`). RES_CANCELLED/NO_SHOW/CONFIRM_ACK go as session text, so they can fail outside the 24 h window with the Meta driver.
- **Inbound routing:** active queue entry today first (unchanged). Else an open booking (UNCONFIRMED/CONFIRMED) with `startAt` from 2 h ago to 24 h ahead, earliest first (the 2 h look-back lets a late guest still reply). Else the old path (HELP). Only active when `ReservationHooks` is injected, so the existing specs are unaffected.
- **Validation:** `SLOT_CLOSED` (409) for a host booking outside the opening window (any minute, not only the slot grid); online bookings must sit on the slot grid, be in the future and within `maxDaysAhead` (`TOO_FAR_AHEAD` 400), else `SLOT_UNAVAILABLE`. Max 2 open online bookings per phone: `TOO_MANY_BOOKINGS` 409. Limits: 10 books/min/IP, 3/hour/phone, 10 cancels/min/IP, 120 reads/min/IP (own `ReservationRateLimiter`).
- **Public info while online booking is off:** 200 with `onlineBooking: false`, empty slots (the page shows its off state); `ONLINE_BOOKING_OFF` 403 only on POST.
- **PATCH** accepts `status` (UNCONFIRMED to CONFIRMED sends RES_CONFIRMED) and `deposit` (same rules as `/deposit`). A time or party change re-checks table conflicts under the lock (excluding itself), resets `reminderSentAt`/`holdAlertedAt` on a time change, recomputes a not-yet-paid required deposit on a party change.
- **Job order per open booking** (`ReservationsJobsService`, 60 s, system): auto no-show; hold alert (`reservation_hold` to holders of `reservations` at EDIT, `holdAlertedAt` once); FREE to RESERVED while `startAt - reserveBefore <= now < endAt`; reminder once (`reminderSentAt` compare-and-set, consent + phone, only before `startAt`). Off under `NODE_ENV=test`.
- **Extra response fields** (additive): `needsTables` on `ReservationView`; `method` on `GET /orders/:id/reservation-deposit` (the POS needs it for the line).
- `ReservationTable` is never put in a tenant `where`; it is only written via the nested create and `deleteMany/createMany` on `reservationId`, and read through `Reservation.tables`.

## Requests / seams for the planner
- **`../crm/crm.hooks` does not exist in this worktree.** `ReservationsService` imports `CrmHooks` from there (optional) and calls `crm.findOrCreateByPhone(tx, { tenantId, name, phoneE164, source: 'RESERVATION' })`, reading the result as either `{ id }` or a string id. `reservations.service.ts` and every spec that imports it will not compile until R-B is merged. R-B must keep that path, the method name and signature, and export `CrmHooks` as a class (DI token), provided globally or from a module `ReservationsModule` can see (it is `@Optional()`; if R-B's hook is not global, add its module to `ReservationsModule.imports`).
- `payments.service.ts` merge: my edits are the import line, the last constructor param, the block just before `const created: Payment[]`, the line after `tabs.onOrderPaid`, and the `hasCash` expression. R-B's LOYALTY/CrmHooks changes touch the same constructor (both append an optional param: order them, and fix the positional order in `payments.service.spec.ts` `build()` where mine is the 12th argument) and the same `onOrderPaid` spot.
- `queue.service.ts` merge: my edits are the import, the last constructor param, and two one-line guards (`suggestions`, `onTableFreed`). R-B's `findOrCreateByPhone` is in `createEntry`/`create`. The existing queue specs construct `QueueService` positionally with 8 args; mine adds a 9th (only in the new describe).
- `QueueInboundResult` (queue.types.ts) gained `'CONFIRM'` and `reservationId?`.
- `app.module.ts`: `ReservationsModule` is registered after `ReservationConfigModule`; `CrmModule` (R-B) should come after `CrmConfigModule`, order against mine does not matter.
- The queue-sender spec's `setup` repo is extended in my new tests only (`findReservation`, `outletTimezone` assigned onto the mock).

## Untested / unsure
- Nothing compiled or run (no toolchain). Things I'd look at first in CI: Prisma typing of `ReservationUncheckedCreateInput` with nested `tables.create`; the `$queryRaw` array parameter (`ANY(${ids}::text[])`) against Postgres; `Intl` output of `dateLabel` ("Sat, 5 Dec" in `en-IN`; the specs only assert it contains "Sat" and "Dec"); the `jest.fn` generics in `payments.service.spec.ts` (`mock.calls[0][1]`).
- The `reservationId` on `QueueMessage` is not tenant-indexed except by `reservationId` itself; `lastMessages` queries by it (scoped by the tenancy extension).
- `locate()` in the inbound handler hashes with `hashToken` (sha256 hex of E.164), the same value `ReservationsService` stores in `phoneHash`.
- Floor-plan label/"Seat reservation" data (R-E) can use `GET /reservations?date=` (`tables`, `startAt`, `status`); no per-table endpoint was added.
- No refund handling when an order carrying a reservation deposit line is refunded (the deposit stays APPLIED).
