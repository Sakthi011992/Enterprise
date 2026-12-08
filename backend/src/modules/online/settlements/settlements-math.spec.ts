import { Prisma } from '@prisma/client';
import { assertBalanced } from '../../accounting/accounting-math';
import { computeSettlement, dayCount, overlapDays, settlementLines } from './settlements-math';

const D = (v: number | string) => new Prisma.Decimal(v);

const exit = { commission: D('263.00'), commissionGst: D('47.34'), tds: D('12.00'), otherDeductions: D(0), adjustments: D(0), payout: D('872.66') };

describe('computeSettlement', () => {
  it('exit test: 1 completed order of 1,195, entered 263 / 47.34 / 12 / 872.66 gives a difference of 0.00', () => {
    const c = computeSettlement([{ total: D('1195.00') }], exit);
    expect(c.ordersCount).toBe(1);
    expect(c.expected.toFixed(2)).toBe('1195.00');
    expect(c.difference.toFixed(2)).toBe('0.00');
  });

  it('a payout short by 10 is a difference of -10; a payout over by 5 is +5', () => {
    expect(computeSettlement([{ total: D(1195) }], { ...exit, payout: D('862.66') }).difference.toFixed(2)).toBe('-10.00');
    expect(computeSettlement([{ total: D(1195) }], { ...exit, payout: D('877.66') }).difference.toFixed(2)).toBe('5.00');
  });

  it('adds the adjustments to what is expected', () => {
    const c = computeSettlement([{ total: D(1195) }], { ...exit, adjustments: D(20), payout: D('892.66') });
    expect(c.difference.toFixed(2)).toBe('0.00');
  });
});

describe('settlementLines', () => {
  const lines = (over: Partial<typeof exit> & { expected?: Prisma.Decimal; difference?: Prisma.Decimal } = {}) =>
    settlementLines({ expected: D('1195.00'), difference: D(0), ...exit, ...over }).map((x) => ({
      ...x,
      debit: x.debit === undefined || x.debit === null ? undefined : new Prisma.Decimal(x.debit),
      credit: x.credit === undefined || x.credit === null ? undefined : new Prisma.Decimal(x.credit),
    }));
  const sum = (l: ReturnType<typeof lines>, side: 'debit' | 'credit') => l.reduce((a, x) => a.add((x[side] as Prisma.Decimal | undefined) ?? 0), D(0));

  it('exit test journal: Dr Bank 872.66, commission 263, GST input 23.67 + 23.67, TDS 12 / Cr Aggregator receivable 1,195', () => {
    const l = lines();
    expect(l.map((x) => [x.accountKey, (x.debit ?? x.credit)!.toFixed(2), x.debit ? 'Dr' : 'Cr'])).toEqual([
      ['BANK', '872.66', 'Dr'],
      ['EXP_AGGREGATOR_COMMISSION', '263.00', 'Dr'],
      ['GST_INPUT_CGST', '23.67', 'Dr'],
      ['GST_INPUT_SGST', '23.67', 'Dr'],
      ['TDS_RECEIVABLE', '12.00', 'Dr'],
      ['AGGREGATOR_RECEIVABLE', '1195.00', 'Cr'],
    ]);
    expect(sum(l, 'debit').toFixed(2)).toBe('1195.00');
    expect(() => assertBalanced(l)).not.toThrow();
  });

  it('an odd paisa of the commission GST goes to SGST', () => {
    const l = lines({ commissionGst: D('47.35'), payout: D('872.65') });
    expect(l.find((x) => x.accountKey === 'GST_INPUT_CGST')!.debit!.toFixed(2)).toBe('23.67');
    expect(l.find((x) => x.accountKey === 'GST_INPUT_SGST')!.debit!.toFixed(2)).toBe('23.68');
    expect(() => assertBalanced(l)).not.toThrow();
  });

  it('other deductions are debited, positive adjustments credited to the same account', () => {
    const l = lines({ otherDeductions: D('30.00'), adjustments: D('20.00'), payout: D('862.66') });
    expect(l.filter((x) => x.accountKey === 'EXP_AGGREGATOR_OTHER').map((x) => [x.debit?.toFixed(2), x.credit?.toFixed(2)])).toEqual([
      ['30.00', undefined],
      [undefined, '20.00'],
    ]);
    expect(() => assertBalanced(l)).not.toThrow();
  });

  it('a negative adjustment is a further debit', () => {
    const l = lines({ adjustments: D('-15.00'), payout: D('857.66') });
    expect(l.filter((x) => x.accountKey === 'EXP_AGGREGATOR_OTHER').map((x) => x.debit?.toFixed(2))).toEqual(['15.00']);
    expect(() => assertBalanced(l)).not.toThrow();
  });

  it('a positive difference (more arrived) is credited to Suspense, a negative one debited, and both balance', () => {
    const more = lines({ payout: D('877.66'), difference: D('5.00') });
    const s1 = more.find((x) => x.accountKey === 'SUSPENSE')!;
    expect([s1.credit!.toFixed(2), s1.memo]).toEqual(['5.00', 'Settlement difference']);
    expect(() => assertBalanced(more)).not.toThrow();

    const less = lines({ payout: D('862.66'), difference: D('-10.00') });
    const s2 = less.find((x) => x.accountKey === 'SUSPENSE')!;
    expect([s2.debit!.toFixed(2), s2.memo]).toEqual(['10.00', 'Settlement difference']);
    expect(() => assertBalanced(less)).not.toThrow();
  });

  it('no Suspense line when the difference is 0', () => {
    expect(lines().some((x) => x.accountKey === 'SUSPENSE')).toBe(false);
  });
});

describe('date helpers', () => {
  it('counts days inclusively and finds the shared days of two ranges', () => {
    expect(dayCount('2026-12-01', '2026-12-07')).toBe(7);
    expect(overlapDays('2026-12-01', '2026-12-07', '2026-12-05', '2026-12-20')).toBe(3);
    expect(overlapDays('2026-12-01', '2026-12-07', '2026-12-08', '2026-12-20')).toBe(0);
    expect(overlapDays('2026-12-01', '2026-12-31', '2026-12-10', '2026-12-12')).toBe(3);
  });
});
