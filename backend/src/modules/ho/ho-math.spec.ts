import { Prisma } from '@prisma/client';
import {
  buildMetrics, dayStatusOf, hourSeries, labourCostFrom, labourPercent, mergeTopProducts, metricsView, parseIdList, perCover, splitItems, sumMetrics, trimQty,
} from './ho-math';

const D = (v: number | string) => new Prisma.Decimal(v);
const zeroSplit = { food: D(0), liquor: D(0), beverage: D(0), other: D(0) };
const base = (over: Partial<Parameters<typeof buildMetrics>[0]> = {}) =>
  buildMetrics({
    orders: { gross: D(1000), discounts: D(100), serviceCharge: D(50), tax: D(45), orders: 10, covers: 30 },
    voids: { count: 1, amount: D(120) },
    split: zeroSplit,
    labourCost: null,
    prevNetSales: D(0),
    ...over,
  });

describe('buildMetrics / metricsView', () => {
  it('net sales = gross - discounts (before tax, without service charge)', () => {
    const m = base();
    expect(m.netSales.toFixed(2)).toBe('900.00');
    expect(metricsView(m)).toMatchObject({ netSales: '900.00', grossSales: '1000.00', discounts: '100.00', tax: '45.00', serviceCharge: '50.00', perCover: '30.00', changePercent: null, labourPercent: null });
  });

  it('change vs previous period has 1 dp and is null when the previous period had no sales', () => {
    expect(metricsView(base({ prevNetSales: D(800) })).changePercent).toBe('12.5');
    expect(metricsView(base({ prevNetSales: D(1000) })).changePercent).toBe('-10.0');
    expect(metricsView(base({ prevNetSales: D(0) })).changePercent).toBeNull();
  });

  it('per cover is 0.00 without covers; labour percent needs cost and sales', () => {
    expect(perCover(D(100), 0).toFixed(2)).toBe('0.00');
    expect(labourPercent(D(90), D(900))?.toFixed(1)).toBe('10.0');
    expect(labourPercent(null, D(900))).toBeNull();
    expect(labourPercent(D(90), D(0))).toBeNull();
  });
});

describe('sumMetrics', () => {
  it('sums counts and money; labour cost only over outlets that have one', () => {
    const a = base({ labourCost: D(100), prevNetSales: D(500) });
    const b = base({ labourCost: null, prevNetSales: D(300) });
    const t = sumMetrics([a, b]);
    expect(t.netSales.toFixed(2)).toBe('1800.00');
    expect(t.orders).toBe(20);
    expect(t.covers).toBe(60);
    expect(t.voidCount).toBe(2);
    expect(t.labourCost?.toFixed(2)).toBe('100.00');
    expect(t.prevNetSales.toFixed(2)).toBe('800.00');
    expect(sumMetrics([b]).labourCost).toBeNull();
  });

  it('is all zero for no outlets', () => {
    const t = sumMetrics([]);
    expect(t.netSales.toFixed(2)).toBe('0.00');
    expect(t.orders).toBe(0);
  });
});

describe('splitItems', () => {
  it('liquor by tax class, otherwise food (KOT) / beverage (BOT) by category, else other', () => {
    const r = splitItems(
      [
        { productId: 'a', taxClassId: 'liq', gross: D(500), discount: D(0) },
        { productId: 'b', taxClassId: 'gst', gross: D(300), discount: D(50) },
        { productId: 'c', taxClassId: 'gst', gross: D(200), discount: D(0) },
        { productId: 'd', taxClassId: null, gross: D(70), discount: D(0) },
        { productId: null, taxClassId: null, gross: D(30), discount: D(0) },
      ],
      new Set(['liq']),
      new Map([['b', 'KOT' as const], ['c', 'BOT' as const], ['d', null]]),
    );
    expect(r.liquor.toFixed(2)).toBe('500.00');
    expect(r.food.toFixed(2)).toBe('250.00');
    expect(r.beverage.toFixed(2)).toBe('200.00');
    expect(r.other.toFixed(2)).toBe('100.00');
  });
});

describe('labourCostFrom', () => {
  const ev = (type: any, at: string, staffId = 's1') => ({ staffId, type, at: new Date(at), voidedAt: null });

  it('worked time (breaks deducted) x hourly cost, only for costed staff', () => {
    const cost = labourCostFrom(
      [
        ev('CLOCK_IN', '2026-11-20T04:00:00Z'),
        ev('BREAK_START', '2026-11-20T08:00:00Z'),
        ev('BREAK_END', '2026-11-20T08:30:00Z'),
        ev('CLOCK_OUT', '2026-11-20T12:00:00Z'),
        ev('CLOCK_IN', '2026-11-20T04:00:00Z', 's2'),
        ev('CLOCK_OUT', '2026-11-20T12:00:00Z', 's2'),
      ],
      new Map([['s1', D(100)]]),
      new Date('2026-11-21T00:00:00Z'),
    );
    expect(cost?.toFixed(2)).toBe('750.00'); // 7.5 h x 100
  });

  it('is null without costed staff or attendance', () => {
    expect(labourCostFrom([], new Map([['s1', D(100)]]))).toBeNull();
    expect(labourCostFrom([ev('CLOCK_IN', '2026-11-20T04:00:00Z')], new Map())).toBeNull();
    expect(labourCostFrom([ev('CLOCK_IN', '2026-11-20T04:00:00Z', 'other')], new Map([['s1', D(100)]]))).toBeNull();
  });
});

describe('hourSeries / mergeTopProducts / helpers', () => {
  it('fills 24 hours', () => {
    const v = hourSeries([{ hour: 5, net: D(10) }, { hour: 5, net: D(2.5) }, { hour: 23, net: D(1) }, { hour: 30, net: D(9) }]);
    expect(v).toHaveLength(24);
    expect(v[5]).toBe('12.50');
    expect(v[23]).toBe('1.00');
    expect(v[0]).toBe('0.00');
  });

  it('merges products by quantity, then revenue, then name', () => {
    const r = mergeTopProducts(
      [
        { outletId: 'o1', rows: [{ productId: 'a', name: 'A', qty: 5, revenue: D(50) }, { productId: 'b', name: 'B', qty: 5, revenue: D(80) }] },
        { outletId: 'o2', rows: [{ productId: 'a', name: 'A', qty: 1, revenue: D(10) }, { productId: 'c', name: 'C', qty: 9, revenue: D(9) }] },
      ],
      3,
    );
    expect(r.map((x) => x.productId)).toEqual(['c', 'a', 'b']); // 9, then 6, then 5
    expect(r[1].byOutlet).toHaveLength(2);
    expect(mergeTopProducts([], 5)).toEqual([]);
    expect(mergeTopProducts([{ outletId: 'o1', rows: [{ productId: 'a', name: 'A', qty: 1, revenue: D(1) }] }], 0)).toEqual([]);
  });

  it('day status, id lists, quantities', () => {
    expect(dayStatusOf({ locked: true, hasClose: true, orderCount: 0 })).toBe('LOCKED');
    expect(dayStatusOf({ locked: false, hasClose: true, orderCount: 0 })).toBe('OPEN');
    expect(dayStatusOf({ locked: false, hasClose: false, orderCount: 2 })).toBe('OPEN');
    expect(dayStatusOf({ locked: false, hasClose: false, orderCount: 0 })).toBe('NOT_STARTED');
    expect(parseIdList(' a, b,,c ')).toEqual(['a', 'b', 'c']);
    expect(parseIdList(undefined)).toEqual([]);
    expect(trimQty(D('6.000'))).toBe('6');
    expect(trimQty(D('2.5'))).toBe('2.5');
  });
});
