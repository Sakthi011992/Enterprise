import { createHash } from 'crypto';
import { Prisma } from '@prisma/client';
import { apiError } from '../../../common/filters/api-error';
import { isoDate, money, MoneyInput } from '../accounting-math';

type Dec = Prisma.Decimal;
const D = (v: MoneyInput | null | undefined): Dec => new Prisma.Decimal(v ?? 0);

/** A card or UPI settlement may be this much below what the clearing account holds; the rest is the fee. */
export const MAX_FEE_RATIO = new Prisma.Decimal('0.05');

export type ClearingKey = 'CARD_CLEARING' | 'UPI_CLEARING';
export const CLEARING_KEYS: ClearingKey[] = ['CARD_CLEARING', 'UPI_CLEARING'];

/** Direction and magnitude of a statement line (credit = money in) or of the bank-side of a ledger line (debit = in). */
export function directionOf(side: { debit: MoneyInput; credit: MoneyInput }, kind: 'STATEMENT' | 'LEDGER'): { direction: 'IN' | 'OUT'; amount: Dec } {
  const debit = money(side.debit);
  const credit = money(side.credit);
  const inflow = kind === 'STATEMENT' ? credit : debit;
  const outflow = kind === 'STATEMENT' ? debit : credit;
  return inflow.gt(0) ? { direction: 'IN', amount: inflow } : { direction: 'OUT', amount: outflow };
}

/** Signed bank-side amount of ledger lines on the bank account: debit adds, credit subtracts. */
export function bankSideTotal(lines: { debit: MoneyInput; credit: MoneyInput }[]): Dec {
  return lines.reduce((a, l) => a.plus(money(l.debit)).minus(money(l.credit)), D(0));
}

/**
 * The fee of a card or UPI settlement: what the clearing account holds (`cleared`) less what the bank received.
 * `MATCH_AMOUNT_MISMATCH` when the bank received more than the cleared amount; `FEE_TOO_HIGH` above 5 % of it.
 */
export function clearingFee(cleared: MoneyInput, bankAmount: MoneyInput): Dec {
  const c = money(cleared);
  const b = money(bankAmount);
  if (b.gt(c)) {
    throw apiError(400, 'MATCH_AMOUNT_MISMATCH', 'The bank amount is more than the selected clearing lines', {
      bankAmount: b.toFixed(2),
      selected: c.toFixed(2),
    });
  }
  const fee = c.minus(b);
  if (c.gt(0) && fee.div(c).gt(MAX_FEE_RATIO)) {
    throw apiError(400, 'FEE_TOO_HIGH', 'The difference is more than 5% of the selected clearing lines', {
      bankAmount: b.toFixed(2),
      selected: c.toFixed(2),
      fee: fee.toFixed(2),
    });
  }
  return fee;
}

/** True when `clearingFee` would accept the pair. */
export function withinFeeLimit(cleared: MoneyInput, bankAmount: MoneyInput): boolean {
  try {
    clearingFee(cleared, bankAmount);
    return true;
  } catch {
    return false;
  }
}

const UPI_WORDS = /\b(upi|bhim|phonepe|gpay|googlepay|paytm)\b/i;
const CARD_WORDS = /\b(card|pos|edc|merchant|visa|master|mastercard|rupay|amex|pinelabs|pine|payu|razorpay|worldline|billdesk|ccavenue|settlement|settle|mdr)\b/i;

/**
 * Which clearing accounts a statement narration points at, most likely first. Empty when the narration shows no
 * card / UPI hint (such a line is never settled automatically, only by hand).
 */
export function clearingHint(description: string | null | undefined): ClearingKey[] {
  const text = description ?? '';
  const upi = UPI_WORDS.test(text);
  const card = CARD_WORDS.test(text);
  if (upi && !card) return ['UPI_CLEARING'];
  if (card && !upi) return ['CARD_CLEARING'];
  if (card && upi) return ['CARD_CLEARING', 'UPI_CLEARING'];
  return [];
}

/** sha256(date|amount|description|reference), the de-duplication key of a statement line (PLAN 2.1). */
export function lineHash(row: { date: string; debit: MoneyInput; credit: MoneyInput; description: string; reference: string | null }, occurrence = 1): string {
  const amount = money(row.credit).minus(money(row.debit)).toFixed(2);
  const base = [row.date, amount, row.description.trim().toLowerCase(), (row.reference ?? '').trim().toLowerCase()].join('|');
  // Two genuine identical lines in one file get a #n suffix from the second on; a re-import of the file repeats them.
  return createHash('sha256').update(occurrence > 1 ? `${base}#${occurrence}` : base).digest('hex');
}

/** Hashes for a parsed file in order, numbering repeated identical lines. */
export function hashRows<T extends { date: string; debit: MoneyInput; credit: MoneyInput; description: string; reference: string | null }>(rows: T[]): (T & { hash: string })[] {
  const seen = new Map<string, number>();
  return rows.map((r) => {
    const plain = lineHash(r, 1);
    const n = (seen.get(plain) ?? 0) + 1;
    seen.set(plain, n);
    return { ...r, hash: n === 1 ? plain : lineHash(r, n) };
  });
}

/** 'YYYY-MM-DD' shifted by whole days. */
export function shiftDate(date: Date | string, days: number): Date {
  const d = new Date(`${isoDate(date)}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d;
}
