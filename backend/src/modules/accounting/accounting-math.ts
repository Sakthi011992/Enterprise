import { AccountType, Prisma } from '@prisma/client';
import { apiError } from '../../common/filters/api-error';

/**
 * Pure accounting maths (docs/phase-7/PLAN.md 2.4). No I/O, no database. Money is Prisma.Decimal end to end and is
 * rounded to 2 decimal places (half up) only at the edges. Calendar dates are handled as UTC date-only values
 * (the `@db.Date` convention: a Date at 00:00 UTC, or a 'YYYY-MM-DD' string).
 */

type Dec = Prisma.Decimal;
export type MoneyInput = Prisma.Decimal | number | string;
export type DateInput = Date | string;

const ZERO = new Prisma.Decimal(0);
const D = (v: MoneyInput | null | undefined): Dec => new Prisma.Decimal(v ?? 0);

/** Rounds to 2 decimal places, half up. */
export const money = (v: MoneyInput | null | undefined): Dec => D(v).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);

const sum = (xs: Dec[]): Dec => xs.reduce((a, b) => a.plus(b), ZERO);

// ---------------------------------------------------------------------------
// Dates
// ---------------------------------------------------------------------------

const DAY_MS = 86_400_000;

/** 'YYYY-MM-DD' of a Date (UTC parts) or of an ISO string (first 10 characters). */
export function isoDate(v: DateInput): string {
  if (typeof v === 'string') {
    const m = /^(\d{4}-\d{2}-\d{2})/.exec(v);
    if (!m) throw new Error(`Invalid date: ${v}`);
    return m[1];
  }
  if (Number.isNaN(v.getTime())) throw new Error('Invalid date');
  return v.toISOString().slice(0, 10);
}

/** Whole days since the epoch of the calendar date. */
function dayNumber(v: DateInput): number {
  const [y, m, d] = isoDate(v).split('-').map(Number);
  return Math.round(Date.UTC(y, m - 1, d) / DAY_MS);
}

// ---------------------------------------------------------------------------
// Journals
// ---------------------------------------------------------------------------

export interface JournalLineAmounts {
  debit?: MoneyInput | null;
  credit?: MoneyInput | null;
}

/**
 * Throws `JOURNAL_UNBALANCED` (400) unless the lines balance: at least two lines, every line has exactly one of
 * debit / credit above zero (never negative), and the sum of debits equals the sum of credits to the paisa
 * (each amount is rounded to 2 dp first). Returns the journal total (Σ debit).
 */
export function assertBalanced(lines: JournalLineAmounts[]): Dec {
  if (!Array.isArray(lines) || lines.length < 2) {
    throw apiError(400, 'JOURNAL_UNBALANCED', 'A journal needs at least two lines');
  }
  let debit = ZERO;
  let credit = ZERO;
  lines.forEach((l, i) => {
    const d = money(l.debit);
    const c = money(l.credit);
    if (d.isNegative() || c.isNegative()) {
      throw apiError(400, 'JOURNAL_UNBALANCED', `Line ${i + 1} has a negative amount`, { line: i + 1 });
    }
    if (d.gt(0) === c.gt(0)) {
      throw apiError(400, 'JOURNAL_UNBALANCED', `Line ${i + 1} needs exactly one of debit or credit above zero`, {
        line: i + 1,
      });
    }
    debit = debit.plus(d);
    credit = credit.plus(c);
  });
  if (!debit.eq(credit)) {
    throw apiError(400, 'JOURNAL_UNBALANCED', `Debits ${debit.toFixed(2)} and credits ${credit.toFixed(2)} differ`, {
      debit: debit.toFixed(2),
      credit: credit.toFixed(2),
    });
  }
  return debit;
}

// ---------------------------------------------------------------------------
// Cash counting
// ---------------------------------------------------------------------------

/**
 * Cash counted from a denomination map `{ "500": 58, "200": 31, ..., "coins": "120.00" }`: every numeric key is a
 * note face value (a positive whole number) and its value is the count (a non-negative whole number, number or
 * numeric string); `coins` is an amount in rupees. Anything else throws `DENOMINATION_INVALID` (400).
 */
export function denominationTotal(denoms: Record<string, number | string | null | undefined>): Dec {
  let total = ZERO;
  for (const [key, raw] of Object.entries(denoms ?? {})) {
    if (raw === null || raw === undefined || raw === '') continue;
    if (key === 'coins') {
      let coins: Dec;
      try {
        coins = D(raw);
      } catch {
        throw apiError(400, 'DENOMINATION_INVALID', 'The coins amount is not a number', { key });
      }
      if (coins.isNegative()) throw apiError(400, 'DENOMINATION_INVALID', 'The coins amount cannot be negative', { key });
      total = total.plus(money(coins));
      continue;
    }
    if (!/^[1-9]\d*$/.test(key)) {
      throw apiError(400, 'DENOMINATION_INVALID', `"${key}" is not a note value`, { key });
    }
    const countText = String(raw).trim();
    if (!/^\d+$/.test(countText)) {
      throw apiError(400, 'DENOMINATION_INVALID', `The count for ${key} must be a whole number`, { key });
    }
    total = total.plus(D(key).times(D(countText)));
  }
  return total;
}

// ---------------------------------------------------------------------------
// Payables
// ---------------------------------------------------------------------------

export interface AgeingBuckets {
  current: Dec;
  d1_30: Dec;
  d31_60: Dec;
  d61_90: Dec;
  d90p: Dec;
}

/**
 * Buckets outstanding amounts by days past due as of `asOf`: not yet due (due today or later) is `current`;
 * 1-30, 31-60, 61-90 and over 90 days past due follow. Items with nothing outstanding are ignored.
 */
export function ageingBuckets(items: { dueDate: DateInput; outstanding: MoneyInput }[], asOf: DateInput): AgeingBuckets {
  const out: AgeingBuckets = { current: ZERO, d1_30: ZERO, d31_60: ZERO, d61_90: ZERO, d90p: ZERO };
  const today = dayNumber(asOf);
  for (const it of items) {
    const amount = money(it.outstanding);
    if (!amount.gt(0)) continue;
    const late = today - dayNumber(it.dueDate);
    const key: keyof AgeingBuckets =
      late <= 0 ? 'current' : late <= 30 ? 'd1_30' : late <= 60 ? 'd31_60' : late <= 90 ? 'd61_90' : 'd90p';
    out[key] = out[key].plus(amount);
  }
  return out;
}

export interface BillForAllocation {
  id: string;
  outstanding: MoneyInput;
  dueDate: DateInput;
}
export interface Allocation {
  billId: string;
  amount: Dec;
}

/**
 * Splits a vendor payment across bills. Explicit allocations are applied first; whatever is left of `amount` is
 * spread over the bills still outstanding, oldest due date first (ties keep the input order). One entry per bill.
 *
 * Errors (all 400): `OVERPAYMENT` when `amount` exceeds the total outstanding or an explicit line exceeds its
 * bill's outstanding; `ALLOCATION_INVALID` for an unknown or repeated bill or a non-positive line;
 * `ALLOCATION_MISMATCH` when the explicit lines add up to more than `amount`; `VALIDATION_FAILED` for a
 * non-positive amount.
 */
export function allocatePayment(
  amount: MoneyInput,
  bills: BillForAllocation[],
  explicit?: { billId: string; amount: MoneyInput }[],
): Allocation[] {
  const pay = money(amount);
  if (!pay.gt(0)) throw apiError(400, 'VALIDATION_FAILED', 'The payment amount must be above zero', { field: 'amount' });

  const open = bills
    .map((b, index) => ({ id: b.id, index, due: dayNumber(b.dueDate), left: money(b.outstanding) }))
    .filter((b) => b.left.gt(0));
  const totalOutstanding = sum(open.map((b) => b.left));
  if (pay.gt(totalOutstanding)) {
    throw apiError(400, 'OVERPAYMENT', 'The payment is more than the total outstanding', {
      amount: pay.toFixed(2),
      outstanding: totalOutstanding.toFixed(2),
    });
  }

  const byId = new Map(open.map((b) => [b.id, b]));
  const result = new Map<string, Dec>();
  let remaining = pay;

  for (const e of explicit ?? []) {
    const line = money(e.amount);
    const bill = byId.get(e.billId);
    if (!bill || result.has(e.billId) || !line.gt(0)) {
      throw apiError(400, 'ALLOCATION_INVALID', 'Each bill can be allocated once, with an amount above zero', {
        billId: e.billId,
      });
    }
    if (line.gt(bill.left)) {
      throw apiError(400, 'OVERPAYMENT', 'An allocation is more than the bill outstanding', { billId: e.billId });
    }
    if (line.gt(remaining)) {
      throw apiError(400, 'ALLOCATION_MISMATCH', 'The allocations add up to more than the payment amount', {
        billId: e.billId,
      });
    }
    result.set(e.billId, line);
    bill.left = bill.left.minus(line);
    remaining = remaining.minus(line);
  }

  const oldestFirst = [...open].sort((a, b) => a.due - b.due || a.index - b.index);
  for (const b of oldestFirst) {
    if (!remaining.gt(0)) break;
    if (!b.left.gt(0)) continue;
    const take = remaining.lt(b.left) ? remaining : b.left;
    result.set(b.id, (result.get(b.id) ?? ZERO).plus(take));
    b.left = b.left.minus(take);
    remaining = remaining.minus(take);
  }
  return [...result].map(([billId, amt]) => ({ billId, amount: amt }));
}

// ---------------------------------------------------------------------------
// GST
// ---------------------------------------------------------------------------

export interface GstSplit {
  cgst: Dec;
  sgst: Dec;
  igst: Dec;
}

/**
 * Splits a known GST amount: intra-state halves it (the odd paisa goes to CGST), inter-state puts all of it in IGST.
 */
export function splitGstAmount(gst: MoneyInput, interState: boolean): GstSplit {
  const total = money(gst);
  if (total.isNegative()) throw apiError(400, 'VALIDATION_FAILED', 'GST cannot be negative', { field: 'gst' });
  if (interState) return { cgst: ZERO, sgst: ZERO, igst: total };
  const paise = total.times(100);
  const sgst = paise.div(2).floor().div(100);
  return { cgst: total.minus(sgst), sgst, igst: ZERO };
}

/**
 * GST on a taxable `amount` at `rateTotal` percent (the combined rate, e.g. 18 for 9 + 9), rounded to the paisa
 * and then split as in `splitGstAmount`.
 */
export function splitGst(amount: MoneyInput, rateTotal: number, interState: boolean): GstSplit {
  if (!(rateTotal >= 0) || !Number.isFinite(rateTotal)) {
    throw apiError(400, 'VALIDATION_FAILED', 'The GST rate must be zero or more', { field: 'rateTotal' });
  }
  const taxable = money(amount);
  if (taxable.isNegative()) throw apiError(400, 'VALIDATION_FAILED', 'The amount cannot be negative', { field: 'amount' });
  return splitGstAmount(taxable.times(D(rateTotal)).div(100), interState);
}

// ---------------------------------------------------------------------------
// Bank reconciliation
// ---------------------------------------------------------------------------

export interface BankLineLike {
  id: string;
  date: DateInput;
  /** Magnitude (always positive); the direction is separate. */
  amount: MoneyInput;
  /** IN = money into the bank (credit), OUT = money out. When both sides carry it, a mismatch scores 0. */
  direction?: 'IN' | 'OUT';
  description?: string | null;
  reference?: string | null;
}
export interface MatchCandidate {
  id: string;
  date: DateInput;
  amount: MoneyInput;
  direction?: 'IN' | 'OUT';
  narration?: string | null;
  reference?: string | null;
}

export const MATCH_THRESHOLD = 70;

const STOP_TOKENS = new Set([
  'the', 'and', 'for', 'neft', 'imps', 'rtgs', 'upi', 'cheque', 'chq', 'transfer', 'payment', 'pay', 'paid',
  'ref', 'no', 'txn', 'cr', 'dr', 'inr', 'to', 'by', 'from',
]);

function tokens(...parts: (string | null | undefined)[]): Set<string> {
  const out = new Set<string>();
  for (const p of parts) {
    for (const t of (p ?? '').toLowerCase().split(/[^a-z0-9]+/)) {
      if (t.length >= 3 && !STOP_TOKENS.has(t)) out.add(t);
    }
  }
  return out;
}

const squash = (s: string | null | undefined) => (s ?? '').toLowerCase().replace(/[^a-z0-9]/g, '');

/**
 * Likelihood (0 to 100, an integer) that a bank statement line and a ledger candidate are the same movement:
 * - amount: equal to the paisa, 50 (otherwise 0);
 * - date: 30 on the same day, minus 5 per day apart, up to 3 days (15 at 3 days), nothing beyond;
 * - reference / narration: up to 20 by the share of meaningful words (3+ letters, banking noise like NEFT/UPI
 *   dropped) that the two texts have in common, relative to the shorter one; identical references score the full 20.
 * Opposite directions (when both are given) score 0.
 */
export function bankMatchScore(bankLine: BankLineLike, candidate: MatchCandidate): number {
  if (bankLine.direction && candidate.direction && bankLine.direction !== candidate.direction) return 0;
  let score = 0;
  if (money(bankLine.amount).eq(money(candidate.amount))) score += 50;

  const gap = Math.abs(dayNumber(bankLine.date) - dayNumber(candidate.date));
  if (gap <= 3) score += 30 - 5 * gap;

  const refA = squash(bankLine.reference);
  const refB = squash(candidate.reference);
  if (refA.length >= 3 && refA === refB) {
    score += 20;
  } else {
    const a = tokens(bankLine.description, bankLine.reference);
    const b = tokens(candidate.narration, candidate.reference);
    if (a.size > 0 && b.size > 0) {
      let shared = 0;
      for (const t of a) if (b.has(t)) shared++;
      score += Math.round((20 * shared) / Math.min(a.size, b.size));
    }
  }
  return Math.min(100, score);
}

export interface BestMatch {
  lineId: string;
  candidateId: string;
  score: number;
}

/**
 * One-to-one pairs scoring at least `MATCH_THRESHOLD` (70), chosen greedily from the highest score down. Ties keep
 * the input order of lines, then candidates.
 */
export function bestMatches(lines: BankLineLike[], candidates: MatchCandidate[]): BestMatch[] {
  const pairs: (BestMatch & { li: number; ci: number })[] = [];
  lines.forEach((l, li) =>
    candidates.forEach((c, ci) => {
      const score = bankMatchScore(l, c);
      if (score >= MATCH_THRESHOLD) pairs.push({ lineId: l.id, candidateId: c.id, score, li, ci });
    }),
  );
  pairs.sort((a, b) => b.score - a.score || a.li - b.li || a.ci - b.ci);
  const usedLines = new Set<string>();
  const usedCandidates = new Set<string>();
  const out: BestMatch[] = [];
  for (const p of pairs) {
    if (usedLines.has(p.lineId) || usedCandidates.has(p.candidateId)) continue;
    usedLines.add(p.lineId);
    usedCandidates.add(p.candidateId);
    out.push({ lineId: p.lineId, candidateId: p.candidateId, score: p.score });
  }
  return out;
}

// ---------------------------------------------------------------------------
// Bank CSV
// ---------------------------------------------------------------------------

export interface BankCsvRow {
  /** 1-based line number in the file (a quoted multi-line field counts as one record; this is the record number). */
  line: number;
  /** 'YYYY-MM-DD' */
  date: string;
  description: string;
  reference: string | null;
  /** Money out. */
  debit: Dec;
  /** Money in. */
  credit: Dec;
  balance: Dec | null;
}
export interface BankCsvError {
  line: number;
  message: string;
}
export interface BankCsvResult {
  rows: BankCsvRow[];
  errors: BankCsvError[];
}
/** Explicit column names (matched case-insensitively, ignoring punctuation) overriding the built-in aliases. */
export interface BankCsvMapping {
  date?: string;
  description?: string;
  reference?: string;
  debit?: string;
  credit?: string;
  /** A single signed amount column (negative = money out); used only when there are no debit / credit columns. */
  amount?: string;
  balance?: string;
}

const norm = (s: string) => s.toLowerCase().replace(/[^a-z0-9]/g, '');

// Normalised header aliases. HDFC: Date, Narration, Chq./Ref.No., Value Dt, Withdrawal Amt., Deposit Amt.,
// Closing Balance. ICICI: Transaction Date, Transaction Remarks, Withdrawal Amount (INR ), Deposit Amount (INR ),
// Balance (INR ). SBI: Txn Date, Description, Ref No./Cheque No., Debit, Credit, Balance.
const ALIASES = {
  date: ['date', 'txndate', 'transactiondate', 'tranxdate', 'postingdate', 'postdate', 'bookingdate'],
  dateFallback: ['valuedt', 'valuedate'],
  description: ['narration', 'description', 'transactionremarks', 'remarks', 'particulars', 'transactiondetails', 'details'],
  reference: [
    'chqrefno', 'chqrefnumber', 'refnochequeno', 'refno', 'ref', 'refnumber', 'chequeno', 'chequenumber',
    'reference', 'referenceno', 'referencenumber', 'txnrefno', 'transactionreference', 'utr', 'utrno', 'refchqno', 'chqno',
  ],
  debit: ['withdrawalamt', 'withdrawalamount', 'withdrawalamountinr', 'withdrawal', 'withdrawals', 'debit', 'debitamount', 'debitamt', 'debits', 'dr'],
  credit: ['depositamt', 'depositamount', 'depositamountinr', 'deposit', 'deposits', 'credit', 'creditamount', 'creditamt', 'credits', 'cr'],
  amount: ['amount', 'transactionamount', 'txnamount'],
  balance: ['closingbalance', 'balance', 'balanceinr', 'runningbalance', 'availablebalance'],
} as const;

type Field = 'date' | 'description' | 'reference' | 'debit' | 'credit' | 'amount' | 'balance';

/** RFC 4180 style parser: quoted fields, "" escapes, commas / newlines inside quotes, CRLF, BOM. */
function parseCsvRecords(text: string): string[][] {
  const src = text.replace(/^﻿/, '');
  const firstLine = src.split(/\r?\n/).find((l) => l.trim().length > 0) ?? '';
  const count = (ch: string) => firstLine.split(ch).length - 1;
  const delimiter = count('\t') > count(',') && count('\t') >= count(';') ? '\t' : count(';') > count(',') ? ';' : ',';

  const records: string[][] = [];
  let row: string[] = [];
  let field = '';
  let quoted = false;
  let i = 0;
  const endField = () => {
    row.push(field);
    field = '';
  };
  const endRow = () => {
    endField();
    records.push(row);
    row = [];
  };
  while (i < src.length) {
    const ch = src[i];
    if (quoted) {
      if (ch === '"') {
        if (src[i + 1] === '"') {
          field += '"';
          i += 2;
          continue;
        }
        quoted = false;
        i++;
        continue;
      }
      field += ch;
      i++;
      continue;
    }
    if (ch === '"' && field.trim() === '') {
      quoted = true;
      field = '';
      i++;
    } else if (ch === delimiter) {
      endField();
      i++;
    } else if (ch === '\r') {
      endRow();
      i += src[i + 1] === '\n' ? 2 : 1;
    } else if (ch === '\n') {
      endRow();
      i++;
    } else {
      field += ch;
      i++;
    }
  }
  if (field.length > 0 || row.length > 0) endRow();
  return records;
}

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/**
 * Bank statement dates to 'YYYY-MM-DD': DD/MM/YYYY, DD-MM-YYYY, DD.MM.YYYY, DD/MM/YY, YYYY-MM-DD, YYYY/MM/DD,
 * DD-Mon-YY, DD-Mon-YYYY, DD Mon YYYY (month names in English, 3 letters or longer). Two-digit years are 20xx
 * (69 or below) or 19xx. Returns null when the text is not a real calendar date.
 */
export function parseBankDate(text: string): string | null {
  const t = text.trim();
  let y: number;
  let m: number;
  let d: number;
  let match: RegExpExecArray | null;
  if ((match = /^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[T ].*)?$/.exec(t))) {
    [y, m, d] = [Number(match[1]), Number(match[2]), Number(match[3])];
  } else if ((match = /^(\d{1,2})[-/. ]([A-Za-z]{3,9})[-/. ,]+(\d{2}|\d{4})$/.exec(t))) {
    d = Number(match[1]);
    m = MONTHS.indexOf(match[2].slice(0, 3).toLowerCase()) + 1;
    y = Number(match[3]);
    if (m === 0) return null;
    if (match[3].length === 2) y += y <= 69 ? 2000 : 1900;
  } else if ((match = /^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2}|\d{4})$/.exec(t))) {
    d = Number(match[1]);
    m = Number(match[2]);
    y = Number(match[3]);
    if (match[3].length === 2) y += y <= 69 ? 2000 : 1900;
  } else {
    return null;
  }
  const probe = new Date(Date.UTC(y, m - 1, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== m - 1 || probe.getUTCDate() !== d) return null;
  return `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}

/**
 * Amount text to a Decimal: thousands commas, spaces, currency marks (Rs, INR, rupee sign), parentheses or a
 * leading minus for negatives, a trailing Cr / Dr (Dr = negative). Empty text and "-" are `null`; junk throws.
 */
function parseAmount(text: string): Dec | null {
  let t = text.trim();
  if (t === '' || t === '-' || t === '--') return null;
  let negative = false;
  const suffix = /\s*(cr|dr)\.?$/i.exec(t);
  if (suffix) {
    negative = suffix[1].toLowerCase() === 'dr';
    t = t.slice(0, suffix.index);
  }
  if (/^\(.*\)$/.test(t)) {
    negative = !negative;
    t = t.slice(1, -1);
  }
  t = t.replace(/^(rs\.?|inr|₹)\s*/i, '').replace(/[,\s]/g, '');
  if (t.startsWith('-')) {
    negative = !negative;
    t = t.slice(1);
  }
  if (!/^\d+(\.\d+)?$|^\.\d+$/.test(t)) throw new Error(`"${text.trim()}" is not an amount`);
  const v = D(t);
  return negative ? v.neg() : v;
}

/**
 * Parses a bank statement CSV and reports bad rows instead of failing the file.
 *
 * - Leading account-information lines are skipped: the header row is the first one with a date column and an
 *   amount column (debit / credit, or a signed amount).
 * - Blank rows, and rows with an empty date cell (opening balance, totals, footers), are skipped silently.
 * - A row with an unreadable date or amount, no amount, both debit and credit, or a negative debit or credit is
 *   reported in `errors` and left out of `rows`.
 * - With a single signed `amount` column, a negative amount is money out.
 * Throws `BANK_CSV_UNRECOGNISED` (400) when no header row can be found.
 */
export function parseBankCsvDetailed(text: string, mapping?: BankCsvMapping): BankCsvResult {
  const records = parseCsvRecords(text);

  const findColumns = (header: string[]): Partial<Record<Field, number>> => {
    const names = header.map(norm);
    const pick = (field: Field, explicit: string | undefined, aliases: readonly string[]): number | undefined => {
      if (explicit) {
        const i = names.indexOf(norm(explicit));
        return i >= 0 ? i : undefined;
      }
      for (const a of aliases) {
        const i = names.indexOf(a);
        if (i >= 0) return i;
      }
      return undefined;
    };
    const cols: Partial<Record<Field, number>> = {
      date: pick('date', mapping?.date, ALIASES.date) ?? (mapping?.date ? undefined : pick('date', undefined, ALIASES.dateFallback)),
      description: pick('description', mapping?.description, ALIASES.description),
      reference: pick('reference', mapping?.reference, ALIASES.reference),
      debit: pick('debit', mapping?.debit, ALIASES.debit),
      credit: pick('credit', mapping?.credit, ALIASES.credit),
      amount: pick('amount', mapping?.amount, ALIASES.amount),
      balance: pick('balance', mapping?.balance, ALIASES.balance),
    };
    return cols;
  };
  const usable = (c: Partial<Record<Field, number>>) =>
    c.date !== undefined && (c.debit !== undefined || c.credit !== undefined || c.amount !== undefined);

  let headerIndex = -1;
  let cols: Partial<Record<Field, number>> = {};
  for (let i = 0; i < records.length; i++) {
    const c = findColumns(records[i]);
    if (usable(c)) {
      headerIndex = i;
      cols = c;
      break;
    }
  }
  if (headerIndex < 0) {
    throw apiError(
      400,
      'BANK_CSV_UNRECOGNISED',
      'The file has no header row with a date column and debit / credit (or amount) columns',
    );
  }
  const split = cols.debit !== undefined || cols.credit !== undefined;

  const rows: BankCsvRow[] = [];
  const errors: BankCsvError[] = [];
  const cell = (r: string[], i: number | undefined) => (i === undefined ? '' : (r[i] ?? '').trim());

  for (let i = headerIndex + 1; i < records.length; i++) {
    const r = records[i];
    const line = i + 1;
    if (r.every((c) => c.trim() === '')) continue;
    const dateText = cell(r, cols.date);
    if (dateText === '') continue;
    const date = parseBankDate(dateText);
    if (!date) {
      errors.push({ line, message: `Unreadable date "${dateText}"` });
      continue;
    }
    try {
      let debit = ZERO;
      let credit = ZERO;
      if (split) {
        const dv = parseAmount(cell(r, cols.debit));
        const cv = parseAmount(cell(r, cols.credit));
        if ((dv && dv.isNegative()) || (cv && cv.isNegative())) throw new Error('Negative debit or credit');
        debit = money(dv);
        credit = money(cv);
      } else {
        const av = parseAmount(cell(r, cols.amount));
        if (av) {
          if (av.isNegative()) debit = money(av.abs());
          else credit = money(av);
        }
      }
      if (debit.gt(0) && credit.gt(0)) throw new Error('Both debit and credit have an amount');
      if (!debit.gt(0) && !credit.gt(0)) throw new Error('No amount');
      const bal = parseAmount(cell(r, cols.balance));
      rows.push({
        line,
        date,
        description: cell(r, cols.description).replace(/\s+/g, ' '),
        reference: cell(r, cols.reference) || null,
        debit,
        credit,
        balance: bal ? money(bal) : null,
      });
    } catch (e) {
      errors.push({ line, message: (e as Error).message });
    }
  }
  return { rows, errors };
}

/** The readable rows of a bank statement CSV; see `parseBankCsvDetailed` for the rules and for the rejected rows. */
export function parseBankCsv(text: string, mapping?: BankCsvMapping): BankCsvRow[] {
  return parseBankCsvDetailed(text, mapping).rows;
}

// ---------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------

export interface AccountRef {
  id?: string;
  code: string;
  name: string;
  systemKey?: string | null;
}
export interface AccountBalance {
  account: AccountRef;
  type: AccountType;
  debit: MoneyInput;
  credit: MoneyInput;
}
export interface PlLine {
  account: AccountRef;
  amount: Dec;
}
export interface ProfitAndLoss {
  /** Credit minus debit per income account (discounts given appear negative). */
  income: PlLine[];
  /** Cost of sales: the 5xxx accounts (COGS, wastage, purchase returns), debit minus credit. */
  cogs: PlLine[];
  grossProfit: Dec;
  /** The other EXPENSE accounts, debit minus credit. */
  expenses: PlLine[];
  netProfit: Dec;
  totalIncome: Dec;
  totalCogs: Dec;
  totalExpenses: Dec;
  /** grossProfit / totalIncome x 100, 2 dp; null without income. */
  grossMarginPct: number | null;
}

const COST_OF_SALES_KEYS = new Set(['COGS_LIQUOR', 'COGS_OTHER', 'WASTAGE', 'PURCHASE_RETURNS']);
const isCostOfSales = (a: AccountRef) => (a.systemKey ? COST_OF_SALES_KEYS.has(a.systemKey) : false) || a.code.startsWith('5');
const byCode = (a: PlLine, b: PlLine) => (a.account.code < b.account.code ? -1 : a.account.code > b.account.code ? 1 : 0);

/**
 * Profit and loss from account balances (period movements, one row per account). Zero balances are left out and
 * asset / liability / equity accounts are ignored. Lines are ordered by account code.
 */
export function plFrom(balances: AccountBalance[]): ProfitAndLoss {
  const income: PlLine[] = [];
  const cogs: PlLine[] = [];
  const expenses: PlLine[] = [];
  for (const b of balances) {
    const dr = money(b.debit);
    const cr = money(b.credit);
    if (b.type === 'INCOME') {
      const amount = cr.minus(dr);
      if (!amount.isZero()) income.push({ account: b.account, amount });
    } else if (b.type === 'EXPENSE') {
      const amount = dr.minus(cr);
      if (amount.isZero()) continue;
      (isCostOfSales(b.account) ? cogs : expenses).push({ account: b.account, amount });
    }
  }
  income.sort(byCode);
  cogs.sort(byCode);
  expenses.sort(byCode);
  const totalIncome = sum(income.map((l) => l.amount));
  const totalCogs = sum(cogs.map((l) => l.amount));
  const totalExpenses = sum(expenses.map((l) => l.amount));
  const grossProfit = totalIncome.minus(totalCogs);
  return {
    income,
    cogs,
    grossProfit,
    expenses,
    netProfit: grossProfit.minus(totalExpenses),
    totalIncome,
    totalCogs,
    totalExpenses,
    grossMarginPct: totalIncome.isZero() ? null : grossProfit.div(totalIncome).times(100).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP).toNumber(),
  };
}

export interface TrialBalanceRow {
  account: AccountRef;
  type: AccountType;
  debit: Dec;
  credit: Dec;
}
export interface TrialBalance {
  rows: TrialBalanceRow[];
  totalDebit: Dec;
  totalCredit: Dec;
  balanced: boolean;
}

/**
 * Trial balance: each account's net balance in the debit or credit column (zero balances left out), rows ordered by
 * code. `balanced` is true when the two column totals are equal.
 */
export function trialBalance(balances: AccountBalance[]): TrialBalance {
  const rows: TrialBalanceRow[] = [];
  for (const b of balances) {
    const net = money(b.debit).minus(money(b.credit));
    if (net.isZero()) continue;
    rows.push({
      account: b.account,
      type: b.type,
      debit: net.gt(0) ? net : ZERO,
      credit: net.lt(0) ? net.neg() : ZERO,
    });
  }
  rows.sort((a, b) => (a.account.code < b.account.code ? -1 : a.account.code > b.account.code ? 1 : 0));
  const totalDebit = sum(rows.map((r) => r.debit));
  const totalCredit = sum(rows.map((r) => r.credit));
  return { rows, totalDebit, totalCredit, balanced: totalDebit.eq(totalCredit) };
}

// ---------------------------------------------------------------------------
// Tally export
// ---------------------------------------------------------------------------

export type TallyVoucherKind = 'SALES' | 'PURCHASE' | 'PAYMENT' | 'RECEIPT' | 'JOURNAL';

export interface TallyVoucher {
  kind: TallyVoucherKind;
  date: DateInput;
  /** Journal number, e.g. "JV-000123". */
  number?: string | null;
  narration?: string | null;
  entries: { ledgerName: string; debit?: MoneyInput | null; credit?: MoneyInput | null }[];
}
export interface TallyConfig {
  companyName?: string;
  salesVoucherType?: string;
  purchaseVoucherType?: string;
}

const xmlEscape = (s: string): string =>
  s
    // eslint-disable-next-line no-control-regex
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F￾￿]/g, '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');

/**
 * Tally Prime "Import Data" XML for a set of vouchers.
 *
 * Output (2-space indent, LF line endings, no trailing newline): an XML declaration, then
 * ENVELOPE > HEADER > TALLYREQUEST "Import Data" and BODY > IMPORTDATA > REQUESTDESC (REPORTNAME "Vouchers",
 * STATICVARIABLES > SVCURRENTCOMPANY when the company name is not blank) and REQUESTDATA > one TALLYMESSAGE per
 * voucher > VOUCHER (VCHTYPE, ACTION="Create") with DATE (YYYYMMDD), VOUCHERTYPENAME, VOUCHERNUMBER (when given),
 * NARRATION (when given) and one ALLLEDGERENTRIES.LIST per non-zero entry: LEDGERNAME, ISDEEMEDPOSITIVE ("Yes" for
 * a debit) and AMOUNT with 2 decimals, no thousands separator, in Tally's sign (debit negative, credit positive).
 * SALES and PURCHASE use the configured voucher type names (defaults "Sales" and "Purchase"); PAYMENT, RECEIPT and
 * JOURNAL are "Payment", "Receipt" and "Journal". All text is XML-escaped.
 */
export function tallyXml(vouchers: TallyVoucher[], config: TallyConfig = {}): string {
  const typeName = (k: TallyVoucherKind): string => {
    switch (k) {
      case 'SALES':
        return config.salesVoucherType?.trim() || 'Sales';
      case 'PURCHASE':
        return config.purchaseVoucherType?.trim() || 'Purchase';
      case 'PAYMENT':
        return 'Payment';
      case 'RECEIPT':
        return 'Receipt';
      default:
        return 'Journal';
    }
  };
  const out: string[] = [];
  const push = (depth: number, line: string) => out.push(`${'  '.repeat(depth)}${line}`);

  out.push('<?xml version="1.0" encoding="UTF-8"?>');
  push(0, '<ENVELOPE>');
  push(1, '<HEADER>');
  push(2, '<TALLYREQUEST>Import Data</TALLYREQUEST>');
  push(1, '</HEADER>');
  push(1, '<BODY>');
  push(2, '<IMPORTDATA>');
  push(3, '<REQUESTDESC>');
  push(4, '<REPORTNAME>Vouchers</REPORTNAME>');
  const company = config.companyName?.trim();
  if (company) {
    push(4, '<STATICVARIABLES>');
    push(5, `<SVCURRENTCOMPANY>${xmlEscape(company)}</SVCURRENTCOMPANY>`);
    push(4, '</STATICVARIABLES>');
  }
  push(3, '</REQUESTDESC>');
  push(3, '<REQUESTDATA>');
  for (const v of vouchers) {
    const type = typeName(v.kind);
    push(4, '<TALLYMESSAGE xmlns:UDF="TallyUDF">');
    push(5, `<VOUCHER VCHTYPE="${xmlEscape(type)}" ACTION="Create" OBJVIEW="Accounting Voucher View">`);
    push(6, `<DATE>${isoDate(v.date).replace(/-/g, '')}</DATE>`);
    push(6, `<VOUCHERTYPENAME>${xmlEscape(type)}</VOUCHERTYPENAME>`);
    if (v.number) push(6, `<VOUCHERNUMBER>${xmlEscape(v.number)}</VOUCHERNUMBER>`);
    if (v.narration) push(6, `<NARRATION>${xmlEscape(v.narration)}</NARRATION>`);
    for (const e of v.entries) {
      const net = money(e.debit).minus(money(e.credit));
      if (net.isZero()) continue;
      const isDebit = net.gt(0);
      push(6, '<ALLLEDGERENTRIES.LIST>');
      push(7, `<LEDGERNAME>${xmlEscape(e.ledgerName)}</LEDGERNAME>`);
      push(7, `<ISDEEMEDPOSITIVE>${isDebit ? 'Yes' : 'No'}</ISDEEMEDPOSITIVE>`);
      push(7, `<AMOUNT>${(isDebit ? net.neg() : net.abs()).toFixed(2)}</AMOUNT>`);
      push(6, '</ALLLEDGERENTRIES.LIST>');
    }
    push(5, '</VOUCHER>');
    push(4, '</TALLYMESSAGE>');
  }
  push(3, '</REQUESTDATA>');
  push(2, '</IMPORTDATA>');
  push(1, '</BODY>');
  out.push('</ENVELOPE>');
  return out.join('\n');
}
