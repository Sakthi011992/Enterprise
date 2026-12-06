import { Prisma } from '@prisma/client';
import {
  adjustPrice,
  changePercent,
  consolidate,
  effectivePrice,
  gstSplit,
  isCompanyBook,
  monthRange,
  previousPeriod,
  productionCost,
  royalty,
  shortage,
  suggestFromPar,
  supplyLine,
} from './multi-outlet-math';

const D = (v: number | string) => new Prisma.Decimal(v);

describe('effectivePrice', () => {
  it('uses the override when there is one', () => {
    expect(effectivePrice(D(350), D('385.00')).toFixed(2)).toBe('385.00');
  });
  it('keeps a zero override (a free item is still an override)', () => {
    expect(effectivePrice(D(350), D(0)).toFixed(2)).toBe('0.00');
  });
  it('falls back to the base price on null', () => {
    expect(effectivePrice(D(350), null).toFixed(2)).toBe('350.00');
  });
});

describe('adjustPrice', () => {
  it('Classic Mojito 350 + 10 % rounded to 5 is 385', () => {
    expect(adjustPrice(D(350), D(10), 'NEAREST_5').toFixed(2)).toBe('385.00');
  });
  it('rounds half up to the step', () => {
    expect(adjustPrice(D(345), D(10), 'NEAREST_5').toFixed(2)).toBe('380.00'); // 379.5 -> 380
    expect(adjustPrice(D(100), D('2.4'), 'NEAREST_5').toFixed(2)).toBe('100.00'); // 102.4
    expect(adjustPrice(D(100), D('2.5'), 'NEAREST_5').toFixed(2)).toBe('105.00'); // 102.5 is the midpoint
    expect(adjustPrice(D(199), D(5), 'NEAREST_1').toFixed(2)).toBe('209.00'); // 208.95
    expect(adjustPrice(D(120), D(10), 'NEAREST_10').toFixed(2)).toBe('130.00'); // 132
    expect(adjustPrice(D(125), D(10), 'NEAREST_10').toFixed(2)).toBe('140.00'); // 137.5
  });
  it('NONE keeps 2 dp, half up', () => {
    expect(adjustPrice(D('99.99'), D(10), 'NONE').toFixed(2)).toBe('109.99'); // 109.989
    expect(adjustPrice(D(1), D('0.5'), 'NONE').toFixed(2)).toBe('1.01'); // 1.005
  });
  it('lowers a price with a negative percent', () => {
    expect(adjustPrice(D(200), D(-10), 'NEAREST_5').toFixed(2)).toBe('180.00');
  });
  it('never goes below 0', () => {
    expect(adjustPrice(D(100), D(-150), 'NONE').toFixed(2)).toBe('0.00');
    expect(adjustPrice(D(100), D(-100), 'NEAREST_5').toFixed(2)).toBe('0.00');
    expect(adjustPrice(D(0), D(10), 'NEAREST_5').toFixed(2)).toBe('0.00');
  });
});

describe('gstSplit', () => {
  it('splits into CGST and SGST in the same state', () => {
    const r = gstSplit(D(3960), D(5), '33', '33');
    expect([r.cgst, r.sgst, r.igst].map((x) => x.toFixed(2))).toEqual(['99.00', '99.00', '0.00']);
  });
  it('treats a missing destination state as the same state', () => {
    const r = gstSplit(D(3960), D(5), '33', null);
    expect([r.cgst, r.sgst, r.igst].map((x) => x.toFixed(2))).toEqual(['99.00', '99.00', '0.00']);
  });
  it('ignores stray spaces around state codes', () => {
    const r = gstSplit(D(100), D(18), '33', ' 33 ');
    expect(r.igst.toFixed(2)).toBe('0.00');
    expect(r.cgst.toFixed(2)).toBe('9.00');
  });
  it('gives the odd paisa to SGST', () => {
    // 5 % of 1.01 = 0.0505 -> 0.05 (half-up), halves 0.02 + 0.03
    const r = gstSplit(D('1.01'), D(5), '33', '33');
    expect(r.cgst.toFixed(2)).toBe('0.02');
    expect(r.sgst.toFixed(2)).toBe('0.03');
    expect(r.cgst.add(r.sgst).toFixed(2)).toBe('0.05');
  });
  it('rounds the tax half-up before splitting', () => {
    // 18 % of 0.25 = 0.045 -> 0.05
    const r = gstSplit(D('0.25'), D(18), '33', '33');
    expect(r.cgst.add(r.sgst).toFixed(2)).toBe('0.05');
  });
  it('charges IGST to another state', () => {
    const r = gstSplit(D(3960), D(5), '33', '29');
    expect([r.cgst, r.sgst, r.igst].map((x) => x.toFixed(2))).toEqual(['0.00', '0.00', '198.00']);
  });
  it('zero rate gives zero tax', () => {
    const r = gstSplit(D(500), D(0), '33', '33');
    expect(r.cgst.add(r.sgst).add(r.igst).toFixed(2)).toBe('0.00');
  });
});

describe('supplyLine', () => {
  it('20 kg gravy base at 180 + 10 % markup = 3,960, GST 5 % = 99 + 99, total 4,158', () => {
    const r = supplyLine(D(20), D(180), D(10), D(5), '33', '33');
    expect(r.cost.toFixed(2)).toBe('3600.00');
    expect(r.unitPrice.toFixed(6)).toBe('198.000000');
    expect(r.price.toFixed(2)).toBe('3960.00');
    expect(r.cgst.toFixed(2)).toBe('99.00');
    expect(r.sgst.toFixed(2)).toBe('99.00');
    expect(r.igst.toFixed(2)).toBe('0.00');
    expect(r.total.toFixed(2)).toBe('4158.00');
  });
  it('bills IGST to another state', () => {
    const r = supplyLine(D(20), D(180), D(10), D(5), '33', '29');
    expect(r.igst.toFixed(2)).toBe('198.00');
    expect(r.cgst.toFixed(2)).toBe('0.00');
    expect(r.total.toFixed(2)).toBe('4158.00');
  });
  it('rounds the unit price to 6 dp and the line to 2 dp', () => {
    // 3.333333 x 1.15 = 3.83333295 -> 3.833333; 7 x 3.833333 = 26.833331 -> 26.83
    const r = supplyLine(D(7), D('3.333333'), D(15), D(5), '33', '33');
    expect(r.unitPrice.toFixed(6)).toBe('3.833333');
    expect(r.cost.toFixed(2)).toBe('23.33');
    expect(r.price.toFixed(2)).toBe('26.83');
  });
  it('zero markup bills at cost', () => {
    const r = supplyLine(D('2.5'), D(40), D(0), D(5), '33', null);
    expect(r.price.toFixed(2)).toBe('100.00');
    expect(r.cost.toFixed(2)).toBe('100.00');
    expect(r.total.toFixed(2)).toBe('105.00');
  });
});

describe('shortage', () => {
  it('reports what is missing (40 pc sent, 38 received)', () => {
    const r = shortage(D(40), D(38));
    expect(r.short.toFixed(3)).toBe('2.000');
    expect(r.excess.toFixed(3)).toBe('0.000');
  });
  it('reports nothing when everything arrived', () => {
    const r = shortage(D(6), D(6));
    expect(r.short.toFixed(3)).toBe('0.000');
    expect(r.excess.toFixed(3)).toBe('0.000');
  });
  it('reports the excess when more arrived than was sent', () => {
    const r = shortage(D(6), D('6.5'));
    expect(r.short.toFixed(3)).toBe('0.000');
    expect(r.excess.toFixed(3)).toBe('0.500');
  });
});

describe('royalty', () => {
  it('Nov: 12,40,000 at 6 % + 2 % = 74,400 + 24,800, GST 18 % = 8,928 + 8,928, total 1,17,056', () => {
    const r = royalty(D(1240000), D(6), D(2), D(18), '33', '33');
    expect(r.royalty.toFixed(2)).toBe('74400.00');
    expect(r.marketing.toFixed(2)).toBe('24800.00');
    expect(r.base.toFixed(2)).toBe('99200.00');
    expect(r.cgst.toFixed(2)).toBe('8928.00');
    expect(r.sgst.toFixed(2)).toBe('8928.00');
    expect(r.igst.toFixed(2)).toBe('0.00');
    expect(r.total.toFixed(2)).toBe('117056.00');
  });
  it('inter-state: IGST 17,856 and the same total', () => {
    const r = royalty(D(1240000), D(6), D(2), D(18), '33', '29');
    expect(r.cgst.toFixed(2)).toBe('0.00');
    expect(r.sgst.toFixed(2)).toBe('0.00');
    expect(r.igst.toFixed(2)).toBe('17856.00');
    expect(r.total.toFixed(2)).toBe('117056.00');
  });
  it('rounds each fee half-up and treats a null state as intra-state', () => {
    // 1,234.55 x 6 % = 74.073 -> 74.07; x 2 % = 24.691 -> 24.69; base 98.76; GST 17.7768 -> 17.78 = 8.89 + 8.89
    const r = royalty(D('1234.55'), D(6), D(2), D(18), '33', null);
    expect(r.royalty.toFixed(2)).toBe('74.07');
    expect(r.marketing.toFixed(2)).toBe('24.69');
    expect(r.base.toFixed(2)).toBe('98.76');
    expect(r.cgst.toFixed(2)).toBe('8.89');
    expect(r.sgst.toFixed(2)).toBe('8.89');
    expect(r.total.toFixed(2)).toBe('116.54');
  });
  it('no sales gives zeros', () => {
    const r = royalty(D(0), D(6), D(2), D(18), '33', '33');
    expect(r.total.toFixed(2)).toBe('0.00');
  });
});

describe('monthRange', () => {
  it('covers a 30-day month', () => {
    expect(monthRange('2026-11')).toEqual({ from: '2026-11-01', to: '2026-11-30' });
  });
  it('covers a 31-day month and December', () => {
    expect(monthRange('2026-01')).toEqual({ from: '2026-01-01', to: '2026-01-31' });
    expect(monthRange('2026-12')).toEqual({ from: '2026-12-01', to: '2026-12-31' });
  });
  it('knows leap years', () => {
    expect(monthRange('2028-02').to).toBe('2028-02-29');
    expect(monthRange('2026-02').to).toBe('2026-02-28');
  });
  it.each(['2026-13', '2026-00', '2026-1', '26-11', 'nov', '', '2026-11-01'])('rejects %p', (m) => {
    expect(() => monthRange(m)).toThrow();
  });
});

describe('previousPeriod', () => {
  it('a single day is the day before', () => {
    expect(previousPeriod('2026-12-06', '2026-12-06')).toEqual({ from: '2026-12-05', to: '2026-12-05' });
  });
  it('a week is the week before', () => {
    expect(previousPeriod('2026-12-07', '2026-12-13')).toEqual({ from: '2026-11-30', to: '2026-12-06' });
  });
  it('a month is the same number of days before, not the previous calendar month', () => {
    expect(previousPeriod('2026-11-01', '2026-11-30')).toEqual({ from: '2026-10-02', to: '2026-10-31' });
  });
  it('crosses a year end and a leap day', () => {
    expect(previousPeriod('2027-01-01', '2027-01-03')).toEqual({ from: '2026-12-29', to: '2026-12-31' });
    expect(previousPeriod('2028-03-01', '2028-03-02')).toEqual({ from: '2028-02-28', to: '2028-02-29' });
  });
  it('rejects bad input', () => {
    expect(() => previousPeriod('2026-12-10', '2026-12-01')).toThrow();
    expect(() => previousPeriod('12/01/2026', '2026-12-10')).toThrow();
    expect(() => previousPeriod('2026-12-01', '2026-13-45')).toThrow();
  });
});

describe('changePercent', () => {
  it('is null when there is nothing to compare to', () => {
    expect(changePercent(D(100), D(0))).toBeNull();
    expect(changePercent(D(0), D(0))).toBeNull();
  });
  it('rounds to 1 dp half-up', () => {
    expect(changePercent(D(110), D(100))!.toFixed(1)).toBe('10.0');
    expect(changePercent(D(1), D(3))!.toFixed(1)).toBe('-66.7');
    expect(changePercent(D(1005), D(1000))!.toFixed(1)).toBe('0.5');
    expect(changePercent(D(100.25), D(100))!.toFixed(1)).toBe('0.3'); // 0.25 -> 0.3
    expect(changePercent(D(75), D(100))!.toFixed(1)).toBe('-25.0');
  });
  it('is 100 when sales double and -100 when they vanish', () => {
    expect(changePercent(D(200), D(100))!.toFixed(1)).toBe('100.0');
    expect(changePercent(D(0), D(100))!.toFixed(1)).toBe('-100.0');
  });
});

describe('consolidate', () => {
  it('sums Decimals', () => {
    const rows = [
      { sales: D('100.50'), tax: D(5) },
      { sales: D('200.25'), tax: D('10.5') },
    ];
    const r = consolidate(rows, ['sales', 'tax']);
    expect((r.sales as Prisma.Decimal).toFixed(2)).toBe('300.75');
    expect((r.tax as Prisma.Decimal).toFixed(2)).toBe('15.50');
  });
  it('sums plain numbers as numbers', () => {
    const r = consolidate([{ orders: 3, covers: 10 }, { orders: 4, covers: 7 }], ['orders', 'covers']);
    expect(r).toEqual({ orders: 7, covers: 17 });
  });
  it('mixes numbers and Decimals as a Decimal', () => {
    const r = consolidate([{ n: 1 as number | Prisma.Decimal }, { n: D('2.5') }], ['n']);
    expect((r.n as Prisma.Decimal).toFixed(1)).toBe('3.5');
  });
  it('only sums the listed keys', () => {
    const r = consolidate([{ a: 1, b: 2 }, { a: 3, b: 4 }], ['a']);
    expect(r).toEqual({ a: 4 });
  });
  it('gives Decimal zeros for no rows', () => {
    const r = consolidate([] as { a: number }[], ['a']);
    expect((r.a as unknown as Prisma.Decimal).toFixed(2)).toBe('0.00');
  });
});

describe('productionCost', () => {
  it('costs the batch from its inputs', () => {
    // gravy base: 6 kg onion at 30 + 3 kg tomato at 40 + 1 kg masala at 600 = 180 + 120 + 600 = 900 for 10 kg
    const r = productionCost(
      [
        { qty: D(6), unitCost: D(30) },
        { qty: D(3), unitCost: D(40) },
        { qty: D(1), unitCost: D(600) },
      ],
      D(10),
    );
    expect(r.totalCost.toFixed(2)).toBe('900.00');
    expect(r.unitCost.toFixed(6)).toBe('90.000000');
  });
  it('keeps 6 dp on the unit cost and 2 dp on the total', () => {
    const r = productionCost([{ qty: D('1.5'), unitCost: D('33.333333') }], D(7));
    expect(r.totalCost.toFixed(2)).toBe('50.00'); // 49.9999995
    expect(r.unitCost.toFixed(6)).toBe('7.142857'); // 49.9999995 / 7 = 7.14285707
  });
  it('is free when nothing was used', () => {
    const r = productionCost([], D(10));
    expect(r.totalCost.toFixed(2)).toBe('0.00');
    expect(r.unitCost.toFixed(6)).toBe('0.000000');
  });
  it('has no unit cost for an empty output', () => {
    expect(productionCost([{ qty: D(1), unitCost: D(10) }], D(0)).unitCost.toFixed(6)).toBe('0.000000');
    expect(productionCost([{ qty: D(1), unitCost: D(10) }], D(-1)).unitCost.toFixed(6)).toBe('0.000000');
  });
});

describe('suggestFromPar', () => {
  it('asks for the gap to par', () => {
    expect(suggestFromPar(D(1), D(7)).toFixed(3)).toBe('6.000');
    expect(suggestFromPar(D('0.5'), D(5)).toFixed(3)).toBe('4.500');
  });
  it('asks for nothing at or above par', () => {
    expect(suggestFromPar(D(7), D(7)).toFixed(3)).toBe('0.000');
    expect(suggestFromPar(D(9), D(7)).toFixed(3)).toBe('0.000');
  });
  it('asks for nothing when there is no par', () => {
    expect(suggestFromPar(D(0), D(0)).toFixed(3)).toBe('0.000');
    expect(suggestFromPar(D(0), D(-1)).toFixed(3)).toBe('0.000');
  });
  it('covers negative on-hand', () => {
    expect(suggestFromPar(D(-2), D(5)).toFixed(3)).toBe('7.000');
  });
});

describe('isCompanyBook', () => {
  it('head office entries (no outlet) and company outlets are in the company book', () => {
    expect(isCompanyBook(null)).toBe(true);
    expect(isCompanyBook('COMPANY_OWNED')).toBe(true);
  });
  it('franchise outlets are not', () => {
    expect(isCompanyBook('FRANCHISE')).toBe(false);
  });
});
