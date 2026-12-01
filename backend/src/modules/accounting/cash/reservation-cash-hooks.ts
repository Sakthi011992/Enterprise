import { Prisma } from '@prisma/client';

/**
 * What the reservations module tells accounting about a booking deposit (Phase 7 A-C, PLAN 2.6 / D-7). An abstract
 * class used as a DI token: `ReservationsService` injects it `@Optional()` and never imports the cash module, so
 * there is no module cycle (same idea as `CrmHooks` / `ReservationHooks`). `CashModule` is `@Global()` and provides
 * it with `useExisting: CashService`. Calls run inside the reservation's own transaction.
 */
export interface ReservationDepositEvent {
  tenantId: string;
  outletId: string;
  reservationId: string;
  guestName: string;
  amount: Prisma.Decimal | number | string;
  /** How the deposit was taken: 'CASH' | 'UPI' | 'CARD'. */
  method: string;
  userId: string | null;
}

export abstract class ReservationCashHooks {
  /**
   * A deposit was recorded as PAID. CASH: a PAID_IN cash movement (counterKey CUSTOMER_DEPOSITS, refType
   * RESERVATION) and its journal, so expected cash at day close includes it. UPI / CARD: Dr clearing / Cr deposits.
   */
  abstract depositReceived(tx: Prisma.TransactionClient, event: ReservationDepositEvent): Promise<void>;

  /**
   * A PAID deposit left the liability on cancel / no-show. FORFEITED: Dr CUSTOMER_DEPOSITS / Cr SALES_OTHER.
   * REFUNDED: the money goes back (CASH: PAID_OUT movement; UPI / CARD: Cr clearing).
   */
  abstract depositReleased(
    tx: Prisma.TransactionClient,
    event: ReservationDepositEvent & { outcome: 'FORFEITED' | 'REFUNDED' },
  ): Promise<void>;
}
