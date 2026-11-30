import { Global, Injectable, Logger, Module } from '@nestjs/common';
import { PaymentMethod, Prisma } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';

/** What a guest reply (WhatsApp) can ask of a booking. */
export type GuestReplyAction = 'CONFIRM' | 'CANCEL' | 'STATUS' | 'UNKNOWN';

export interface ReservationDepositInput {
  orderId: string;
  outletId: string;
  /** Method of the payment line that carries RESERVATION_DEPOSIT_REFERENCE. */
  method: PaymentMethod;
  amount: Prisma.Decimal | number | string;
}

/** What ReservationsService binds on module init. */
export interface ReservationHandlers {
  protectedTableIds(outletId: string, now: Date): Promise<Set<string>>;
  applyDeposit(tx: Prisma.TransactionClient, input: ReservationDepositInput): Promise<void>;
  onOrderPaid(tx: Prisma.TransactionClient, orderId: string): Promise<void>;
  guestReply(reservationId: string, action: GuestReplyAction, lastReply: string, now: Date): Promise<void>;
}

/**
 * Hook the queue, payments and WhatsApp inbound code call into reservations (Phase 6 R-C). Like QueueHooks it
 * lives in a tiny file with no import of the reservations module, so those modules inject it (as `@Optional()`)
 * without a circular import. ReservationsService binds the real handlers on module init; until then every
 * call is a harmless default (no protected tables, no auto-complete) except `applyDeposit`, which refuses.
 */
@Injectable()
export class ReservationHooks {
  private readonly logger = new Logger(ReservationHooks.name);
  private handlers: ReservationHandlers | null = null;

  bind(handlers: ReservationHandlers): void {
    this.handlers = handlers;
  }

  /** Tables of active bookings starting within `protectForWalkInMinutes`. Never throws: the queue must keep working. */
  async protectedTableIds(outletId: string, now: Date = new Date()): Promise<Set<string>> {
    const h = this.handlers;
    if (!h) return new Set();
    try {
      return await h.protectedTableIds(outletId, now);
    } catch (e) {
      this.logger.warn(`protectedTableIds failed: ${(e as Error).message}`);
      return new Set();
    }
  }

  /** Inside settle: validates and applies a reservation deposit line. Throws an apiError when it cannot be applied. */
  async applyDeposit(tx: Prisma.TransactionClient, input: ReservationDepositInput): Promise<void> {
    if (!this.handlers) {
      throw apiError(409, 'RESERVATION_DEPOSIT_UNAVAILABLE', 'Reservation deposits are not available');
    }
    await this.handlers.applyDeposit(tx, input);
  }

  /** Inside settle, next to `tabs.onOrderPaid`: completes a SEATED booking whose tables have no unpaid order left. */
  async onOrderPaid(tx: Prisma.TransactionClient, orderId: string): Promise<void> {
    if (!this.handlers) return;
    await this.handlers.onOrderPaid(tx, orderId);
  }

  /** Inbound WhatsApp reply for a booking (CONFIRM / CANCEL / STATUS / other). */
  async guestReply(reservationId: string, action: GuestReplyAction, lastReply: string, now: Date = new Date()): Promise<void> {
    if (!this.handlers) return;
    await this.handlers.guestReply(reservationId, action, lastReply, now);
  }
}

/** Global, no dependencies: safe for any module to rely on. ReservationsModule imports it so it is always loaded. */
@Global()
@Module({ providers: [ReservationHooks], exports: [ReservationHooks] })
export class ReservationHooksModule {}
