import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { bankSideTotal, clearingFee, clearingHint, directionOf, hashRows, lineHash, shiftDate, withinFeeLimit } from './bank-match';

const D = (v: number | string) => new Prisma.Decimal(v);
const codeOf = (e: unknown) => (e as HttpException).getResponse() as { code: string };
const row = (over: Partial<{ date: string; debit: number; credit: number; description: string; reference: string | null }> = {}) => ({
  date: '2026-11-20',
  debit: D(over.debit ?? 0),
  credit: D(over.credit ?? 100),
  description: over.description ?? 'NEFT FROM X',
  reference: over.reference === undefined ? 'R1' : over.reference,
  ...(over.date ? { date: over.date } : {}),
});

describe('directionOf', () => {
  it('reads a statement credit as money in and a debit as money out', () => {
    expect(directionOf({ debit: 0, credit: 250 }, 'STATEMENT')).toEqual({ direction: 'IN', amount: D(250) });
    expect(directionOf({ debit: 90, credit: 0 }, 'STATEMENT')).toEqual({ direction: 'OUT', amount: D(90) });
  });

  it('reads a ledger debit on the bank account as money in', () => {
    expect(directionOf({ debit: 250, credit: 0 }, 'LEDGER').direction).toBe('IN');
    expect(directionOf({ debit: 0, credit: 90 }, 'LEDGER')).toEqual({ direction: 'OUT', amount: D(90) });
  });
});

describe('bankSideTotal', () => {
  it('adds debits and subtracts credits', () => {
    expect(bankSideTotal([{ debit: 100, credit: 0 }, { debit: 0, credit: 30 }, { debit: '5.50', credit: 0 }]).toFixed(2)).toBe('75.50');
  });
});

describe('clearingFee', () => {
  it('is the cleared amount less the bank amount', () => {
    expect(clearingFee(92300, 91610).toFixed(2)).toBe('690.00');
    expect(clearingFee(500, 500).toFixed(2)).toBe('0.00');
  });

  it('refuses a bank amount above the cleared amount', () => {
    expect(codeOf((() => { try { clearingFee(100, 101); } catch (e) { return e; } })()).code).toBe('MATCH_AMOUNT_MISMATCH');
  });

  it('refuses a difference above 5 percent and accepts exactly 5 percent', () => {
    expect(codeOf((() => { try { clearingFee(1000, 949); } catch (e) { return e; } })()).code).toBe('FEE_TOO_HIGH');
    expect(clearingFee(1000, 950).toFixed(2)).toBe('50.00');
    expect(withinFeeLimit(1000, 949)).toBe(false);
    expect(withinFeeLimit(1000, 950)).toBe(true);
    expect(withinFeeLimit(1000, 1001)).toBe(false);
  });
});

describe('clearingHint', () => {
  it('points card narrations at card clearing and UPI narrations at UPI clearing', () => {
    expect(clearingHint('POS SETTLEMENT HDFC EDC 0042')).toEqual(['CARD_CLEARING']);
    expect(clearingHint('Razorpay settlement')).toEqual(['CARD_CLEARING']);
    expect(clearingHint('UPI/PhonePe payout')).toEqual(['UPI_CLEARING']);
  });

  it('lists both when the text mixes them and none when there is no hint', () => {
    expect(clearingHint('UPI and card settlement')).toEqual(['CARD_CLEARING', 'UPI_CLEARING']);
    expect(clearingHint('NEFT FROM HOTEL GRAND')).toEqual([]);
    expect(clearingHint(null)).toEqual([]);
  });
});

describe('lineHash / hashRows', () => {
  it('is stable and ignores case and padding of the text', () => {
    expect(lineHash(row())).toBe(lineHash(row({ description: ' neft from x ', reference: 'r1' })));
    expect(lineHash(row())).toMatch(/^[0-9a-f]{64}$/);
  });

  it('differs by date, amount, description and reference', () => {
    const base = lineHash(row());
    expect(lineHash(row({ date: '2026-11-21' }))).not.toBe(base);
    expect(lineHash(row({ credit: 101 }))).not.toBe(base);
    expect(lineHash(row({ description: 'other' }))).not.toBe(base);
    expect(lineHash(row({ reference: null }))).not.toBe(base);
  });

  it('keeps two identical lines of one file apart, and repeats the same hashes on a re-import', () => {
    const first = hashRows([row(), row(), row({ credit: 5 })]);
    expect(new Set(first.map((r) => r.hash)).size).toBe(3);
    expect(first[0].hash).toBe(lineHash(row()));

    const again = hashRows([row(), row(), row({ credit: 5 })]);
    expect(again.map((r) => r.hash)).toEqual(first.map((r) => r.hash));
  });
});

describe('shiftDate', () => {
  it('moves a date by whole days across a month end', () => {
    expect(shiftDate('2026-11-30', 2).toISOString().slice(0, 10)).toBe('2026-12-02');
    expect(shiftDate(new Date('2026-11-01T00:00:00Z'), -1).toISOString().slice(0, 10)).toBe('2026-10-31');
  });
});
