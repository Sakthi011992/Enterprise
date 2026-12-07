import { Prisma } from '@prisma/client';
import { D, readStoredTax, TaxSnapshot } from './order-pricing';

/**
 * Phase 10: orders that come from outside the POS (aggregators through UrbanPiper, own online ordering).
 * Pure helpers and types shared by OrdersService, PaymentsService, day close and the accounting posting.
 */

/** Printed and shown on the bill and the order: the operator pays the GST (CGST Act, section 9(5)). */
export const ECO_TAX_NOTE = 'GST paid by e-commerce operator (§9(5))';
/** The same note for thermal paper: the print agent is ASCII only. */
export const ECO_TAX_NOTE_PRINT = 'GST paid by e-commerce operator (Sec 9(5))';
/** Reason stored on the merchant-funded order discount. */
export const MERCHANT_DISCOUNT_REASON = 'Platform offer (merchant-funded)';

/** `TaxSnapshot.code` of the synthetic order lines that carry the packaging and the delivery fee. */
export const CHARGE_PACKAGING = 'CHARGE_PACKAGING';
export const CHARGE_DELIVERY = 'CHARGE_DELIVERY';

export type ExternalSource = 'AGGREGATOR' | 'ONLINE';
export type ExternalTender = 'AGGREGATOR' | 'CASH' | 'UPI';
export type MoneyInput = string | number | Prisma.Decimal;

/** One line of an external order. `unitPrice` is the final price of one unit, modifiers included (the given price wins). */
export interface ExternalLineInput {
  productId: string;
  variantId?: string | null;
  qty: number;
  unitPrice: MoneyInput;
  modifierOptionIds?: string[];
  note?: string | null;
}

/** Input of `OrdersService.createExternal` (docs/phase-10/PLAN.md 2.6). */
export interface ExternalOrderInput {
  outletId: string;
  channelId: string;
  onlineOrderId: string;
  source: ExternalSource;
  type: 'DELIVERY' | 'TAKEAWAY';
  /** true = GST is paid by the e-commerce operator: no tax lines at all. */
  ecoTax: boolean;
  lines: ExternalLineInput[];
  packaging: MoneyInput;
  deliveryFee: MoneyInput;
  /** Merchant-funded discount in rupees. */
  discount: MoneyInput;
  customerId?: string | null;
  /** Customer instructions; shown on the order and the KOT. */
  note?: string | null;
  /** The display number ("SWG-4821", "W-0012"). Becomes the order number. */
  orderNumberHint?: string | null;
}

/** The same rule as the tax engine, spelt out: a snapshot with its rate removed. The tax class id stays (revenue mapping). */
export function zeroRated(snapshot: TaxSnapshot): TaxSnapshot {
  return { ...snapshot, rate: '0.00', components: [] };
}

/**
 * Snapshot of a charge line. Aggregator orders (`base` null or zero-rated) carry no tax; own orders carry the food
 * rate of the order, so the charge is taxed as part of one composite supply. Charges are always tax-exclusive.
 */
export function chargeSnapshot(code: string, name: string, base: TaxSnapshot | null): TaxSnapshot {
  if (!base) {
    return { taxClassId: null, code, name, rate: '0.00', inclusive: false, isLiquor: false, components: [] };
  }
  return { ...base, code, name, inclusive: false, isLiquor: false };
}

/** True for the synthetic packaging / delivery lines (they are not menu items and never go to the kitchen). */
export function isChargeItem(item: { taxBreakdown?: unknown }): boolean {
  return String(readStoredTax(item.taxBreakdown).snapshot.code ?? '').startsWith('CHARGE_');
}

/** Channel key used by the day-close split and the channels report. */
export type ChannelKey = 'POS' | 'QR' | 'SWIGGY' | 'ZOMATO' | 'OWN';
export const CHANNEL_KEYS: readonly ChannelKey[] = ['POS', 'QR', 'SWIGGY', 'ZOMATO', 'OWN'];

/** `kind` is the OnlineChannel kind of the order's channel (SWIGGY | ZOMATO | OWN), when it has one. */
export function channelKeyOf(source: string | null | undefined, kind: string | null | undefined): ChannelKey {
  if (source === 'AGGREGATOR') return kind === 'ZOMATO' ? 'ZOMATO' : 'SWIGGY';
  if (source === 'ONLINE') return 'OWN';
  if (source === 'GUEST_QR') return 'QR';
  return 'POS';
}

/** An AGGREGATOR tender (or an aggregator order) never gets one of our tax invoices: the platform invoices the customer. */
export function skipsInvoice(order: { source?: string | null }, methods: string[]): boolean {
  return order.source === 'AGGREGATOR' || methods.includes('AGGREGATOR');
}

export const toMoney = (v: MoneyInput | null | undefined): Prisma.Decimal =>
  D(v ?? 0).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);
