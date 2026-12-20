import { bucketLabels, buildKpis, bucketSums, paymentMix, pctChange, topItems } from './overview';

const at = (h: number) => new Date(Date.UTC(2026, 11, 20, h));
const order = (h: number, net: number, grand: number, covers = 2) => ({ createdAt: at(h), net, grand, covers });

describe('dashboard overview maths', () => {
  it('pctChange rounds and is null with nothing to compare', () => {
    expect(pctChange(112, 100)).toBe(12);
    expect(pctChange(97, 100)).toBe(-3);
    expect(pctChange(50, 0)).toBeNull();
  });

  it('bucketSums drops facts outside the window', () => {
    const start = at(5);
    const of = (f: ReturnType<typeof order>) => Math.floor((f.createdAt.getTime() - start.getTime()) / 3_600_000);
    expect(bucketSums([order(5, 10, 11), order(6, 5, 6), order(4, 99, 99)], 3, of, (f) => f.net)).toEqual([10, 5, 0]);
  });

  it('KPIs: net sales, bills, average bill on grand total, guests, each with change', () => {
    const start = at(5);
    const of = (f: ReturnType<typeof order>) => Math.floor((f.createdAt.getTime() - start.getTime()) / 3_600_000);
    const k = buildKpis([order(5, 100, 118, 2), order(6, 200, 236, 4)], [order(5, 150, 177, 3)], 24, of);
    expect(k.netSales.value).toBe(300);
    expect(k.netSales.changePct).toBe(100);
    expect(k.bills.value).toBe(2);
    expect(k.avgBill.value).toBe(177);
    expect(k.avgBill.changePct).toBe(0);
    expect(k.guests.value).toBe(6);
    expect(k.netSales.spark.slice(0, 2)).toEqual([100, 200]);
  });

  it('top items by revenue with change against the earlier window', () => {
    const rows = topItems(
      [
        { name: 'Pint', quantity: 10, revenue: 2200 },
        { name: 'Biryani', quantity: 4, revenue: 1520 },
        { name: 'Pint', quantity: 2, revenue: 440 },
      ],
      [{ name: 'Pint', quantity: 10, revenue: 2400 }],
    );
    expect(rows.map((r) => r.name)).toEqual(['Pint', 'Biryani']);
    expect(rows[0]).toMatchObject({ quantity: 12, revenue: 2640, changePct: 10 });
    expect(rows[1].changePct).toBeNull();
  });

  it('payment mix folds card types and shares add up to 100', () => {
    const mix = paymentMix([
      { method: 'UPI', amount: 100 },
      { method: 'CASH', amount: 100 },
      { method: 'CREDIT_CARD', amount: 50 },
      { method: 'DEBIT_CARD', amount: 50 },
    ]);
    expect(mix.total).toBe(300);
    expect(mix.rows.map((r) => r.method)).toEqual(['UPI', 'Cash', 'Card']);
    expect(mix.rows.reduce((s, r) => s + r.sharePct, 0)).toBe(100);
    expect(paymentMix([]).rows).toEqual([]);
  });
});

describe('bucketLabels', () => {
  it('labels hours and days in the outlet time zone', () => {
    // 05:00 IST on 20 Dec 2026 is 23:30 UTC the day before.
    const start = new Date('2026-12-19T23:30:00Z');
    expect(bucketLabels(start, 3, 3_600_000, 'Asia/Kolkata', 'hour')).toEqual(['5am', '6am', '7am']);
    expect(bucketLabels(start, 2, 86_400_000, 'Asia/Kolkata', 'day')).toEqual(['Sun 20', 'Mon 21']);
  });
});
