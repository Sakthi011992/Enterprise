import { Order, OrderDiscount, OrderItem, Payment, Prisma } from '@prisma/client';
import { D, StoredLineTax, money, readStoredTax } from './order-pricing';
import { isNearLimit } from '../tabs/tab-math';
import { isChargeItem } from './external-order';

/** An order with everything that belongs to it, loaded without relation fields. */
export interface OrderBundle {
  order: Order;
  items: OrderItem[];
  discounts: OrderDiscount[];
  payments: Payment[];
}

/** Lookups the view needs beyond the bundle. Built by OrdersRepository.viewContext. */
export interface ViewContext {
  /** productId -> station and ticket kind of its category. */
  routing: Map<string, { station: string; ticketKind: string }>;
  table: { id: string; name: string; areaName: string } | null;
  waiter: { id: string; name: string } | null;
  userNames: Map<string, string>;
  /** The bar tab on this order, when it has one. */
  tab?: { id: string; number: string; tabLimit: Prisma.Decimal; warnAtPercent: number } | null;
  /** Phase 6 R-B: the customer attached to the order (`tier` is the tier key). */
  customer?: { id: string; name: string; tier: string; pointsBalance: number } | null;
  /** Phase 10: kind of the online channel of the order (SWIGGY | ZOMATO | OWN), for "Invoice by Swiggy". */
  channelKind?: string | null;
}

/** Payments that count towards the bill: positive, not refunded, plus negative refund rows. */
export function paidAmount(payments: { amount: Prisma.Decimal; status: string }[]): Prisma.Decimal {
  return payments.reduce((sum, p) => {
    const amount = D(p.amount);
    if (amount.isNegative()) return sum.add(amount);
    if (p.status === 'REFUNDED') return sum;
    return sum.add(amount);
  }, D(0));
}

export function toOrderView(b: OrderBundle, ctx: ViewContext) {
  const { order } = b;
  const paid = paidAmount(b.payments);
  const grand = D(order.grandTotal);
  const subtotal = D(order.subtotal);
  const discountTotal = D(order.discountTotal);

  return {
    id: order.id,
    orderNumber: order.orderNumber,
    type: order.type,
    source: order.source,
    // Phase 10: online orders. `ecoTax` = GST paid by the e-commerce operator (no tax invoice of ours).
    channelId: order.channelId ?? null,
    channelKind: ctx.channelKind ?? null,
    onlineOrderId: order.onlineOrderId ?? null,
    ecoTax: order.ecoTax ?? false,
    status: order.status,
    table: ctx.table,
    covers: order.covers,
    waiter: ctx.waiter,
    openedAt: order.createdAt.toISOString(),
    heldAt: iso(order.heldAt),
    billedAt: iso(order.billedAt),
    paidAt: iso(order.paidAt),
    note: order.note,
    items: b.items.map((item) => {
        const tax: StoredLineTax = readStoredTax(item.taxBreakdown);
        const route = ctx.routing.get(item.productId ?? '') ?? { station: 'KITCHEN', ticketKind: 'KOT' };
        const gross = D(item.grossAmount);
        const discount = D(item.discountAmount);
        return {
          id: item.id,
          productId: item.productId,
          comboId: item.comboId,
          name: item.productName,
          // Lets the POS "Repeat" a line with the same size.
          variantId: item.variantId ?? null,
          variantName: item.variantName,
          seat: item.seat,
          quantity: item.quantity,
          status: item.status,
          modifiers: readModifiers(item.modifiers).map((m) => ({
            optionId: m.optionId,
            name: m.name,
            priceDelta: money(m.priceDelta),
          })),
          note: item.note,
          guestName: item.guestName ?? null,
          unitPrice: money(item.price),
          gross: money(gross),
          discount: money(discount),
          net: money(gross.sub(discount)),
          tax: money(item.taxAmount),
          total: money(item.lineTotal),
          happyHourPercent: item.happyHourPercent === null ? null : money(item.happyHourPercent),
          isLiquor: tax.snapshot.isLiquor,
          // Phase 10: a packaging / delivery-fee line, not a menu item.
          isCharge: isChargeItem(item),
          ticketKind: route.ticketKind,
          station: route.station,
          sentAt: iso(item.sentAt),
        };
      }),
    discounts: b.discounts.map((d) => ({
      id: d.id,
      type: d.type,
      value: money(d.value),
      itemIds: d.itemIds,
      amount: money(d.amount),
      reason: d.reason,
      approvedBy: d.approvedById ? ctx.userNames.get(d.approvedById) ?? null : null,
    })),
    payments: b.payments.map((p) => ({
      id: p.id,
      method: p.paymentMethod,
      amount: money(p.amount),
      tipAmount: money(p.tipAmount),
      tendered: p.tendered === null ? null : money(p.tendered),
      changeGiven: p.changeGiven === null ? null : money(p.changeGiven),
      reference: p.reference,
      seat: p.seat,
      status: p.status,
      createdAt: p.createdAt.toISOString(),
    })),
    totals: {
      subtotal: money(subtotal),
      discountTotal: money(discountTotal),
      netSubtotal: money(subtotal.sub(discountTotal)),
      serviceCharge: money(order.serviceCharge),
      taxTotal: money(order.taxAmount),
      taxBreakdown: (order.taxBreakdown as unknown as { name: string; rate: string; amount: string }[]) ?? [],
      roundOff: money(order.roundOff),
      grandTotal: money(grand),
      paid: money(paid),
      due: money(grand.sub(paid)),
      tipTotal: money(order.tipTotal),
    },
    invoiceNumber: order.invoiceNumber,
    customer: ctx.customer ?? null, // Phase 6 R-B
    tab: ctx.tab
      ? {
          id: ctx.tab.id,
          number: ctx.tab.number,
          tabLimit: money(ctx.tab.tabLimit),
          spent: money(grand),
          nearLimit: isNearLimit(grand, ctx.tab.tabLimit, ctx.tab.warnAtPercent),
        }
      : null,
  };
}

export type OrderView = ReturnType<typeof toOrderView>;

/** Modifier snapshot stored on OrderItem.modifiers: [{ groupId, optionId, name, priceDelta }]. */
export interface ModifierSnapshot {
  groupId: string;
  optionId: string;
  name: string;
  priceDelta: string;
}

export function readModifiers(json: unknown): ModifierSnapshot[] {
  return Array.isArray(json) ? (json as ModifierSnapshot[]) : [];
}

function iso(d: Date | null | undefined): string | null {
  return d ? d.toISOString() : null;
}
