import { Prisma } from '@prisma/client';
import { datesBetween } from '../hr/hr-math';
import type { PostLineInput } from '../accounting/ledger.service';
import { royalty } from '../multi-outlet/multi-outlet-math';

type Dec = Prisma.Decimal;
const D = (v: Dec | number | string | null | undefined): Dec => new Prisma.Decimal(v ?? 0);
const ZERO = D(0);

/** One locked Z close: its business date and the totals JSON saved with it (docs/phase-2/PLAN.md 1.6). */
export interface LockedClose {
  businessDate: Date;
  totals: unknown;
}

const iso = (d: Date) => d.toISOString().slice(0, 10);

/**
 * Net sales of one closed day: after discounts, before tax, excluding service charge and tips
 * (D-8). The totals JSON holds `gross` (Σ order subtotal) and `discounts`, both strings.
 */
export function netOfTotals(totals: unknown): Dec {
  const t = (totals ?? {}) as { gross?: unknown; discounts?: unknown };
  const num = (v: unknown) => (typeof v === 'string' || typeof v === 'number' ? D(v) : ZERO);
  return num(t.gross).sub(num(t.discounts));
}

/**
 * The royalty base of a period: Σ net sales of the locked closes, and the dates (every date from `from` to `to`)
 * that have no locked close. Issuing needs the second list empty.
 */
export function closedSales(closes: readonly LockedClose[], from: string, to: string): { netSales: Dec; unlockedDays: string[] } {
  const locked = new Map<string, Dec>();
  for (const c of closes) locked.set(iso(c.businessDate), netOfTotals(c.totals));
  const dates = datesBetween(from, to);
  let netSales = ZERO;
  for (const d of dates) netSales = netSales.add(locked.get(d) ?? ZERO);
  return { netSales, unlockedDays: dates.filter((d) => !locked.has(d)) };
}

/** First month day or the agreement start, whichever is later; `null` when the agreement starts after the month ends. */
export function periodFor(month: { from: string; to: string }, agreementStart: string): { from: string; to: string } | null {
  const from = agreementStart > month.from ? agreementStart : month.from;
  return from > month.to ? null : { from, to: month.to };
}

export interface RoyaltyLinesInput {
  royalty: Dec;
  marketing: Dec;
  cgst: Dec;
  sgst: Dec;
  igst: Dec;
  total: Dec;
}

const nonZero = (lines: PostLineInput[]): PostLineInput[] =>
  lines.filter((l) => !D(l.debit as Dec | undefined).isZero() || !D(l.credit as Dec | undefined).isZero());

/** Franchisor's entry (outlet null): Dr Franchise receivable / Cr Royalty income, Marketing fee income, GST output. */
export function royaltyLines(s: RoyaltyLinesInput): PostLineInput[] {
  return nonZero([
    { accountKey: 'FRANCHISE_RECEIVABLE', debit: s.total },
    { accountKey: 'ROYALTY_INCOME', credit: s.royalty },
    { accountKey: 'MARKETING_FEE_INCOME', credit: s.marketing },
    { accountKey: 'GST_OUTPUT_CGST', credit: s.cgst },
    { accountKey: 'GST_OUTPUT_SGST', credit: s.sgst },
    { accountKey: 'GST_OUTPUT_IGST', credit: s.igst },
  ]);
}

/** Franchisee's mirror (outlet = franchise): Dr Royalty & franchise fees, GST input / Cr Franchisor payable. */
export function royaltyMirrorLines(s: RoyaltyLinesInput): PostLineInput[] {
  return nonZero([
    { accountKey: 'EXP_ROYALTY', debit: s.royalty.add(s.marketing) },
    { accountKey: 'GST_INPUT_CGST', debit: s.cgst },
    { accountKey: 'GST_INPUT_SGST', debit: s.sgst },
    { accountKey: 'GST_INPUT_IGST', debit: s.igst },
    { accountKey: 'FRANCHISOR_PAYABLE', credit: s.total },
  ]);
}

/** UPI settles to the bank. */
export function receiptAccountKey(method: string): 'BANK' | 'CASH' {
  return method === 'CASH' ? 'CASH' : 'BANK';
}

/** Receipt (outlet null): Dr Bank or Cash / Cr Franchise receivable. */
export function receiptLines(method: string, amount: Dec): PostLineInput[] {
  return [
    { accountKey: receiptAccountKey(method), debit: amount },
    { accountKey: 'FRANCHISE_RECEIVABLE', credit: amount },
  ];
}

/** Franchisee's mirror of a receipt (outlet = franchise): Dr Franchisor payable / Cr Bank or Cash. */
export function receiptMirrorLines(method: string, amount: Dec): PostLineInput[] {
  return [
    { accountKey: 'FRANCHISOR_PAYABLE', debit: amount },
    { accountKey: receiptAccountKey(method), credit: amount },
  ];
}

/** The statement figures for a net-sales base under an agreement. */
export function statementFigures(
  netSales: Dec,
  terms: { royaltyPercent: Dec; marketingFeePercent: Dec },
  gstPercent: Dec,
  franchisorState: string,
  franchiseeState: string | null,
) {
  return royalty(netSales, terms.royaltyPercent, terms.marketingFeePercent, gstPercent, franchisorState, franchiseeState);
}

export type AccountKind = 'SUPPLY' | 'STATEMENT' | 'RECEIPT';

export interface AccountSource {
  date: string;
  kind: AccountKind;
  number: string;
  amount: Dec;
  id: string;
  /** What a receipt was booked against (statement or supply invoice); null for the rest and for on-account receipts. */
  against?: { statementId: string | null; indentId: string | null };
}

export interface AccountRowView {
  id: string;
  date: string;
  kind: AccountKind;
  number: string;
  debit: string;
  credit: string;
  balance: string;
}

const KIND_RANK: Record<AccountKind, number> = { SUPPLY: 0, STATEMENT: 1, RECEIPT: 2 };

/**
 * Statement of account: supply invoices and statements are debits, receipts are credits, in date order (invoices,
 * then statements, then receipts on the same day), with a running balance owed by the franchisee.
 */
export function accountRows(sources: readonly AccountSource[]): { rows: AccountRowView[]; balance: string } {
  const sorted = [...sources].sort(
    (a, b) => a.date.localeCompare(b.date) || KIND_RANK[a.kind] - KIND_RANK[b.kind] || a.number.localeCompare(b.number),
  );
  let balance = ZERO;
  const rows = sorted.map((s): AccountRowView => {
    const debit = s.kind === 'RECEIPT' ? ZERO : s.amount;
    const credit = s.kind === 'RECEIPT' ? s.amount : ZERO;
    balance = balance.add(debit).sub(credit);
    return { id: s.id, date: s.date, kind: s.kind, number: s.number, debit: debit.toFixed(2), credit: credit.toFixed(2), balance: balance.toFixed(2) };
  });
  return { rows, balance: balance.toFixed(2) };
}

/** Invoices and statements still owing money: total less the receipts booked against each (on-account ones excluded). */
export function openItems(
  invoices: readonly { id: string; kind: 'SUPPLY' | 'STATEMENT'; number: string; date: string; total: Dec; paid: Dec }[],
): { id: string; kind: 'SUPPLY' | 'STATEMENT'; number: string; date: string; total: string; paid: string; due: string }[] {
  return invoices
    .filter((i) => i.total.sub(i.paid).gt(0))
    .map((i) => ({ id: i.id, kind: i.kind, number: i.number, date: i.date, total: i.total.toFixed(2), paid: i.paid.toFixed(2), due: i.total.sub(i.paid).toFixed(2) }));
}
