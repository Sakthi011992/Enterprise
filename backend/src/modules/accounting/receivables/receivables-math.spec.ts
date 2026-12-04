import { Prisma } from '@prisma/client';
import { arAgeing, openCharges, withRunningBalance } from './receivables-math';

const D = (v: number | string) => new Prisma.Decimal(v);
const d = (iso: string) => new Date(`${iso}T00:00:00.000Z`);
const e = (iso: string, amount: number) => ({ date: d(iso), amount: D(amount) });

describe('openCharges (FIFO)', () => {
  it('settlements pay the oldest charges first', () => {
    const open = openCharges([e('2026-10-01', 1000), e('2026-10-10', 2000), e('2026-10-20', -1500), e('2026-11-01', 500)]);
    expect(open.map((o) => [o.date.toISOString().slice(0, 10), o.outstanding.toFixed(2)])).toEqual([
      ['2026-10-10', '1500.00'],
      ['2026-11-01', '500.00'],
    ]);
  });
  it('fully settled and credit-only accounts have nothing open', () => {
    expect(openCharges([e('2026-10-01', 1000), e('2026-10-05', -1000)])).toEqual([]);
    expect(openCharges([e('2026-10-05', -50)])).toEqual([]);
    expect(openCharges([])).toEqual([]);
  });
  it('a positive adjustment is treated like a charge', () => {
    expect(openCharges([e('2026-10-01', 100), e('2026-10-02', 40)]).map((o) => o.outstanding.toFixed(2))).toEqual(['100.00', '40.00']);
  });
});

describe('arAgeing', () => {
  it('buckets by days since the charge and reports the oldest unpaid date', () => {
    const r = arAgeing([e('2026-08-01', 1000), e('2026-10-25', 2000), e('2026-11-30', 300), e('2026-12-01', -1000)], '2026-12-01');
    // the 1,000 charge is paid off by the settlement; 2,000 is 37 days old, 300 is 1 day old
    expect(r.buckets.d31_60.toFixed(2)).toBe('2000.00');
    expect(r.buckets.d1_30.toFixed(2)).toBe('300.00');
    expect(r.buckets.current.toFixed(2)).toBe('0.00');
    expect(r.oldestUnpaid?.toISOString().slice(0, 10)).toBe('2026-10-25');
    expect(r.outstanding.toFixed(2)).toBe('2300.00');
  });
  it('a charge made today is current; nothing owed has no oldest date', () => {
    expect(arAgeing([e('2026-12-01', 500)], '2026-12-01').buckets.current.toFixed(2)).toBe('500.00');
    expect(arAgeing([], '2026-12-01').oldestUnpaid).toBeNull();
  });
});

describe('withRunningBalance', () => {
  it('starts from the opening balance', () => {
    const rows = withRunningBalance([{ amount: D(15500) }, { amount: D(-5500) }], D(1000));
    expect(rows.map((r) => r.balance.toFixed(2))).toEqual(['16500.00', '11000.00']);
  });
});
