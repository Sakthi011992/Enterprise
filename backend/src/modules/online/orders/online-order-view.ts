import { OnlineChannel, OnlineOrder, OnlineOrderEvent, Prisma } from '@prisma/client';
import { OnlineLine, secondsLeftToAccept } from '../online-math';
import { ExternalOrderLine } from './external-order.port';

/** Statuses that are still being worked (the board's live columns). */
export const ACTIVE_STATUSES = ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED'] as const;

export const readLines = (o: Pick<OnlineOrder, 'lines'>): OnlineLine[] =>
  Array.isArray(o.lines) ? (o.lines as unknown as OnlineLine[]) : [];

/** Any line the POS cannot map to a product yet. */
export const anyUnmatched = (lines: OnlineLine[]): boolean => lines.some((l) => l.productId == null || l.unmatchedReason != null);

/** "9876543210" / "+919876543210" -> "98******10". Only the first and last two digits stay. */
export function maskPhone(phone: string | null | undefined): string | null {
  if (!phone) return null;
  const digits = phone.replace(/\D/g, '');
  if (digits.length < 6) return '*'.repeat(digits.length);
  return `${digits.slice(0, 2)}${'*'.repeat(digits.length - 4)}${digits.slice(-2)}`;
}

export type OnlineOrderSummary = {
  id: string;
  kind: OnlineOrder['kind'];
  displayNumber: string;
  status: OnlineOrder['status'];
  fulfilment: OnlineOrder['fulfilment'];
  deliveredBy: OnlineOrder['deliveredBy'];
  paymentMode: OnlineOrder['paymentMode'];
  customerName: string | null;
  total: string;
  itemsCount: number;
  needsAttention: boolean;
  createdAt: string;
  /** Seconds left to accept while PLACED, else 0. */
  secondsLeftToAccept: number;
  readyBy: string | null;
  riderStatus: string | null;
  orderId: string | null;
};

export function toSummary(o: OnlineOrder, channel: Pick<OnlineChannel, 'acceptWithinSec'> | undefined, now: Date): OnlineOrderSummary {
  return {
    id: o.id,
    kind: o.kind,
    displayNumber: o.displayNumber,
    status: o.status,
    fulfilment: o.fulfilment,
    deliveredBy: o.deliveredBy,
    paymentMode: o.paymentMode,
    customerName: o.customerName,
    total: o.total.toFixed(2),
    itemsCount: readLines(o).reduce((n, l) => n + l.qty, 0),
    needsAttention: o.needsAttention,
    createdAt: o.createdAt.toISOString(),
    secondsLeftToAccept: o.status === 'PLACED' ? secondsLeftToAccept(o.createdAt, channel?.acceptWithinSec ?? 180, now) : 0,
    readyBy: o.readyBy ? o.readyBy.toISOString() : null,
    riderStatus: o.riderStatus,
    orderId: o.orderId,
  };
}

export type OnlineOrderDetail = OnlineOrderSummary & {
  channelId: string;
  platformOrderId: string | null;
  lines: OnlineLine[];
  address: unknown;
  instructions: string | null;
  /** Masked ("98******10") unless the caller has online.orders EDIT. */
  customerPhone: string | null;
  scheduledFor: string | null;
  subtotal: string;
  packaging: string;
  deliveryFee: string;
  discount: string;
  platformDiscount: string;
  tax: string;
  otp: string | null;
  ecoTax: boolean;
  prepMinutes: number | null;
  rider: { name: string | null; phone: string | null; status: string | null } | null;
  acceptedAt: string | null;
  readyAt: string | null;
  dispatchedAt: string | null;
  completedAt: string | null;
  cancelledAt: string | null;
  cancelledBy: OnlineOrder['cancelledBy'];
  cancelReason: string | null;
  events: { id: string; kind: string; fromStatus: string | null; toStatus: string | null; actorId: string | null; message: string | null; createdAt: string }[];
};

const iso = (d: Date | null): string | null => (d ? d.toISOString() : null);

export function toDetail(
  o: OnlineOrder,
  events: OnlineOrderEvent[],
  channel: Pick<OnlineChannel, 'acceptWithinSec'> | undefined,
  canSeePhone: boolean,
  now: Date,
): OnlineOrderDetail {
  const hasRider = o.riderName != null || o.riderPhone != null || o.riderStatus != null;
  return {
    ...toSummary(o, channel, now),
    channelId: o.channelId,
    platformOrderId: o.platformOrderId,
    lines: readLines(o),
    address: o.address ?? null,
    instructions: o.instructions,
    customerPhone: canSeePhone ? o.customerPhone : maskPhone(o.customerPhone),
    scheduledFor: iso(o.scheduledFor),
    subtotal: o.subtotal.toFixed(2),
    packaging: o.packaging.toFixed(2),
    deliveryFee: o.deliveryFee.toFixed(2),
    discount: o.discount.toFixed(2),
    platformDiscount: o.platformDiscount.toFixed(2),
    tax: o.tax.toFixed(2),
    otp: o.otp,
    ecoTax: o.ecoTax,
    prepMinutes: o.prepMinutes,
    rider: hasRider ? { name: o.riderName, phone: o.riderPhone, status: o.riderStatus } : null,
    acceptedAt: iso(o.acceptedAt),
    readyAt: iso(o.readyAt),
    dispatchedAt: iso(o.dispatchedAt),
    completedAt: iso(o.completedAt),
    cancelledAt: iso(o.cancelledAt),
    cancelledBy: o.cancelledBy,
    cancelReason: o.cancelReason,
    events: [...events]
      .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime())
      .map((e) => ({
        id: e.id,
        kind: e.kind,
        fromStatus: e.fromStatus,
        toStatus: e.toStatus,
        actorId: e.actorId,
        message: e.message,
        createdAt: e.createdAt.toISOString(),
      })),
  };
}

/** Lines for `createExternal`: the channel prices recorded at ingest, matched lines only. */
export function toExternalLines(lines: OnlineLine[]): ExternalOrderLine[] {
  return lines.map((l) => ({
    productId: l.productId as string,
    variantId: l.variantId,
    qty: l.qty,
    // The POS order takes the final unit price: the item price plus its options (each option's price × its qty per
    // unit). Ingest and the public page both record options separately from the item price.
    unitPrice: l.modifiers
      .reduce((sum, m) => sum.plus(new Prisma.Decimal(m.price || 0).times(m.qty || 1)), new Prisma.Decimal(l.unitPrice))
      .toFixed(2),
    modifierOptionIds: l.modifiers.map((m) => m.modifierOptionId).filter((id): id is string => id != null),
    note: l.note,
  }));
}

/** Board ordering when no status filter: live orders first (oldest PLACED first), then the rest newest first. */
export function boardOrder(a: OnlineOrder, b: OnlineOrder): number {
  const rank = (o: OnlineOrder) => (o.status === 'PLACED' ? 0 : (ACTIVE_STATUSES as readonly string[]).includes(o.status) ? 1 : 2);
  const ra = rank(a);
  const rb = rank(b);
  if (ra !== rb) return ra - rb;
  return ra === 0 ? a.createdAt.getTime() - b.createdAt.getTime() : b.createdAt.getTime() - a.createdAt.getTime();
}
