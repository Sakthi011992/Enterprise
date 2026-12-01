import { Prisma } from '@prisma/client';
import { AgeingBuckets, ageingBuckets, money, MoneyInput } from '../accounting-math';

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);

export interface ArEntry {
  date: Date;
  /** Signed: positive raises the balance (charge), negative lowers it (settlement). */
  amount: MoneyInput;
}

export interface OpenCharge {
  date: Date;
  outstanding: Dec;
}

/**
 * First in, first out: every negative entry (settlement, credit adjustment) pays down the oldest charges first.
 * `entries` must be in date order. Returns the charges that still have something outstanding.
 */
export function openCharges(entries: ArEntry[]): OpenCharge[] {
  let credits = ZERO;
  for (const e of entries) {
    const a = money(e.amount);
    if (a.isNegative()) credits = credits.plus(a.abs());
  }
  const open: OpenCharge[] = [];
  for (const e of entries) {
    const a = money(e.amount);
    if (!a.gt(0)) continue;
    const used = credits.lt(a) ? credits : a;
    credits = credits.minus(used);
    const left = a.minus(used);
    if (left.gt(0)) open.push({ date: e.date, outstanding: left });
  }
  return open;
}

/** Receivable ageing: days since the charge date (a charge is "due" the day it is made), same buckets as payables. */
export function arAgeing(entries: ArEntry[], asOf: Date | string): { buckets: AgeingBuckets; oldestUnpaid: Date | null; outstanding: Dec } {
  const open = openCharges(entries);
  return {
    buckets: ageingBuckets(open.map((o) => ({ dueDate: o.date, outstanding: o.outstanding })), asOf),
    oldestUnpaid: open.length ? open[0].date : null,
    outstanding: open.reduce((s, o) => s.plus(o.outstanding), ZERO),
  };
}

/** Adds a running balance to date-ordered entries, starting from `opening`. */
export function withRunningBalance<T extends { amount: MoneyInput }>(rows: T[], opening: MoneyInput): (T & { balance: Dec })[] {
  let bal = money(opening);
  return rows.map((r) => {
    bal = bal.plus(money(r.amount));
    return { ...r, balance: bal };
  });
}
