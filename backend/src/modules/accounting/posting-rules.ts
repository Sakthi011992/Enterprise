import { BillStatus, Prisma, StockMovementType } from '@prisma/client';
import { RESERVATION_DEPOSIT_REFERENCE } from '../payments/payment-references';
import { money, splitGstAmount } from './accounting-math';
import type { DayCloseWarning } from './accounting-hooks';

/**
 * Pure posting rules (PLAN 2.5): they turn already-loaded facts into journal lines. No I/O, no Prisma client calls.
 * Every function returns lines with a positive `debit` or `credit` only (zero lines are left out), ready for
 * `LedgerService.post`.
 */

type Dec = Prisma.Decimal;

const ZERO = new Prisma.Decimal(0);
const D = (v: Prisma.Decimal | number | string | null | undefined): Dec => new Prisma.Decimal(v ?? 0);
const sum = (xs: Dec[]): Dec => xs.reduce((a, b) => a.plus(b), ZERO);

export type PartyType = 'VENDOR' | 'CUSTOMER';

export interface PostLine {
  accountKey?: string;
  accountId?: string;
  debit?: Dec;
  credit?: Dec;
  partyType?: PartyType;
  partyId?: string;
  memo?: string;
}

interface LineExtra {
  partyType?: PartyType;
  partyId?: string;
  memo?: string;
}

export type Target = { accountKey: string } | { accountId: string };

function debit(target: Target, amount: Dec, extra: LineExtra = {}): PostLine[] {
  const a = money(amount);
  return a.gt(0) ? [{ ...target, debit: a, ...extra }] : [];
}

function credit(target: Target, amount: Dec, extra: LineExtra = {}): PostLine[] {
  const a = money(amount);
  return a.gt(0) ? [{ ...target, credit: a, ...extra }] : [];
}

/** A signed amount on the account's natural debit side: positive = debit, negative = credit. */
function signedDebit(target: Target, amount: Dec, extra: LineExtra = {}): PostLine[] {
  const a = money(amount);
  return a.isNegative() ? credit(target, a.neg(), extra) : debit(target, a, extra);
}

/** A signed amount on the account's natural credit side: positive = credit, negative = debit. */
function signedCredit(target: Target, amount: Dec, extra: LineExtra = {}): PostLine[] {
  const a = money(amount);
  return a.isNegative() ? debit(target, a.neg(), extra) : credit(target, a, extra);
}

export const totalDebit = (lines: PostLine[]): Dec => sum(lines.map((l) => money(l.debit)));
export const totalCredit = (lines: PostLine[]): Dec => sum(lines.map((l) => money(l.credit)));

/**
 * Splits `total` over `weights` in proportion, to the paisa, so the shares add up to `total` exactly (the rounding
 * remainder goes to the heaviest weight). Weights may be negative (round-off); all-zero weights give everything to
 * the first slot.
 */
export function allocateProportional(total: Dec, weights: Dec[]): Dec[] {
  const t = money(total);
  if (weights.length === 0) return [];
  const w = sum(weights);
  if (w.isZero()) return weights.map((_, i) => (i === 0 ? t : ZERO));
  const shares = weights.map((x) => money(t.times(x).div(w)));
  const rest = t.minus(sum(shares));
  if (!rest.isZero()) {
    let heaviest = 0;
    weights.forEach((x, i) => {
      if (x.abs().gt(weights[heaviest].abs())) heaviest = i;
    });
    shares[heaviest] = shares[heaviest].plus(rest);
  }
  return shares;
}

// ---------------------------------------------------------------------------
// Purchases
// ---------------------------------------------------------------------------

/** First two digits of a GSTIN (the state code), or null when it is missing or malformed. */
export function gstStateCode(gstin: string | null | undefined): string | null {
  const m = /^(\d{2})[0-9A-Z]{13}$/i.exec((gstin ?? '').trim());
  return m ? m[1] : null;
}

/**
 * Inter-state purchase = the vendor's state code differs from the outlet's. The schema has no outlet GSTIN yet, so
 * without both codes the purchase is treated as intra-state (CGST + SGST).
 */
export function isInterState(vendorGstin: string | null | undefined, outletGstin: string | null | undefined): boolean {
  const v = gstStateCode(vendorGstin);
  const o = gstStateCode(outletGstin);
  return v !== null && o !== null && v !== o;
}

export interface BillPostingInput {
  vendorId: string;
  /** Taxable value split between the two inventory accounts (liquor + other = the bill's taxable value). */
  inventory: { liquor: Dec; other: Dec };
  gst: Dec;
  interState: boolean;
  memo?: string;
}

/** BILL: Dr inventory (liquor / other) + Dr GST input (CGST/SGST or IGST) / Cr AP (party VENDOR). */
export function billLines(i: BillPostingInput): PostLine[] {
  const gst = splitGstAmount(i.gst, i.interState);
  const memo = i.memo ? { memo: i.memo } : {};
  const lines = [
    ...debit({ accountKey: 'INVENTORY_LIQUOR' }, i.inventory.liquor, memo),
    ...debit({ accountKey: 'INVENTORY_OTHER' }, i.inventory.other, memo),
    ...debit({ accountKey: 'GST_INPUT_CGST' }, gst.cgst),
    ...debit({ accountKey: 'GST_INPUT_SGST' }, gst.sgst),
    ...debit({ accountKey: 'GST_INPUT_IGST' }, gst.igst),
  ];
  const total = totalDebit(lines);
  return [...lines, ...credit({ accountKey: 'AP' }, total, { partyType: 'VENDOR', partyId: i.vendorId, ...memo })];
}

/** Splits a bill's taxable value over liquor / other in proportion to the invoiced value of the GRN lines. */
export function inventorySplit(taxable: Dec, lines: { liquor: boolean; value: Dec }[]): { liquor: Dec; other: Dec } {
  const liquorValue = sum(lines.filter((l) => l.liquor).map((l) => l.value));
  const otherValue = sum(lines.filter((l) => !l.liquor).map((l) => l.value));
  if (liquorValue.isZero() && otherValue.isZero()) return { liquor: ZERO, other: money(taxable) };
  const [liquor, other] = allocateProportional(taxable, [liquorValue, otherValue]);
  return { liquor, other };
}

/** DEBIT_NOTE: Dr AP (party VENDOR) / Cr purchase returns. */
export function debitNoteLines(i: { vendorId: string; amount: Dec; memo?: string }): PostLine[] {
  const memo = i.memo ? { memo: i.memo } : {};
  return [
    ...debit({ accountKey: 'AP' }, i.amount, { partyType: 'VENDOR', partyId: i.vendorId, ...memo }),
    ...credit({ accountKey: 'PURCHASE_RETURNS' }, i.amount, memo),
  ];
}

/** Bill status from its amounts: outstanding = total - debit notes - paid. */
export function billStatus(total: Dec, debitNotes: Dec, paid: Dec): BillStatus {
  const outstanding = money(total).minus(money(debitNotes)).minus(money(paid));
  if (outstanding.lte(0)) return 'PAID';
  return money(paid).gt(0) ? 'PARTLY_PAID' : 'OPEN';
}

// ---------------------------------------------------------------------------
// Stock: COGS and wastage
// ---------------------------------------------------------------------------

export interface StockValues {
  liquor: Dec;
  other: Dec;
}

/**
 * Value of a day's stock movements at their cost. COGS is the net of SALE and SALE_REVERSAL (a sale moves stock
 * out with a negative qty), wastage the WASTAGE movements (also negative). `liquorIds` are the stock items flagged
 * `isLiquor` (the item's own flag, not its tax class). Rounded to 2 dp per bucket.
 */
export function movementValues(
  movements: { type: StockMovementType | string; qty: Dec; unitCost: Dec; stockItemId: string }[],
  liquorIds: Set<string>,
): { cogs: StockValues; wastage: StockValues } {
  const acc = {
    cogs: { liquor: ZERO, other: ZERO },
    wastage: { liquor: ZERO, other: ZERO },
  };
  for (const m of movements) {
    const bucket = m.type === 'SALE' || m.type === 'SALE_REVERSAL' ? acc.cogs : m.type === 'WASTAGE' ? acc.wastage : null;
    if (!bucket) continue;
    const value = D(m.qty).neg().times(D(m.unitCost));
    const k = liquorIds.has(m.stockItemId) ? 'liquor' : 'other';
    bucket[k] = bucket[k].plus(value);
  }
  return {
    cogs: { liquor: money(acc.cogs.liquor), other: money(acc.cogs.other) },
    wastage: { liquor: money(acc.wastage.liquor), other: money(acc.wastage.other) },
  };
}

/** COGS: Dr COGS_LIQUOR / Cr INVENTORY_LIQUOR and Dr COGS_OTHER / Cr INVENTORY_OTHER (negative net sales flip sides). */
export function cogsLines(v: StockValues): PostLine[] {
  return [
    ...signedDebit({ accountKey: 'COGS_LIQUOR' }, v.liquor),
    ...signedCredit({ accountKey: 'INVENTORY_LIQUOR' }, v.liquor),
    ...signedDebit({ accountKey: 'COGS_OTHER' }, v.other),
    ...signedCredit({ accountKey: 'INVENTORY_OTHER' }, v.other),
  ];
}

/** WASTAGE: Dr WASTAGE (both buckets) / Cr the matching inventory account. */
export function wastageLines(v: StockValues): PostLine[] {
  return [
    ...signedDebit({ accountKey: 'WASTAGE' }, v.liquor.plus(v.other)),
    ...signedCredit({ accountKey: 'INVENTORY_LIQUOR' }, v.liquor),
    ...signedCredit({ accountKey: 'INVENTORY_OTHER' }, v.other),
  ];
}

// ---------------------------------------------------------------------------
// Day close
// ---------------------------------------------------------------------------

/** Statuses of orders that took money at some point (same list as day-totals). */
const PAID_STATUSES = ['PAID', 'CLOSED', 'REFUNDED'];

export interface DayOrderFact {
  id: string;
  status: string;
  customerId: string | null;
  serviceCharge: Dec;
  roundOff: Dec;
  grandTotal: Dec;
  /** From `Order.taxBreakdown`: grouped by component name. */
  tax: { name: string; amount: Dec }[];
  /** Σ (grossAmount - discountAmount) of the order's live (not VOIDED) menu lines, per tax class. */
  itemsByClass: { taxClassId: string | null; net: Dec }[];
  /** Phase 10: Σ net of the packaging and delivery-fee lines (credited to DELIVERY_CHARGES). Absent = 0. */
  charges?: Dec;
}

export interface DayPaymentFact {
  orderId: string;
  method: string;
  /** Negative for a refund row. */
  amount: Dec;
  tip: Dec;
  status: string;
  reference: string | null;
}

export interface DayCloseFacts {
  orders: DayOrderFact[];
  payments: DayPaymentFact[];
  /** `DayClose.cashCounted` / `cashExpected`; a null side means no cash difference is posted. */
  cashCounted: Dec | null;
  cashExpected: Dec | null;
}

export interface DayCloseOptions {
  /** Revenue account for a tax class (the service applies `revenueAccountByTaxClass` and the SALES_OTHER fallback). */
  revenueFor(taxClassId: string | null): Target;
}

/** Ledger key of an output-tax component. Anything that is not CGST/SGST/IGST (VAT, cess, "TAX") goes to IGST output. */
export function outputTaxKey(componentName: string): string {
  switch (componentName.trim().toUpperCase()) {
    case 'CGST':
      return 'GST_OUTPUT_CGST';
    case 'SGST':
    case 'UTGST':
      return 'GST_OUTPUT_SGST';
    default:
      return 'GST_OUTPUT_IGST';
  }
}

/** Debit account of a payment method (before the deposit-reference rule). */
export function paymentAccountKey(method: string): string {
  switch (method) {
    case 'CASH':
      return 'CASH';
    case 'UPI':
      return 'UPI_CLEARING';
    case 'CARD':
    case 'CREDIT_CARD':
    case 'DEBIT_CARD':
      return 'CARD_CLEARING';
    case 'HOUSE_ACCOUNT':
      return 'AR_HOUSE';
    case 'LOYALTY':
      return 'LOYALTY_EXPENSE';
    case 'AGGREGATOR':
      // Phase 10: Swiggy / Zomato owe us the order until their settlement is posted.
      return 'AGGREGATOR_RECEIVABLE';
    default:
      return 'SUSPENSE';
  }
}

/** A payment row counts when it is a refund (negative) or a positive payment not marked REFUNDED (day-totals rule). */
const countsAsPaid = (p: DayPaymentFact): boolean => p.amount.isNegative() || p.status !== 'REFUNDED';

/** Money handed back on an order: negative rows, plus positive rows a legacy refund marked REFUNDED. */
const refundedOn = (payments: DayPaymentFact[]): Dec =>
  sum(payments.map((p) => (p.amount.isNegative() ? p.amount.neg() : p.status === 'REFUNDED' ? p.amount : ZERO)));

/**
 * DAY_CLOSE lines from one outlet-day. Credits: revenue per tax class (net of item discounts), GST output per
 * component, service charge, tips payable, round-off. Debits: one line per payment method (refunds reduce it;
 * HOUSE_ACCOUNT per customer; reservation-deposit lines go to CUSTOMER_DEPOSITS whatever their method; LOYALTY to
 * the loyalty expense). A refund is taken out of the order's own credit buckets in proportion, so revenue and GST
 * output fall with it. The cash difference (counted - expected) posts CASH_SHORT_OVER against CASH. If the lines
 * still do not balance, the residual goes to SUSPENSE and a warning comes back; this never throws.
 */
export function dayCloseLinesFrom(f: DayCloseFacts, opts: DayCloseOptions): { lines: PostLine[]; warnings: DayCloseWarning[] } {
  const paymentsByOrder = new Map<string, DayPaymentFact[]>();
  for (const p of f.payments) {
    const list = paymentsByOrder.get(p.orderId) ?? [];
    list.push(p);
    paymentsByOrder.set(p.orderId, list);
  }

  // ---- Credit side: buckets per order, reduced by that order's refunds, then merged.
  const buckets = new Map<string, { target: Target; amount: Dec; memo?: string }>();
  const add = (map: Map<string, { target: Target; amount: Dec; memo?: string }>, key: string, target: Target, amount: Dec, memo?: string) => {
    const cur = map.get(key);
    if (cur) cur.amount = cur.amount.plus(amount);
    else map.set(key, { target, amount, memo });
  };

  for (const o of f.orders) {
    if (!PAID_STATUSES.includes(o.status)) continue;
    const parts = new Map<string, { target: Target; amount: Dec; memo?: string }>();
    for (const it of o.itemsByClass) {
      const target = opts.revenueFor(it.taxClassId);
      const key = `REV:${'accountId' in target ? target.accountId : target.accountKey}`;
      add(parts, key, target, it.net);
    }
    add(parts, 'CHARGES', { accountKey: 'DELIVERY_CHARGES' }, o.charges ?? ZERO);
    add(parts, 'SERVICE_CHARGE', { accountKey: 'SERVICE_CHARGE' }, o.serviceCharge);
    for (const t of o.tax) {
      const accountKey = outputTaxKey(t.name);
      add(parts, `TAX:${accountKey}`, { accountKey }, t.amount, accountKey === 'GST_OUTPUT_IGST' && t.name.trim().toUpperCase() !== 'IGST' ? t.name : undefined);
    }
    add(parts, 'ROUND_OFF', { accountKey: 'ROUND_OFF' }, o.roundOff);

    const refund = refundedOn(paymentsByOrder.get(o.id) ?? []);
    const entries = [...parts.entries()];
    if (refund.gt(0)) {
      const shares = allocateProportional(refund, entries.map(([, v]) => v.amount));
      entries.forEach(([, v], i) => {
        v.amount = v.amount.minus(shares[i]);
      });
    }
    for (const [key, v] of entries) add(buckets, key, v.target, v.amount, v.memo);
  }

  const lines: PostLine[] = [];
  for (const [, b] of buckets) lines.push(...signedCredit(b.target, b.amount, b.memo ? { memo: b.memo } : {}));

  // ---- Debit side: payments, tips.
  const paidOrderIds = new Map(f.orders.map((o) => [o.id, o]));
  const methodTotals = new Map<string, { target: Target; amount: Dec; party?: string; memo?: string }>();
  const addMethod = (key: string, target: Target, amount: Dec, party?: string, memo?: string) => {
    const k = `${key}|${party ?? ''}`;
    const cur = methodTotals.get(k);
    if (cur) cur.amount = cur.amount.plus(amount);
    else methodTotals.set(k, { target, amount, party, memo });
  };
  let tips = ZERO;
  for (const p of f.payments) {
    if (!countsAsPaid(p)) continue;
    const order = paidOrderIds.get(p.orderId);
    const isDeposit = p.amount.gt(0) && p.reference === RESERVATION_DEPOSIT_REFERENCE;
    if (isDeposit) {
      addMethod('CUSTOMER_DEPOSITS', { accountKey: 'CUSTOMER_DEPOSITS' }, p.amount, undefined, 'Reservation deposit applied');
    } else {
      const key = paymentAccountKey(p.method);
      const party = key === 'AR_HOUSE' ? order?.customerId ?? undefined : undefined;
      addMethod(key, { accountKey: key }, p.amount, party);
    }
    if (p.tip.gt(0)) {
      tips = tips.plus(p.tip);
      const key = paymentAccountKey(p.method);
      addMethod(key, { accountKey: key }, p.tip, key === 'AR_HOUSE' ? order?.customerId ?? undefined : undefined);
    }
  }
  for (const [, m] of methodTotals) {
    lines.push(...signedDebit(m.target, m.amount, { ...(m.party ? { partyType: 'CUSTOMER' as PartyType, partyId: m.party } : {}), ...(m.memo ? { memo: m.memo } : {}) }));
  }
  lines.push(...credit({ accountKey: 'TIPS_PAYABLE' }, tips));

  // ---- Cash difference.
  if (f.cashCounted && f.cashExpected) {
    const diff = money(f.cashCounted.minus(f.cashExpected));
    if (diff.isNegative()) {
      lines.push(...debit({ accountKey: 'CASH_SHORT_OVER' }, diff.neg(), { memo: 'Cash short' }), ...credit({ accountKey: 'CASH' }, diff.neg(), { memo: 'Cash short' }));
    } else if (diff.gt(0)) {
      lines.push(...debit({ accountKey: 'CASH' }, diff, { memo: 'Cash over' }), ...credit({ accountKey: 'CASH_SHORT_OVER' }, diff, { memo: 'Cash over' }));
    }
  }

  // ---- Balance: never fail the lock.
  const warnings: DayCloseWarning[] = [];
  const residual = totalDebit(lines).minus(totalCredit(lines));
  if (!residual.isZero()) {
    const amount = residual.abs();
    lines.push(...(residual.gt(0) ? credit({ accountKey: 'SUSPENSE' }, amount, { memo: 'Day close did not balance' }) : debit({ accountKey: 'SUSPENSE' }, amount, { memo: 'Day close did not balance' })));
    warnings.push({
      code: 'UNBALANCED_TO_SUSPENSE',
      message: `The day close did not balance; ${amount.toFixed(2)} was posted to Suspense`,
      amount: amount.toFixed(2),
    });
  }
  return { lines, warnings };
}
