import { Global, Injectable, Logger, Module } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';

/**
 * Hooks the payments, queue, reservations and guest paths call into the CRM (PLAN 2.4). Like QueueHooks, it
 * lives in a small file with no import of CrmModule, so those modules inject it as `@Optional()` without a
 * circular import. CrmService binds the real handlers on module init; until then every call is a no-op
 * (except `redeem`, which refuses, because points cannot be spent without the CRM).
 */

export type CrmSource = 'STAFF' | 'POS' | 'RESERVATION' | 'QUEUE' | 'IMPORT' | 'GUEST_QR';

export interface FindOrCreateByPhoneInput {
  tenantId: string;
  name: string;
  /** E.164 (use `normalisePhone` from modules/queue/queue-math). */
  phoneE164: string;
  source: CrmSource;
}

export interface CrmCustomerRef {
  id: string;
  /** True when this call created the profile. */
  created: boolean;
}

export interface RedeemInput {
  orderId: string;
  paymentId: string;
  points: number;
  /** The LOYALTY line's amount (rupees). */
  amount: number;
  /** The order's balance due before this payment (rupees); the redeem cap is a share of it. */
  amountDue: number;
  createdById: string | null;
}

export interface CrmHookHandlers {
  onOrderPaid(tx: Prisma.TransactionClient, orderId: string): Promise<void>;
  /** `refundRatio` / `previousRatio`: cumulative refunded share (0..1) of the order's payments after / before this refund. */
  onRefund(tx: Prisma.TransactionClient, orderId: string, refundRatio: number, previousRatio: number): Promise<void>;
  redeem(tx: Prisma.TransactionClient, input: RedeemInput): Promise<void>;
  findOrCreateByPhone(tx: Prisma.TransactionClient, input: FindOrCreateByPhoneInput): Promise<CrmCustomerRef>;
  attachGuestOrder(orderId: string, phone: string): Promise<void>;
}

@Injectable()
export class CrmHooks {
  private readonly logger = new Logger(CrmHooks.name);
  private handlers: CrmHookHandlers | null = null;

  /** Called by CrmService.onModuleInit. */
  bind(handlers: CrmHookHandlers): void {
    this.handlers = handlers;
  }

  get isBound(): boolean {
    return this.handlers !== null;
  }

  /** The paid transition, inside the settle transaction. No-op for orders without a customer. */
  async onOrderPaid(tx: Prisma.TransactionClient, orderId: string): Promise<void> {
    await this.handlers?.onOrderPaid(tx, orderId);
  }

  /** A refund row was written, inside the refund transaction. */
  async onRefund(tx: Prisma.TransactionClient, orderId: string, refundRatio: number, previousRatio = 0): Promise<void> {
    await this.handlers?.onRefund(tx, orderId, refundRatio, previousRatio);
  }

  /** A LOYALTY payment line was written, inside the settle transaction. Throws LOYALTY_* errors. */
  async redeem(tx: Prisma.TransactionClient, input: RedeemInput): Promise<void> {
    if (!this.handlers) throw apiError(400, 'LOYALTY_NO_CUSTOMER', 'Loyalty points are not available');
    await this.handlers.redeem(tx, input);
  }

  /**
   * Returns the customer with this phone, or creates one (consent off, never renames). Runs in the caller's
   * transaction. `null` when the CRM is not loaded.
   */
  async findOrCreateByPhone(tx: Prisma.TransactionClient, input: FindOrCreateByPhoneInput): Promise<CrmCustomerRef | null> {
    return this.handlers ? this.handlers.findOrCreateByPhone(tx, input) : null;
  }

  /** Guest QR order: attach an existing customer by phone, never create one. Fire-and-forget. */
  attachGuestOrder(orderId: string | null | undefined, phone: string | null | undefined): void {
    const h = this.handlers;
    if (!orderId || !phone || !h) return;
    h.attachGuestOrder(orderId, phone).catch((e) => this.logger.warn(`CRM guest attach failed: ${(e as Error).message}`));
  }
}

/** Global, no dependencies: safe for any module to rely on. CrmModule imports it so it is always loaded. */
@Global()
@Module({ providers: [CrmHooks], exports: [CrmHooks] })
export class CrmHooksModule {}
