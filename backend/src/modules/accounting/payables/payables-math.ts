import { Prisma } from '@prisma/client';
import { money, MoneyInput } from '../accounting-math';

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);

export type BillStatusValue = 'OPEN' | 'PARTLY_PAID' | 'PAID' | 'CANCELLED';

/** What is still owed on a bill: total less debit notes less payments allocated (never below zero). */
export function billOutstanding(b: { total: MoneyInput; debitNotes: MoneyInput; paid: MoneyInput }): Dec {
  const left = money(b.total).minus(money(b.debitNotes)).minus(money(b.paid));
  return left.isNegative() ? ZERO : left;
}

/** Status from the amounts. CANCELLED is sticky (the caller does not recompute it). */
export function billStatusFor(b: { total: MoneyInput; debitNotes: MoneyInput; paid: MoneyInput }): Exclude<BillStatusValue, 'CANCELLED'> {
  if (billOutstanding(b).isZero()) return 'PAID';
  return money(b.paid).gt(0) ? 'PARTLY_PAID' : 'OPEN';
}

/** Date + n days (UTC midnight, the shape of a `@db.Date`). */
export function addDays(date: Date, days: number): Date {
  const d = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  d.setUTCDate(d.getUTCDate() + days);
  return d;
}

/** Whole days from `from` to `to` (to - from), by UTC calendar date. */
export function daysBetween(from: Date, to: Date): number {
  const a = Date.UTC(from.getUTCFullYear(), from.getUTCMonth(), from.getUTCDate());
  const b = Date.UTC(to.getUTCFullYear(), to.getUTCMonth(), to.getUTCDate());
  return Math.round((b - a) / 86_400_000);
}

export interface BaseLine {
  accountId: string;
  amount: Dec;
}

/**
 * Re-scales the debit side of a bill journal (inventory or expense lines, without GST) to a new taxable value.
 * One line takes the whole amount; several lines are scaled in proportion and the rounding remainder goes to the
 * largest line, so the sum is always exactly `newTotal`. Returns [] when there are no lines or newTotal is zero.
 */
export function scaleBase(lines: BaseLine[], newTotal: MoneyInput): BaseLine[] {
  const target = money(newTotal);
  if (!lines.length || !target.gt(0)) return [];
  if (lines.length === 1) return [{ accountId: lines[0].accountId, amount: target }];
  const old = lines.reduce((s, l) => s.plus(l.amount), ZERO);
  if (!old.gt(0)) return [{ accountId: lines[0].accountId, amount: target }];
  const scaled = lines.map((l) => ({ accountId: l.accountId, amount: money(target.times(l.amount).div(old)) }));
  const diff = target.minus(scaled.reduce((s, l) => s.plus(l.amount), ZERO));
  if (!diff.isZero()) {
    let big = 0;
    scaled.forEach((l, i) => {
      if (l.amount.gt(scaled[big].amount)) big = i;
    });
    scaled[big] = { accountId: scaled[big].accountId, amount: scaled[big].amount.plus(diff) };
  }
  return scaled.filter((l) => l.amount.gt(0));
}

/** "BILL-0042" style number. */
export const docNumber = (prefix: string, n: number): string => `${prefix}-${String(n).padStart(4, '0')}`;
