import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { OrdersService } from '../../orders/orders.service';

/**
 * The three `OrdersService` methods N-D adds (docs/phase-10/PLAN.md 2.6). The lifecycle service depends on this
 * port, not on `OrdersService`, so its specs use a fake. `OrdersExternalAdapter` is the only place that touches
 * the real service: it compiles once N-D's `createExternal` / `settleExternal` / `voidExternal` are merged.
 */
export type ExternalOrderLine = {
  productId: string;
  variantId: string | null;
  qty: number;
  /** Channel price per unit, a decimal string. Used as given (the POS price resolver is bypassed). */
  unitPrice: string;
  modifierOptionIds: string[];
  note: string | null;
};

export type ExternalOrderInput = {
  outletId: string;
  channelId: string;
  onlineOrderId: string;
  source: 'AGGREGATOR' | 'ONLINE';
  type: 'DELIVERY' | 'TAKEAWAY';
  ecoTax: boolean;
  lines: ExternalOrderLine[];
  /** Order-level charges and the merchant-funded discount, decimal strings. */
  packaging: string;
  deliveryFee: string;
  discount: string;
  customerId?: string | null;
  note: string | null;
  /** The online display number ("SWG-4821"); becomes the POS order number. */
  orderNumberHint: string;
};

export type ExternalTender = 'AGGREGATOR' | 'CASH' | 'UPI';

export interface ExternalOrderPort {
  createExternal(tx: Prisma.TransactionClient, input: ExternalOrderInput, auth: AuthUser): Promise<{ id: string }>;
  settleExternal(tx: Prisma.TransactionClient, orderId: string, tender: ExternalTender, auth: AuthUser): Promise<unknown>;
  voidExternal(tx: Prisma.TransactionClient, orderId: string, reason: string, auth: AuthUser): Promise<unknown>;
  /** Existing `OrdersService.send`: prints the KOT/BOT. Called after the accept transaction commits. */
  send(orderId: string, auth: AuthUser): Promise<unknown>;
}

export const EXTERNAL_ORDER_PORT = Symbol('EXTERNAL_ORDER_PORT');

/**
 * Typed adapter over N-D's methods. Compile note: `createExternal`, `settleExternal` and `voidExternal` do not
 * exist on this branch; the planner merges N-D before CI. If N-D's `input` type differs in money types (string
 * vs Decimal) adjust the mapping here, nowhere else.
 */
@Injectable()
export class OrdersExternalAdapter implements ExternalOrderPort {
  constructor(private readonly orders: OrdersService) {}

  createExternal(tx: Prisma.TransactionClient, input: ExternalOrderInput, auth: AuthUser): Promise<{ id: string }> {
    return this.orders.createExternal(tx, input, auth);
  }

  settleExternal(tx: Prisma.TransactionClient, orderId: string, tender: ExternalTender, auth: AuthUser): Promise<unknown> {
    return this.orders.settleExternal(tx, orderId, tender, auth);
  }

  voidExternal(tx: Prisma.TransactionClient, orderId: string, reason: string, auth: AuthUser): Promise<unknown> {
    return this.orders.voidExternal(tx, orderId, reason, auth);
  }

  send(orderId: string, auth: AuthUser): Promise<unknown> {
    return this.orders.send(orderId, auth);
  }
}
