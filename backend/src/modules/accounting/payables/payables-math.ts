import { Prisma } from '@prisma/client';
import { money, MoneyInput } from '../accounting-math';
import { allocateProportional } from '../posting-rules';

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);

/** What is still owed on a bill: total less debit notes less payments allocated (never below zero). */
export function billOutstanding(b: { total: MoneyInput; debitNotes: MoneyInput; paid: MoneyInput }): Dec {
  const left = money(b.total).minus(money(b.debitNotes)).minus(money(b.paid));
  return left.isNegative() ? ZERO : left;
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
 * One line takes the whole amount; several lines are scaled in proportion (A-B's `allocateProportional`: the rounding
 * remainder goes to the heaviest line), so the sum is exactly `newTotal`. Returns [] when there are no lines or
 * newTotal is zero.
 */
export function scaleBase(lines: BaseLine[], newTotal: MoneyInput): BaseLine[] {
  const target = money(newTotal);
  if (!lines.length || !target.gt(0)) return [];
  const shares = allocateProportional(target, lines.map((l) => l.amount));
  return lines.map((l, i) => ({ accountId: l.accountId, amount: shares[i] })).filter((l) => l.amount.gt(0));
}
