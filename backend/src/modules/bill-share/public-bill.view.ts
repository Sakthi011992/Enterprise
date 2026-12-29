import type { Invoice } from '@prisma/client';
import { InvoiceHeader } from '../invoice/invoice-header';
import type { toOrderView } from '../orders/order-view';

type OrderView = ReturnType<typeof toOrderView>;

/**
 * What a guest sees of a shared bill (Dec 2026). An explicit pick, never the whole order view: no staff names, no
 * customer profile, no payment references, notes or discount reasons, because anyone holding the link can read it.
 */
export function toPublicBill(invoice: Pick<Invoice, 'invoiceNumber' | 'issuedAt' | 'status'>, order: OrderView, seller: InvoiceHeader) {
  const refunded = order.payments.some((p) => p.status === 'REFUNDED' || p.amount.startsWith('-'));
  return {
    seller: { legalName: seller.legalName, outletName: seller.outletName, address: seller.address, gstin: seller.gstin },
    invoiceNumber: invoice.invoiceNumber,
    issuedAt: invoice.issuedAt.toISOString(),
    orderNumber: order.orderNumber,
    orderType: order.type,
    tableName: order.table?.name ?? null,
    status: invoice.status === 'VOIDED' || order.status === 'VOID' ? 'CANCELLED' : refunded ? 'REFUNDED' : 'PAID',
    items: order.items
      .filter((i) => i.status !== 'VOIDED')
      .map((i) => ({
        name: i.name,
        detail: [i.variantName, ...i.modifiers.map((m) => m.name)].filter(Boolean).join(', ') || null,
        quantity: i.quantity,
        amount: i.gross,
      })),
    totals: {
      subtotal: order.totals.subtotal,
      discount: order.totals.discountTotal,
      serviceCharge: order.totals.serviceCharge,
      taxes: order.totals.taxBreakdown.map((t) => ({ name: t.name, rate: t.rate, amount: t.amount })),
      taxTotal: order.totals.taxTotal,
      roundOff: order.totals.roundOff,
      grandTotal: order.totals.grandTotal,
      tip: order.totals.tipTotal,
    },
    payments: order.payments.map((p) => ({ method: p.method, amount: p.amount })),
  };
}
