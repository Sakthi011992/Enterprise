import { Prisma } from '@prisma/client';
import {
  aggregatorTotals,
  canTransition,
  CANCEL_REASON_CODES,
  channelPrice,
  gstSplitHalf,
  isAggregatorKind,
  isOpen,
  itemRef,
  OpeningHour,
  OwnChannelConfig,
  ownQuote,
  parseItemRef,
  realisation,
  secondsLeftToAccept,
  settlementDifference,
  settlementExpected,
  slotTimes,
} from './online-math';

const D = (v: string | number) => new Prisma.Decimal(v);
const TZ = 'Asia/Kolkata'; // UTC+5:30, no DST

describe('channelPrice', () => {
  it('Swiggy +10 % rounded to 5: 380 -> 420 and 340 -> 375', () => {
    expect(channelPrice(D(380), D(10), 'NEAREST_5', null).toFixed(2)).toBe('420.00');
    expect(channelPrice(D(340), D(10), 'NEAREST_5', null).toFixed(2)).toBe('375.00');
  });
  it('an override wins, even over a zero markup', () => {
    expect(channelPrice(D(380), D(10), 'NEAREST_5', D(399)).toFixed(2)).toBe('399.00');
    expect(channelPrice(D(380), D(0), 'NONE', D(0)).toFixed(2)).toBe('0.00');
  });
  it('no markup and no rounding keeps the outlet price', () => {
    expect(channelPrice(D('99.50'), D(0), 'NONE', null).toFixed(2)).toBe('99.50');
  });
});

describe('item refs', () => {
  it('round-trips a product and a variant ref', () => {
    expect(itemRef('p1', null)).toBe('p1');
    expect(itemRef('p1', 'v1')).toBe('p1:v1');
    expect(parseItemRef('p1')).toEqual({ productId: 'p1', variantId: null });
    expect(parseItemRef('p1:v1')).toEqual({ productId: 'p1', variantId: 'v1' });
    expect(parseItemRef('p1:')).toEqual({ productId: 'p1', variantId: null });
  });
  it('treats an empty variant id as no variant', () => {
    expect(itemRef('p1', '')).toBe('p1');
  });
});

describe('kinds and reason codes', () => {
  it('isAggregatorKind', () => {
    expect(isAggregatorKind('SWIGGY')).toBe(true);
    expect(isAggregatorKind('ZOMATO')).toBe(true);
    expect(isAggregatorKind('OWN')).toBe(false);
  });
  it('has the eleven reason codes', () => {
    expect(CANCEL_REASON_CODES).toHaveLength(11);
    expect(CANCEL_REASON_CODES).toContain('invalid_item');
  });
});

describe('canTransition', () => {
  const ok = (from: string, to: string, by: 'PARTNER' | 'SELF', kind: 'SWIGGY' | 'ZOMATO' | 'OWN') =>
    canTransition(from as any, to as any, by, kind);

  it('PLACED goes to ACKNOWLEDGED or CANCELLED only', () => {
    expect(ok('PLACED', 'ACKNOWLEDGED', 'PARTNER', 'SWIGGY')).toBe(true);
    expect(ok('PLACED', 'CANCELLED', 'PARTNER', 'SWIGGY')).toBe(true);
    expect(ok('PLACED', 'FOOD_READY', 'PARTNER', 'SWIGGY')).toBe(false);
    expect(ok('PLACED', 'COMPLETED', 'SELF', 'OWN')).toBe(false);
  });
  it('ACKNOWLEDGED goes to FOOD_READY or CANCELLED, also for platform orders', () => {
    expect(ok('ACKNOWLEDGED', 'FOOD_READY', 'PARTNER', 'ZOMATO')).toBe(true);
    expect(ok('ACKNOWLEDGED', 'CANCELLED', 'PARTNER', 'ZOMATO')).toBe(true);
    expect(ok('ACKNOWLEDGED', 'DISPATCHED', 'SELF', 'OWN')).toBe(false);
  });
  it('FOOD_READY: dispatch for all, cancel and complete (pickup) only when self-delivered', () => {
    expect(ok('FOOD_READY', 'DISPATCHED', 'PARTNER', 'SWIGGY')).toBe(true);
    expect(ok('FOOD_READY', 'CANCELLED', 'PARTNER', 'SWIGGY')).toBe(false);
    expect(ok('FOOD_READY', 'COMPLETED', 'PARTNER', 'SWIGGY')).toBe(false);
    expect(ok('FOOD_READY', 'CANCELLED', 'SELF', 'SWIGGY')).toBe(true);
    expect(ok('FOOD_READY', 'COMPLETED', 'SELF', 'OWN')).toBe(true);
    expect(ok('FOOD_READY', 'CANCELLED', 'PARTNER', 'OWN')).toBe(true); // own orders are always self-delivered
    expect(ok('FOOD_READY', 'ACKNOWLEDGED', 'SELF', 'OWN')).toBe(false);
  });
  it('DISPATCHED: complete for all, cancel only when self-delivered', () => {
    expect(ok('DISPATCHED', 'COMPLETED', 'PARTNER', 'SWIGGY')).toBe(true);
    expect(ok('DISPATCHED', 'CANCELLED', 'PARTNER', 'SWIGGY')).toBe(false);
    expect(ok('DISPATCHED', 'CANCELLED', 'SELF', 'OWN')).toBe(true);
    expect(ok('DISPATCHED', 'FOOD_READY', 'SELF', 'OWN')).toBe(false);
  });
  it('COMPLETED and CANCELLED are terminal', () => {
    for (const from of ['COMPLETED', 'CANCELLED']) {
      for (const to of ['PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED', 'COMPLETED', 'CANCELLED']) {
        expect(ok(from, to, 'SELF', 'OWN')).toBe(false);
      }
    }
  });
});

describe('aggregatorTotals', () => {
  it('exit test: 2 x 420 + 375 = 1,215, + packaging 30 - discount 50 = 1,195', () => {
    const r = aggregatorTotals([{ total: '840.00' }, { total: '375.00' }], '30', '50');
    expect(r.subtotal.toFixed(2)).toBe('1215.00');
    expect(r.total.toFixed(2)).toBe('1195.00');
  });
  it('never goes below zero and accepts numbers and Decimals', () => {
    const r = aggregatorTotals([{ total: D(10) }, { total: 5 }], 0, 100);
    expect(r.subtotal.toFixed(2)).toBe('15.00');
    expect(r.total.toFixed(2)).toBe('0.00');
    expect(aggregatorTotals([], 0, 0).total.toFixed(2)).toBe('0.00');
  });
});

describe('ownQuote', () => {
  const channel = (over: Partial<OwnChannelConfig> = {}): OwnChannelConfig => ({
    pickupEnabled: true,
    deliveryEnabled: true,
    deliveryPincodes: ['641002', '641004'],
    deliveryFee: '40',
    freeDeliveryAbove: '1000',
    minOrder: '200',
    packagingCharge: '20',
    ...over,
  });
  const paneer = { unitPrice: '340', qty: 2, modifiers: [] };

  it('exit test: 680 + 20 + 40 = 740, GST 5 % = 37, total 777', () => {
    const q = ownQuote({ lines: [paneer], mode: 'DELIVERY', pincode: '641004', channel: channel() }, D(5));
    expect(q.subtotal.toFixed(2)).toBe('680.00');
    expect(q.packaging.toFixed(2)).toBe('20.00');
    expect(q.deliveryFee.toFixed(2)).toBe('40.00');
    expect(q.taxable.toFixed(2)).toBe('740.00');
    expect(q.tax.toFixed(2)).toBe('37.00');
    expect(q.total.toFixed(2)).toBe('777.00');
    expect(q.errors).toEqual([]);
  });
  it('pincode 641035 is refused', () => {
    const q = ownQuote({ lines: [paneer], mode: 'DELIVERY', pincode: '641035', channel: channel() }, D(5));
    expect(q.errors).toEqual(['PINCODE']);
  });
  it('a missing pincode is refused for delivery', () => {
    const q = ownQuote({ lines: [paneer], mode: 'DELIVERY', pincode: null, channel: channel() }, D(5));
    expect(q.errors).toEqual(['PINCODE']);
  });
  it('delivery is free from 1,000 up (and not just above)', () => {
    const at = ownQuote(
      { lines: [{ unitPrice: '500', qty: 2, modifiers: [] }], mode: 'DELIVERY', pincode: '641002', channel: channel() },
      D(5),
    );
    expect(at.deliveryFee.toFixed(2)).toBe('0.00');
    expect(at.total.toFixed(2)).toBe('1071.00'); // 1000 + 20 = 1020, tax 51
    const below = ownQuote(
      { lines: [{ unitPrice: '499.99', qty: 2, modifiers: [] }], mode: 'DELIVERY', pincode: '641002', channel: channel() },
      D(5),
    );
    expect(below.deliveryFee.toFixed(2)).toBe('40.00');
  });
  it('without a free-delivery threshold the fee always applies', () => {
    const q = ownQuote(
      { lines: [{ unitPrice: '5000', qty: 1, modifiers: [] }], mode: 'DELIVERY', pincode: '641002', channel: channel({ freeDeliveryAbove: null }) },
      D(5),
    );
    expect(q.deliveryFee.toFixed(2)).toBe('40.00');
  });
  it('pickup has no delivery fee and ignores the pincode', () => {
    const q = ownQuote({ lines: [paneer], mode: 'PICKUP', pincode: null, channel: channel() }, D(5));
    expect(q.deliveryFee.toFixed(2)).toBe('0.00');
    expect(q.total.toFixed(2)).toBe('735.00'); // 700 + 35
    expect(q.errors).toEqual([]);
  });
  it('flags a basket below the minimum order', () => {
    const q = ownQuote(
      { lines: [{ unitPrice: '150', qty: 1, modifiers: [] }], mode: 'PICKUP', pincode: null, channel: channel() },
      D(5),
    );
    expect(q.errors).toEqual(['MIN_ORDER']);
  });
  it('flags a mode that is switched off', () => {
    expect(ownQuote({ lines: [paneer], mode: 'PICKUP', pincode: null, channel: channel({ pickupEnabled: false }) }, D(5)).errors).toEqual(['PICKUP_OFF']);
    const d = ownQuote({ lines: [paneer], mode: 'DELIVERY', pincode: '641002', channel: channel({ deliveryEnabled: false }) }, D(5));
    expect(d.errors).toEqual(['DELIVERY_OFF']);
    expect(d.deliveryFee.toFixed(2)).toBe('0.00');
  });
  it('adds modifiers per unit, with their own quantity', () => {
    const q = ownQuote(
      {
        lines: [{ unitPrice: '100', qty: 2, modifiers: [{ price: '20' }, { price: D(10), qty: 3 }] }],
        mode: 'PICKUP',
        pincode: null,
        channel: channel({ packagingCharge: '0', minOrder: '0' }),
      },
      D(5),
    );
    expect(q.subtotal.toFixed(2)).toBe('300.00'); // (100 + 20 + 30) x 2
    expect(q.tax.toFixed(2)).toBe('15.00');
  });
  it('rounds tax half-up and charges no packaging on an empty cart', () => {
    const q = ownQuote(
      { lines: [{ unitPrice: '10.10', qty: 1, modifiers: [] }], mode: 'PICKUP', pincode: null, channel: channel({ packagingCharge: '0', minOrder: '0' }) },
      D(5),
    );
    expect(q.tax.toFixed(2)).toBe('0.51'); // 0.505
    const empty = ownQuote({ lines: [], mode: 'PICKUP', pincode: null, channel: channel({ minOrder: '0' }) }, D(5));
    expect(empty.packaging.toFixed(2)).toBe('0.00');
    expect(empty.total.toFixed(2)).toBe('0.00');
  });
});

describe('isOpen', () => {
  // 2026-12-18 is a Friday (day 5). Fri 18:00-02:00 runs past midnight; Sat 11:00-23:30.
  const hours: OpeningHour[] = [
    { day: 5, open: '18:00', close: '02:00' },
    { day: 6, open: '11:00', close: '23:30' },
  ];
  const at = (iso: string) => new Date(iso);

  it('is open inside a window', () => {
    expect(isOpen(hours, null, at('2026-12-18T17:30:00Z'), TZ)).toEqual({ open: true, reason: null, opensAt: null }); // Fri 23:00
  });
  it('stays open after midnight until the close of yesterday\'s window', () => {
    expect(isOpen(hours, null, at('2026-12-18T20:00:00Z'), TZ).open).toBe(true); // Sat 01:30
    const closed = isOpen(hours, null, at('2026-12-18T20:30:00Z'), TZ); // Sat 02:00 sharp
    expect(closed).toEqual({ open: false, reason: 'CLOSED', opensAt: '11:00' });
  });
  it('is closed before opening and names today\'s opening time', () => {
    expect(isOpen(hours, null, at('2026-12-18T06:30:00Z'), TZ)).toEqual({ open: false, reason: 'CLOSED', opensAt: '18:00' }); // Fri 12:00
  });
  it('names the weekday when the next opening is another day', () => {
    // Sun 12:00: nothing on Sun-Thu, next is Fri 18:00
    expect(isOpen(hours, null, at('2026-12-20T06:30:00Z'), TZ)).toEqual({ open: false, reason: 'CLOSED', opensAt: 'Fri 18:00' });
  });
  it('the last minute before close is open, the close minute is not', () => {
    expect(isOpen(hours, null, at('2026-12-19T17:59:00Z'), TZ).open).toBe(true); // Sat 23:29
    expect(isOpen(hours, null, at('2026-12-19T18:00:00Z'), TZ).open).toBe(false); // Sat 23:30
  });
  it('no hours means always open, an empty list means never', () => {
    expect(isOpen(null, null, at('2026-12-20T06:30:00Z'), TZ).open).toBe(true);
    expect(isOpen([], null, at('2026-12-20T06:30:00Z'), TZ)).toEqual({ open: false, reason: 'CLOSED', opensAt: null });
  });
  it('a pause wins over the hours and says when it ends', () => {
    const now = at('2026-12-18T17:30:00Z'); // Fri 23:00, inside the hours
    expect(isOpen(hours, at('2026-12-18T18:30:00Z'), now, TZ)).toEqual({ open: false, reason: 'PAUSED', opensAt: 'Sat 00:00' }); // pause ends Sat 00:00 (not today)
  });
  it('shows the weekday for a pause that ends tomorrow, and ignores an expired pause', () => {
    const now = at('2026-12-18T17:30:00Z');
    expect(isOpen(hours, at('2026-12-19T05:30:00Z'), now, TZ)).toEqual({ open: false, reason: 'PAUSED', opensAt: 'Sat 11:00' });
    expect(isOpen(hours, at('2026-12-18T17:00:00Z'), now, TZ).open).toBe(true);
  });
  it('same-day pause end uses plain HH:MM', () => {
    const now = at('2026-12-18T12:30:00Z'); // Fri 18:00 IST
    expect(isOpen(hours, at('2026-12-18T13:30:00Z'), now, TZ)).toEqual({ open: false, reason: 'PAUSED', opensAt: '19:00' });
  });
  it('a window whose close equals its open covers the whole day', () => {
    const all: OpeningHour[] = [{ day: 1, open: '00:00', close: '00:00' }]; // Monday
    expect(isOpen(all, null, at('2026-12-07T06:30:00Z'), TZ).open).toBe(true); // Mon 12:00
    expect(isOpen(all, null, at('2026-12-08T06:30:00Z'), TZ).open).toBe(false); // Tue 12:00
  });
  it('reports no opening time when nothing opens within the week', () => {
    const none: OpeningHour[] = [];
    expect(isOpen(none, null, at('2026-12-18T06:30:00Z'), TZ).opensAt).toBeNull();
  });
});

describe('slotTimes', () => {
  const hours: OpeningHour[] = [
    { day: 5, open: '18:00', close: '02:00' },
    { day: 6, open: '11:00', close: '23:30' },
  ];
  const now = new Date('2026-12-18T06:30:00Z'); // Fri 12:00 IST

  it('ASAP only (0 days) offers no slots', () => {
    expect(slotTimes(now, TZ, 20, 30, 0, hours)).toEqual([]);
  });
  it('lists 15-minute slots inside the hours, past midnight included', () => {
    const slots = slotTimes(now, TZ, 20, 30, 1, hours);
    expect(slots).toHaveLength(82); // Fri 18:00-01:45 = 32, Sat 11:00-23:15 = 50
    expect(slots[0]).toBe('2026-12-18T12:30:00.000Z'); // Fri 18:00
    expect(slots).toContain('2026-12-18T20:15:00.000Z'); // Sat 01:45
    expect(slots).not.toContain('2026-12-18T20:30:00.000Z'); // Sat 02:00
    expect(slots[slots.length - 1]).toBe('2026-12-19T17:45:00.000Z'); // Sat 23:15
  });
  it('starts at the next quarter hour after now + prep + delivery', () => {
    const late = new Date('2026-12-18T12:20:00Z'); // Fri 17:50 IST, earliest 18:40
    expect(slotTimes(late, TZ, 20, 30, 1, hours)[0]).toBe('2026-12-18T13:15:00.000Z'); // 18:45
  });
  it('no hours means every quarter hour until the end of the last day', () => {
    const slots = slotTimes(now, TZ, 20, 30, 1, null);
    expect(slots).toHaveLength(140);
    expect(slots[0]).toBe('2026-12-18T07:30:00.000Z');
    expect(slots[slots.length - 1]).toBe('2026-12-19T18:15:00.000Z');
  });
});

describe('secondsLeftToAccept', () => {
  const created = new Date('2026-12-18T10:00:00Z');
  it('counts down from the accept window', () => {
    expect(secondsLeftToAccept(created, 180, new Date('2026-12-18T10:00:00Z'))).toBe(180);
    expect(secondsLeftToAccept(created, 180, new Date('2026-12-18T10:01:30Z'))).toBe(90);
    expect(secondsLeftToAccept(created, 180, new Date('2026-12-18T10:01:30.500Z'))).toBe(90);
  });
  it('never goes below zero', () => {
    expect(secondsLeftToAccept(created, 180, new Date('2026-12-18T10:03:00Z'))).toBe(0);
    expect(secondsLeftToAccept(created, 180, new Date('2026-12-18T11:00:00Z'))).toBe(0);
  });
});

describe('settlement maths', () => {
  const exit = {
    expected: '1195.00',
    commission: '263.00',
    commissionGst: '47.34',
    tds: '12.00',
    otherDeductions: '0',
    adjustments: '0',
    payout: '872.66',
  };

  it('expected is the sum of the orders', () => {
    expect(settlementExpected([{ total: '1195.00' }]).toFixed(2)).toBe('1195.00');
    expect(settlementExpected([{ total: D('100.10') }, { total: 200.2 }]).toFixed(2)).toBe('300.30');
    expect(settlementExpected([]).toFixed(2)).toBe('0.00');
  });
  it('exit test: the difference is 0.00', () => {
    expect(settlementDifference(exit).toFixed(2)).toBe('0.00');
  });
  it('a short payout is negative, an over-payout positive, adjustments count', () => {
    expect(settlementDifference({ ...exit, payout: '860.00' }).toFixed(2)).toBe('-12.66');
    expect(settlementDifference({ ...exit, payout: '900.00' }).toFixed(2)).toBe('27.34');
    expect(settlementDifference({ ...exit, adjustments: '10', otherDeductions: '5', payout: '877.66' }).toFixed(2)).toBe('0.00');
  });
  it('GST on commission splits 23.67 + 23.67, the odd paisa to SGST', () => {
    const even = gstSplitHalf('47.34');
    expect(even.cgst.toFixed(2)).toBe('23.67');
    expect(even.sgst.toFixed(2)).toBe('23.67');
    const odd = gstSplitHalf(D('47.35'));
    expect(odd.cgst.toFixed(2)).toBe('23.67');
    expect(odd.sgst.toFixed(2)).toBe('23.68');
    expect(gstSplitHalf(0).sgst.toFixed(2)).toBe('0.00');
  });
  it('exit test: commission 22.0 %, realisation 73.0 %', () => {
    expect(realisation('1195', '263', '59.34')).toEqual({ commissionPercent: '22.0', realisationPercent: '73.0' });
  });
  it('is null without sales', () => {
    expect(realisation(0, 0, 0)).toEqual({ commissionPercent: null, realisationPercent: null });
    expect(realisation(D(-5), 1, 1)).toEqual({ commissionPercent: null, realisationPercent: null });
  });
  it('rounds half-up to one decimal', () => {
    expect(realisation(D(1000), D('22.25'), 0)).toEqual({ commissionPercent: '2.2', realisationPercent: '97.8' }); // 2.225 -> 2.2; 97.775 -> 97.8
    expect(realisation(D(1000), D('22.5'), 0).commissionPercent).toBe('2.3');
  });
});
