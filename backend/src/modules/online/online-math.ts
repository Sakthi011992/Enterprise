import { ChannelKind, OnlineDeliveredBy, OnlineOrderStatus, Prisma } from '@prisma/client';
import { localParts, parseHHMM } from '../../common/pricing/business-date';
import { adjustPrice, gstSplit, PriceRounding } from '../multi-outlet/multi-outlet-math';
import { zonedInstant } from '../reservations/reservation-math';

/**
 * Pure online-channel maths (docs/phase-10/PLAN.md 2.2). Money is Decimal, half-up to 2 dp per line. No I/O, no Nest
 * imports, so everything here is unit-tested to 100 %.
 */
type Dec = Prisma.Decimal;
type Num = Dec | number | string;

const D = (v: Num): Dec => new Prisma.Decimal(v);
const ZERO = D(0);
const HALF_UP = Prisma.Decimal.ROUND_HALF_UP;
const round2 = (v: Dec): Dec => v.toDecimalPlaces(2, HALF_UP);

const MIN_MS = 60_000;
const SLOT_MS = 15 * MIN_MS;
const DAY_MIN = 1440;
const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/** Cancel / reject reason codes used everywhere (PLAN 2.3). */
export const CANCEL_REASON_CODES = [
  'item_out_of_stock',
  'store_closed',
  'store_busy',
  'rider_not_available',
  'out_of_delivery_radius',
  'connectivity_issue',
  'total_mismatch',
  'invalid_item',
  'option_out_of_stock',
  'invalid_option',
  'unspecified',
] as const;
export type CancelReasonCode = (typeof CANCEL_REASON_CODES)[number];

export type UnmatchedReason = 'UNKNOWN_ITEM' | 'UNKNOWN_OPTION' | 'NOT_ON_CHANNEL' | 'LIQUOR';

export type OnlineLine = {
  /** External item ref (= our productId, or "<productId>:<variantId>"). */
  ref: string;
  productId: string | null; // null = unmatched
  variantId: string | null;
  name: string;
  qty: number;
  unitPrice: string;
  total: string;
  modifiers: { ref: string; modifierOptionId: string | null; name: string; price: string; qty: number }[];
  note: string | null;
  unmatchedReason: UnmatchedReason | null;
};

/** One opening window: `day` 0 = Sunday .. 6 = Saturday, outlet-local "HH:MM"; close <= open means past midnight. */
export type OpeningHour = { day: number; open: string; close: string };

/** Channel price: a per-item override wins, else the outlet price plus the channel markup, rounded (D-7). */
export function channelPrice(
  outletPrice: Dec,
  markupPercent: Dec,
  rounding: PriceRounding,
  override: Dec | null,
): Dec {
  return override ?? adjustPrice(outletPrice, markupPercent, rounding);
}

/** The external ref of a product (and variant): "<productId>" or "<productId>:<variantId>". */
export function itemRef(productId: string, variantId: string | null): string {
  return variantId ? `${productId}:${variantId}` : productId;
}

/** Inverse of `itemRef`. Ids are UUIDs, so the first ":" is the separator. */
export function parseItemRef(ref: string): { productId: string; variantId: string | null } {
  const i = ref.indexOf(':');
  if (i < 0) return { productId: ref, variantId: null };
  const variantId = ref.slice(i + 1);
  return { productId: ref.slice(0, i), variantId: variantId === '' ? null : variantId };
}

/** True for the aggregator channels (Swiggy, Zomato); OWN is our own ordering. */
export function isAggregatorKind(kind: ChannelKind): boolean {
  return kind !== 'OWN';
}

/**
 * Allowed status moves (PLAN 2.2). PLACED -> ACKNOWLEDGED | CANCELLED; ACKNOWLEDGED -> FOOD_READY | CANCELLED;
 * FOOD_READY -> DISPATCHED | CANCELLED (self-delivered only); DISPATCHED -> COMPLETED | CANCELLED (self-delivered
 * only); COMPLETED and CANCELLED are terminal. A restaurant cancel of a platform-delivered order stops at
 * ACKNOWLEDGED. Own orders (kind OWN) always count as self-delivered. FOOD_READY -> COMPLETED is also allowed
 * for self-delivered orders: that is the pickup path (PLAN 2.5 `complete`).
 */
export function canTransition(
  from: OnlineOrderStatus,
  to: OnlineOrderStatus,
  deliveredBy: OnlineDeliveredBy,
  kind: ChannelKind,
): boolean {
  const own = deliveredBy === 'SELF' || kind === 'OWN';
  switch (from) {
    case 'PLACED':
      return to === 'ACKNOWLEDGED' || to === 'CANCELLED';
    case 'ACKNOWLEDGED':
      return to === 'FOOD_READY' || to === 'CANCELLED';
    case 'FOOD_READY':
      return to === 'DISPATCHED' || (own && (to === 'CANCELLED' || to === 'COMPLETED'));
    case 'DISPATCHED':
      return to === 'COMPLETED' || (own && to === 'CANCELLED');
    default:
      return false; // COMPLETED / CANCELLED
  }
}

/** Aggregator order totals: subtotal = sum of line totals; total = subtotal + packaging - merchant discount (never below 0). */
export function aggregatorTotals(
  lines: { total: Num }[],
  packaging: Num,
  merchantDiscount: Num,
): { subtotal: Dec; total: Dec } {
  const subtotal = round2(lines.reduce<Dec>((s, l) => s.add(D(l.total)), ZERO));
  const total = round2(subtotal.add(D(packaging)).sub(D(merchantDiscount)));
  return { subtotal, total: total.isNegative() ? ZERO : total };
}

export type OwnQuoteError = 'MIN_ORDER' | 'PINCODE' | 'DELIVERY_OFF' | 'PICKUP_OFF';

export type OwnChannelConfig = {
  pickupEnabled: boolean;
  deliveryEnabled: boolean;
  deliveryPincodes: string[];
  deliveryFee: Num;
  freeDeliveryAbove: Num | null;
  minOrder: Num;
  packagingCharge: Num;
};

export type OwnQuoteInput = {
  /** `modifiers[].price` is per unit of the line; `qty` (default 1) multiplies it. */
  lines: { unitPrice: Num; qty: number; modifiers: { price: Num; qty?: number }[] }[];
  mode: 'PICKUP' | 'DELIVERY';
  pincode: string | null;
  channel: OwnChannelConfig;
};

export type OwnQuote = {
  subtotal: Dec;
  packaging: Dec;
  deliveryFee: Dec;
  taxable: Dec;
  tax: Dec;
  total: Dec;
  errors: OwnQuoteError[];
};

/**
 * Own-ordering quote (D-3). Subtotal = sum of (unit price + modifiers) x qty per line. Packaging is the channel's per
 * order charge (0 for an empty cart). The delivery fee applies to delivery only and is 0 from `freeDeliveryAbove` up.
 * Tax = (subtotal + packaging + delivery fee) x `taxRate` percent, half-up to 2 dp (composite restaurant supply).
 */
export function ownQuote(input: OwnQuoteInput, taxRate: Num): OwnQuote {
  const { channel, mode } = input;
  const subtotal = input.lines.reduce<Dec>((sum, l) => {
    const mods = l.modifiers.reduce<Dec>((m, o) => m.add(D(o.price).mul(o.qty ?? 1)), ZERO);
    return sum.add(round2(D(l.unitPrice).add(mods).mul(l.qty)));
  }, ZERO);
  const packaging = input.lines.length > 0 ? round2(D(channel.packagingCharge)) : ZERO;

  const errors: OwnQuoteError[] = [];
  let deliveryFee = ZERO;
  if (mode === 'PICKUP') {
    if (!channel.pickupEnabled) errors.push('PICKUP_OFF');
  } else if (!channel.deliveryEnabled) {
    errors.push('DELIVERY_OFF');
  } else {
    if (input.pincode == null || !channel.deliveryPincodes.includes(input.pincode)) errors.push('PINCODE');
    const free = channel.freeDeliveryAbove != null && subtotal.gte(D(channel.freeDeliveryAbove));
    deliveryFee = free ? ZERO : round2(D(channel.deliveryFee));
  }
  if (subtotal.lt(D(channel.minOrder))) errors.push('MIN_ORDER');

  const taxable = subtotal.add(packaging).add(deliveryFee);
  const tax = round2(taxable.mul(D(taxRate)).div(100));
  return { subtotal, packaging, deliveryFee, taxable, tax, total: taxable.add(tax), errors };
}

// ---------------------------------------------------------------------------------------------------------
// Opening hours (outlet local, may cross midnight)
// ---------------------------------------------------------------------------------------------------------

type Window = { start: number; end: number }; // minutes since local midnight of the opening day; end may exceed 1439

function windowsOf(hours: OpeningHour[], weekday: number): Window[] {
  return hours
    .filter((h) => h.day === weekday)
    .map((h) => {
      const start = parseHHMM(h.open);
      let end = parseHHMM(h.close);
      if (end <= start) end += DAY_MIN;
      return { start, end };
    });
}

const weekdayOf = (year: number, month: number, day: number): number => new Date(Date.UTC(year, month - 1, day)).getUTCDay();

/** True when the local wall clock (`minutes` into the day of `weekday`) is inside a window of that day or of yesterday. */
function inWindows(hours: OpeningHour[], weekday: number, minutes: number): boolean {
  if (windowsOf(hours, weekday).some((w) => minutes >= w.start && minutes < w.end)) return true;
  const yesterday = (weekday + 6) % 7;
  return windowsOf(hours, yesterday).some((w) => minutes + DAY_MIN < w.end);
}

function isoDateOf(year: number, month: number, day: number): string {
  return new Date(Date.UTC(year, month - 1, day)).toISOString().slice(0, 10);
}

function formatLocal(instant: Date, timeZone: string, now: Date): string {
  const p = localParts(instant, timeZone);
  const n = localParts(now, timeZone);
  const hhmm = `${String(p.hour).padStart(2, '0')}:${String(p.minute).padStart(2, '0')}`;
  const sameDay = p.year === n.year && p.month === n.month && p.day === n.day;
  return sameDay ? hhmm : `${WEEKDAYS[weekdayOf(p.year, p.month, p.day)]} ${hhmm}`;
}

/**
 * Whether the channel takes orders at `now`. `hours` null = no hours set (always open); [] = never open. A pause wins
 * over the hours. `opensAt` is the outlet-local "HH:MM" of the next opening (prefixed with the weekday, "Tue 11:00",
 * when it is not today); for PAUSED it is when the pause ends. null when nothing is coming within 8 days.
 */
export function isOpen(
  hours: OpeningHour[] | null,
  pausedUntil: Date | null,
  now: Date,
  timezone: string,
): { open: boolean; reason: 'PAUSED' | 'CLOSED' | null; opensAt: string | null } {
  if (pausedUntil && pausedUntil.getTime() > now.getTime()) {
    return { open: false, reason: 'PAUSED', opensAt: formatLocal(pausedUntil, timezone, now) };
  }
  if (hours == null) return { open: true, reason: null, opensAt: null };

  const p = localParts(now, timezone);
  const weekday = weekdayOf(p.year, p.month, p.day);
  if (inWindows(hours, weekday, p.hour * 60 + p.minute)) return { open: true, reason: null, opensAt: null };

  let next: Date | null = null;
  for (let offset = 0; offset <= 7; offset++) {
    const d = new Date(Date.UTC(p.year, p.month - 1, p.day + offset));
    const date = isoDateOf(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate());
    for (const w of windowsOf(hours, d.getUTCDay())) {
      const start = zonedInstant(date, w.start, timezone);
      if (start.getTime() > now.getTime() && (next == null || start.getTime() < next.getTime())) next = start;
    }
    if (next) break;
  }
  return { open: false, reason: 'CLOSED', opensAt: next ? formatLocal(next, timezone, now) : null };
}

/**
 * Orderable 15-minute slots as ISO instants: from `now` + prep + delivery time (rounded up to the quarter hour) to the
 * end of the local day `scheduleDays` ahead, only inside the opening hours (null = all day). `scheduleDays` 0 means
 * ASAP only, so no slots are offered. Pass `deliveryMinutes` 0 for pickup.
 */
export function slotTimes(
  now: Date,
  timezone: string,
  prepMinutes: number,
  deliveryMinutes: number,
  scheduleDays: number,
  hours: OpeningHour[] | null,
): string[] {
  if (scheduleDays <= 0) return [];
  const earliest = now.getTime() + (prepMinutes + deliveryMinutes) * MIN_MS;
  const p = localParts(now, timezone);
  const last = new Date(Date.UTC(p.year, p.month - 1, p.day + scheduleDays));
  const horizon = zonedInstant(isoDateOf(last.getUTCFullYear(), last.getUTCMonth() + 1, last.getUTCDate()), DAY_MIN, timezone);

  const out: string[] = [];
  for (let t = Math.ceil(earliest / SLOT_MS) * SLOT_MS; t < horizon.getTime(); t += SLOT_MS) {
    const at = new Date(t);
    const lp = localParts(at, timezone);
    const open = hours == null || inWindows(hours, weekdayOf(lp.year, lp.month, lp.day), lp.hour * 60 + lp.minute);
    if (open) out.push(at.toISOString());
  }
  return out;
}

/** Whole seconds left to accept an order (rounded up), never below 0. */
export function secondsLeftToAccept(createdAt: Date, acceptWithinSec: number, now: Date): number {
  const ms = createdAt.getTime() + acceptWithinSec * 1000 - now.getTime();
  return Math.max(0, Math.ceil(ms / 1000));
}

// ---------------------------------------------------------------------------------------------------------
// Settlements and channel report
// ---------------------------------------------------------------------------------------------------------

/** What the platform owes for the period: the sum of the completed orders' totals. */
export function settlementExpected(orders: { total: Num }[]): Dec {
  return round2(orders.reduce<Dec>((s, o) => s.add(D(o.total)), ZERO));
}

export type SettlementAmounts = {
  expected: Num;
  commission: Num;
  commissionGst: Num;
  tds: Num;
  otherDeductions: Num;
  adjustments: Num;
  payout: Num;
};

/** payout - (expected - commission - GST - TDS - other + adjustments). Positive = more money arrived than expected. */
export function settlementDifference(s: SettlementAmounts): Dec {
  const expectedPayout = D(s.expected)
    .sub(D(s.commission))
    .sub(D(s.commissionGst))
    .sub(D(s.tds))
    .sub(D(s.otherDeductions))
    .add(D(s.adjustments));
  return round2(D(s.payout).sub(expectedPayout));
}

/** CGST/SGST halves of `amount`; the odd paisa goes to SGST (47.35 -> 23.67 + 23.68). */
export function gstSplitHalf(amount: Num): { cgst: Dec; sgst: Dec } {
  const { cgst, sgst } = gstSplit(amount, 100, '', null);
  return { cgst, sgst };
}

/**
 * Channel economics as 1-dp percent strings of `net`: commission % = commission / net; realisation % = what is left
 * after the commission and every other deduction (GST on commission, TDS, other) / net. null when `net` is not above 0.
 * Exit test: 263 / 1,195 = "22.0", (1,195 - 263 - 59.34) / 1,195 = "73.0".
 */
export function realisation(
  net: Num,
  commission: Num,
  otherDeductions: Num,
): { commissionPercent: string | null; realisationPercent: string | null } {
  const n = D(net);
  if (!n.gt(0)) return { commissionPercent: null, realisationPercent: null };
  const pct = (v: Dec): string => v.div(n).mul(100).toDecimalPlaces(1, HALF_UP).toFixed(1);
  const kept = n.sub(D(commission)).sub(D(otherDeductions));
  return { commissionPercent: pct(D(commission)), realisationPercent: pct(kept) };
}
