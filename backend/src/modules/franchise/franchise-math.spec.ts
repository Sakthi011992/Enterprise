import { Prisma } from '@prisma/client';
import {
  accountRows, closedSales, netOfTotals, openItems, periodFor, receiptAccountKey, receiptLines, receiptMirrorLines, royaltyLines, royaltyMirrorLines, statementFigures,
} from './franchise-math';

const D = (v: number | string) => new Prisma.Decimal(v);
const sum = (lines: { debit?: unknown; credit?: unknown }[], side: 'debit' | 'credit') =>
  lines.reduce((a, l) => a.plus(D(String(l[side] ?? 0))), D(0)).toFixed(2);

describe('netOfTotals / closedSales', () => {
  it('net sales of a closed day = gross - discounts, tolerating bad JSON', () => {
    expect(netOfTotals({ gross: '42000.00', discounts: '1000.00' }).toFixed(2)).toBe('41000.00');
    expect(netOfTotals({ gross: 500 }).toFixed(2)).toBe('500.00');
    expect(netOfTotals(null).toFixed(2)).toBe('0.00');
  });

  it('sums locked days and lists the missing dates', () => {
    const closes = [
      { businessDate: new Date('2026-11-01T00:00:00Z'), totals: { gross: '100', discounts: '10' } },
      { businessDate: new Date('2026-11-03T00:00:00Z'), totals: { gross: '50', discounts: '0' } },
      { businessDate: new Date('2026-11-09T00:00:00Z'), totals: { gross: '999', discounts: '0' } }, // outside the period
    ];
    const r = closedSales(closes, '2026-11-01', '2026-11-04');
    expect(r.netSales.toFixed(2)).toBe('140.00');
    expect(r.unlockedDays).toEqual(['2026-11-02', '2026-11-04']);
  });
});

describe('periodFor', () => {
  it('starts at the agreement when it is inside the month, none when after it', () => {
    expect(periodFor({ from: '2026-11-01', to: '2026-11-30' }, '2026-11-01')).toEqual({ from: '2026-11-01', to: '2026-11-30' });
    expect(periodFor({ from: '2026-11-01', to: '2026-11-30' }, '2026-11-12')).toEqual({ from: '2026-11-12', to: '2026-11-30' });
    expect(periodFor({ from: '2026-11-01', to: '2026-11-30' }, '2026-01-01')).toEqual({ from: '2026-11-01', to: '2026-11-30' });
    expect(periodFor({ from: '2026-11-01', to: '2026-11-30' }, '2026-12-01')).toBeNull();
  });
});

describe('journal lines', () => {
  const r = statementFigures(D(1240000), { royaltyPercent: D(6), marketingFeePercent: D(2) }, D(18), '33', '33');
  const figs = { royalty: r.royalty, marketing: r.marketing, cgst: r.cgst, sgst: r.sgst, igst: r.igst, total: r.total };

  it('statement figures: 74,400 + 24,800, GST 8,928 x 2, total 1,17,056', () => {
    expect([r.royalty, r.marketing, r.cgst, r.sgst, r.igst, r.total].map((v) => v.toFixed(2))).toEqual(['74400.00', '24800.00', '8928.00', '8928.00', '0.00', '117056.00']);
  });

  it('both entries balance', () => {
    const head = royaltyLines(figs);
    expect(sum(head, 'debit')).toBe('117056.00');
    expect(sum(head, 'credit')).toBe('117056.00');
    const mirror = royaltyMirrorLines(figs);
    expect(sum(mirror, 'debit')).toBe('117056.00');
    expect(sum(mirror, 'credit')).toBe('117056.00');
    expect(String(mirror.find((l) => l.accountKey === 'EXP_ROYALTY')?.debit)).toBe('99200');
  });

  it('leaves out zero lines (IGST on an intra-state bill, marketing at 0 %)', () => {
    const noMkt = { ...figs, marketing: D(0), igst: D(0) };
    expect(royaltyLines(noMkt).map((l) => l.accountKey)).not.toContain('MARKETING_FEE_INCOME');
    expect(royaltyLines(noMkt).map((l) => l.accountKey)).not.toContain('GST_OUTPUT_IGST');
  });

  it('receipts: UPI settles to the bank, cash to cash', () => {
    expect(receiptAccountKey('UPI')).toBe('BANK');
    expect(receiptAccountKey('BANK')).toBe('BANK');
    expect(receiptAccountKey('CASH')).toBe('CASH');
    const ten = D(10);
    expect(receiptLines('CASH', ten)).toEqual([{ accountKey: 'CASH', debit: ten }, { accountKey: 'FRANCHISE_RECEIVABLE', credit: ten }]);
    expect(receiptMirrorLines('UPI', ten)).toEqual([{ accountKey: 'FRANCHISOR_PAYABLE', debit: ten }, { accountKey: 'BANK', credit: ten }]);
  });
});

describe('accountRows / openItems', () => {
  it('orders by date, then invoices, statements, receipts; running balance = owed', () => {
    const r = accountRows([
      { id: 'r', date: '2026-12-10', kind: 'RECEIPT', number: 'UTR1', amount: D(117056) },
      { id: 's', date: '2026-12-02', kind: 'STATEMENT', number: 'FRS-0001', amount: D(117056) },
      { id: 'i', date: '2026-12-02', kind: 'SUPPLY', number: 'SUP-0001', amount: D(4158) },
    ]);
    expect(r.rows.map((x) => [x.kind, x.balance])).toEqual([['SUPPLY', '4158.00'], ['STATEMENT', '121214.00'], ['RECEIPT', '4158.00']]);
    expect(r.balance).toBe('4158.00');
    expect(accountRows([]).balance).toBe('0.00');
  });

  it('open items are those with something still due', () => {
    const items = openItems([
      { id: 'a', kind: 'SUPPLY', number: 'SUP-1', date: '2026-11-20', total: D(100), paid: D(40) },
      { id: 'b', kind: 'STATEMENT', number: 'FRS-1', date: '2026-12-01', total: D(100), paid: D(100) },
    ]);
    expect(items).toEqual([{ id: 'a', kind: 'SUPPLY', number: 'SUP-1', date: '2026-11-20', total: '100.00', paid: '40.00', due: '60.00' }]);
  });
});
