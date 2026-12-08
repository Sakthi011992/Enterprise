import { Prisma } from '@prisma/client';
import { money } from '../../accounting/accounting-math';
import type { PostLineInput } from '../../accounting/ledger.service';
import { gstSplitHalf, settlementDifference, settlementExpected } from '../online-math';

type Dec = Prisma.Decimal;

/** What a settlement carries, as exact decimals. */
export interface SettlementFigures {
  expected: Dec;
  commission: Dec;
  commissionGst: Dec;
  tds: Dec;
  otherDeductions: Dec;
  adjustments: Dec;
  payout: Dec;
}

/** Expected, count and difference of a settlement from the completed orders of its period and the entered amounts. */
export function computeSettlement(
  orders: { total: Dec | string | number }[],
  entered: Omit<SettlementFigures, 'expected'>,
): { expected: Dec; ordersCount: number; difference: Dec } {
  const expected = settlementExpected(orders);
  return { expected, ordersCount: orders.length, difference: settlementDifference({ ...entered, expected }) };
}

const debit = (accountKey: string, amount: Dec, memo?: string): PostLineInput[] => {
  const a = money(amount);
  return a.gt(0) ? [{ accountKey, debit: a, ...(memo ? { memo } : {}) }] : [];
};
const credit = (accountKey: string, amount: Dec, memo?: string): PostLineInput[] => {
  const a = money(amount);
  return a.gt(0) ? [{ accountKey, credit: a, ...(memo ? { memo } : {}) }] : [];
};

/**
 * AGGREGATOR_SETTLEMENT journal (docs/phase-10/PLAN.md 2.6):
 *   Dr Bank (payout), Dr Aggregator commission, Dr GST input CGST / SGST (half each, odd paisa to SGST),
 *   Dr TDS receivable, Dr Aggregator other deductions
 *   / Cr Aggregator receivable (expected), Cr Aggregator other deductions (adjustments; a negative one debits it).
 * Any difference goes to Suspense (credit when more arrived than expected, debit when less) with the memo
 * "Settlement difference". It balances because payout + deductions = expected + adjustments + difference.
 */
export function settlementLines(s: SettlementFigures & { difference: Dec }): PostLineInput[] {
  const gst = gstSplitHalf(s.commissionGst);
  const diff = money(s.difference);
  const adj = money(s.adjustments);
  return [
    ...debit('BANK', s.payout),
    ...debit('EXP_AGGREGATOR_COMMISSION', s.commission),
    ...debit('GST_INPUT_CGST', gst.cgst),
    ...debit('GST_INPUT_SGST', gst.sgst),
    ...debit('TDS_RECEIVABLE', s.tds),
    ...debit('EXP_AGGREGATOR_OTHER', s.otherDeductions),
    ...(adj.isNegative() ? debit('EXP_AGGREGATOR_OTHER', adj.neg(), 'Adjustment') : []),
    ...(diff.isNegative() ? debit('SUSPENSE', diff.neg(), 'Settlement difference') : []),
    ...credit('AGGREGATOR_RECEIVABLE', s.expected),
    ...(adj.gt(0) ? credit('EXP_AGGREGATOR_OTHER', adj, 'Adjustment') : []),
    ...(diff.gt(0) ? credit('SUSPENSE', diff, 'Settlement difference') : []),
  ];
}

/** Days (inclusive) two date-only ranges share, 0 when they do not overlap. Dates are 'YYYY-MM-DD'. */
export function overlapDays(aFrom: string, aTo: string, bFrom: string, bTo: string): number {
  const from = aFrom > bFrom ? aFrom : bFrom;
  const to = aTo < bTo ? aTo : bTo;
  if (from > to) return 0;
  return dayCount(from, to);
}

/** Inclusive number of days between two 'YYYY-MM-DD' dates. */
export function dayCount(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000) + 1;
}

