import { Prisma } from '@prisma/client';
import { addDays, billOutstanding, billStatusFor, daysBetween, docNumber, scaleBase } from './payables-math';

const D = (v: number | string) => new Prisma.Decimal(v);
const d = (iso: string) => new Date(`${iso}T00:00:00.000Z`);

describe('billOutstanding / billStatusFor', () => {
  it('is total less debit notes less paid, never negative', () => {
    expect(billOutstanding({ total: D(13924), debitNotes: D(590), paid: D(10000) }).toFixed(2)).toBe('3334.00');
    expect(billOutstanding({ total: D(100), debitNotes: D(0), paid: D(150) }).toFixed(2)).toBe('0.00');
  });
  it('derives the status from the amounts', () => {
    expect(billStatusFor({ total: D(100), debitNotes: D(0), paid: D(0) })).toBe('OPEN');
    expect(billStatusFor({ total: D(100), debitNotes: D(0), paid: D(40) })).toBe('PARTLY_PAID');
    expect(billStatusFor({ total: D(100), debitNotes: D(0), paid: D(100) })).toBe('PAID');
    expect(billStatusFor({ total: D(100), debitNotes: D(100), paid: D(0) })).toBe('PAID');
  });
});

describe('dates and numbers', () => {
  it('adds days and counts days between UTC dates', () => {
    expect(addDays(d('2026-12-20'), 15).toISOString().slice(0, 10)).toBe('2027-01-04');
    expect(daysBetween(d('2026-11-20'), d('2026-12-05'))).toBe(15);
    expect(daysBetween(d('2026-12-05'), d('2026-11-20'))).toBe(-15);
  });
  it('pads document numbers', () => {
    expect(docNumber('BILL', 42)).toBe('BILL-0042');
    expect(docNumber('VP', 12345)).toBe('VP-12345');
  });
});

describe('scaleBase', () => {
  it('gives one line the whole amount', () => {
    expect(scaleBase([{ accountId: 'a', amount: D(100) }], 250).map((l) => l.amount.toFixed(2))).toEqual(['250.00']);
  });
  it('scales several lines in proportion and the sum is exact (remainder to the largest)', () => {
    const out = scaleBase([{ accountId: 'a', amount: D(1) }, { accountId: 'b', amount: D(1) }, { accountId: 'c', amount: D(1) }], 100);
    expect(out.reduce((s, l) => s.plus(l.amount), D(0)).toFixed(2)).toBe('100.00');
    expect(out.map((l) => l.amount.toFixed(2))).toEqual(['33.34', '33.33', '33.33']);
  });
  it('returns nothing without lines or for a zero amount', () => {
    expect(scaleBase([], 100)).toEqual([]);
    expect(scaleBase([{ accountId: 'a', amount: D(5) }], 0)).toEqual([]);
  });
  it('falls back to the first account when the old lines add up to zero', () => {
    const out = scaleBase([{ accountId: 'a', amount: D(0) }, { accountId: 'b', amount: D(0) }], 40);
    expect(out.map((l) => [l.accountId, l.amount.toFixed(2)])).toEqual([['a', '40.00']]);
  });
});
