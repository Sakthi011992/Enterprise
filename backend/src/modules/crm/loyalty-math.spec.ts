import { birthdayInWeek, earnPoints, eligibleAmount, isLapsed, maxRedeemable, reverseFor, tierFor } from './loyalty-math';

const tiers = [
  { key: 'MEMBER', name: 'Member', minLifetimeSpend: 0, multiplier: 1 },
  { key: 'SILVER', name: 'Silver', minLifetimeSpend: 50000, multiplier: 1.25 },
  { key: 'GOLD', name: 'Gold', minLifetimeSpend: 150000, multiplier: 1.5 },
];

describe('tierFor', () => {
  it('picks the highest tier at or below the spend', () => {
    expect(tierFor(0, tiers).key).toBe('MEMBER');
    expect(tierFor(49999.99, tiers).key).toBe('MEMBER');
    expect(tierFor(50000, tiers).key).toBe('SILVER');
    expect(tierFor(149999, tiers).key).toBe('SILVER');
    expect(tierFor(150000, tiers).key).toBe('GOLD');
    expect(tierFor(9_000_000, tiers).key).toBe('GOLD');
  });
  it('does not need sorted tiers', () => {
    expect(tierFor(60000, [tiers[2], tiers[0], tiers[1]]).key).toBe('SILVER');
  });
  it('falls back to the lowest tier below every threshold', () => {
    expect(tierFor(-5, tiers).key).toBe('MEMBER');
    expect(tierFor(10, [tiers[2], tiers[1]]).key).toBe('SILVER');
  });
  it('throws without tiers', () => {
    expect(() => tierFor(10, [])).toThrow();
  });
});

describe('earnPoints', () => {
  it('floors spend x rate x multiplier', () => {
    expect(earnPoints({ eligibleAmount: 2400, earnPointsPer100: 2, multiplier: 1 })).toBe(48);
    expect(earnPoints({ eligibleAmount: 990, earnPointsPer100: 2, multiplier: 1 })).toBe(19);
    expect(earnPoints({ eligibleAmount: 1000, earnPointsPer100: 2, multiplier: 1.25 })).toBe(25);
    expect(earnPoints({ eligibleAmount: 1000, earnPointsPer100: 2, multiplier: 1.5 })).toBe(30);
    expect(earnPoints({ eligibleAmount: 49.99, earnPointsPer100: 2, multiplier: 1 })).toBe(0);
  });
  it('is not hurt by float drift', () => {
    expect(earnPoints({ eligibleAmount: 1.1 * 100, earnPointsPer100: 1, multiplier: 1 })).toBe(1);
    expect(earnPoints({ eligibleAmount: 0.7 + 0.1 + 99.2, earnPointsPer100: 1, multiplier: 1 })).toBe(1);
  });
  it('returns 0 for non-positive inputs', () => {
    expect(earnPoints({ eligibleAmount: 0, earnPointsPer100: 2, multiplier: 1 })).toBe(0);
    expect(earnPoints({ eligibleAmount: -50, earnPointsPer100: 2, multiplier: 1 })).toBe(0);
    expect(earnPoints({ eligibleAmount: 100, earnPointsPer100: 0, multiplier: 1 })).toBe(0);
    expect(earnPoints({ eligibleAmount: 100, earnPointsPer100: 2, multiplier: 0 })).toBe(0);
    expect(earnPoints({ eligibleAmount: NaN, earnPointsPer100: 2, multiplier: 1 })).toBe(0);
  });
});

describe('eligibleAmount', () => {
  const lines = [
    { amount: 2400, isLiquor: false },
    { amount: 1600, isLiquor: true },
  ];
  it('excludes liquor by default', () => {
    expect(eligibleAmount({ lines, earnOnLiquor: false, paidByPoints: 0, total: 4000 })).toBe(2400);
  });
  it('includes liquor when asked', () => {
    expect(eligibleAmount({ lines, earnOnLiquor: true, paidByPoints: 0, total: 4000 })).toBe(4000);
  });
  it('scales out the part paid with points', () => {
    expect(eligibleAmount({ lines: [{ amount: 1000, isLiquor: false }], earnOnLiquor: false, paidByPoints: 10, total: 1000 })).toBe(990);
    expect(eligibleAmount({ lines: [{ amount: 100, isLiquor: false }], earnOnLiquor: false, paidByPoints: 1, total: 3 })).toBe(66.67);
  });
  it('clamps points to the total and handles an empty or zero bill', () => {
    expect(eligibleAmount({ lines, earnOnLiquor: true, paidByPoints: 9999, total: 4000 })).toBe(0);
    expect(eligibleAmount({ lines, earnOnLiquor: true, paidByPoints: -5, total: 4000 })).toBe(4000);
    expect(eligibleAmount({ lines, earnOnLiquor: true, paidByPoints: 0, total: 0 })).toBe(0);
    expect(eligibleAmount({ lines: [], earnOnLiquor: true, paidByPoints: 0, total: 100 })).toBe(0);
  });
});

describe('maxRedeemable', () => {
  const base = { pointValue: 0.25, maxRedeemPercent: 50, minRedeemPoints: 20 };
  it('is limited by the balance (the exit-test case)', () => {
    expect(maxRedeemable({ ...base, balance: 48, amountDue: 1000 })).toEqual({ points: 48, value: 12 });
  });
  it('is limited by the percentage of the amount due', () => {
    expect(maxRedeemable({ ...base, balance: 5000, amountDue: 1000 })).toEqual({ points: 2000, value: 500 });
    expect(maxRedeemable({ ...base, balance: 5000, amountDue: 99.9 })).toEqual({ points: 199, value: 49.75 });
  });
  it('returns 0 below the minimum', () => {
    expect(maxRedeemable({ ...base, balance: 19, amountDue: 1000 })).toEqual({ points: 0, value: 0 });
    expect(maxRedeemable({ ...base, balance: 500, amountDue: 9 })).toEqual({ points: 0, value: 0 });
    expect(maxRedeemable({ ...base, balance: 20, amountDue: 1000 })).toEqual({ points: 20, value: 5 });
  });
  it('returns 0 for no balance, no bill or a bad point value', () => {
    expect(maxRedeemable({ ...base, balance: 0, amountDue: 1000 })).toEqual({ points: 0, value: 0 });
    expect(maxRedeemable({ ...base, balance: 50, amountDue: 0 })).toEqual({ points: 0, value: 0 });
    expect(maxRedeemable({ ...base, pointValue: 0, balance: 50, amountDue: 1000 })).toEqual({ points: 0, value: 0 });
  });
  it('handles a zero minimum with a tiny cap', () => {
    expect(maxRedeemable({ ...base, minRedeemPoints: 0, balance: 50, amountDue: 0.1 })).toEqual({ points: 0, value: 0 });
  });
});

describe('reverseFor', () => {
  it('reverses everything on a full refund', () => {
    expect(reverseFor({ earned: 19, redeemed: 40, refundRatio: 1 })).toEqual({ takeBack: 19, giveBack: 40 });
  });
  it('rounds half up on a partial refund', () => {
    expect(reverseFor({ earned: 19, redeemed: 40, refundRatio: 0.5 })).toEqual({ takeBack: 10, giveBack: 20 });
    expect(reverseFor({ earned: 5, redeemed: 3, refundRatio: 0.3 })).toEqual({ takeBack: 2, giveBack: 1 });
    expect(reverseFor({ earned: 10, redeemed: 0, refundRatio: 0.04 })).toEqual({ takeBack: 0, giveBack: 0 });
  });
  it('clamps the ratio and negative inputs', () => {
    expect(reverseFor({ earned: 10, redeemed: 10, refundRatio: 3 })).toEqual({ takeBack: 10, giveBack: 10 });
    expect(reverseFor({ earned: 10, redeemed: 10, refundRatio: -1 })).toEqual({ takeBack: 0, giveBack: 0 });
    expect(reverseFor({ earned: 10, redeemed: 10, refundRatio: NaN })).toEqual({ takeBack: 0, giveBack: 0 });
    expect(reverseFor({ earned: -4, redeemed: -4, refundRatio: 1 })).toEqual({ takeBack: 0, giveBack: 0 });
  });
});

describe('birthdayInWeek', () => {
  const tz = 'Asia/Kolkata';
  // Wednesday 25 Nov 2026, 10:00 IST. Week: Mon 23 Nov to Sun 29 Nov.
  const today = new Date('2026-11-25T04:30:00Z');
  it('matches any day of the Monday to Sunday week, any year', () => {
    expect(birthdayInWeek('2000-11-23', today, tz)).toBe(true);
    expect(birthdayInWeek('1985-11-25', today, tz)).toBe(true);
    expect(birthdayInWeek(new Date('1990-11-29T00:00:00Z'), today, tz)).toBe(true);
  });
  it('rejects days outside the week', () => {
    expect(birthdayInWeek('2000-11-22', today, tz)).toBe(false);
    expect(birthdayInWeek('2000-11-30', today, tz)).toBe(false);
    expect(birthdayInWeek('2000-05-25', today, tz)).toBe(false);
  });
  it('uses the outlet time zone for today', () => {
    // 2026-11-29 20:00 UTC is already Monday 30 Nov in Kolkata: the week is 30 Nov to 6 Dec.
    const late = new Date('2026-11-29T20:00:00Z');
    expect(birthdayInWeek('2000-11-29', late, tz)).toBe(false);
    expect(birthdayInWeek('2000-11-29', late, 'UTC')).toBe(true);
    expect(birthdayInWeek('2000-12-01', late, tz)).toBe(true);
  });
  it('spans the year end', () => {
    const newYearWeek = new Date('2026-12-31T06:00:00Z'); // Thursday; week 28 Dec to 3 Jan
    expect(birthdayInWeek('1999-01-02', newYearWeek, tz)).toBe(true);
    expect(birthdayInWeek('1999-12-28', newYearWeek, tz)).toBe(true);
    expect(birthdayInWeek('1999-01-04', newYearWeek, tz)).toBe(false);
  });
  it('moves Feb 29 to Feb 28 in non-leap years only', () => {
    const nonLeap = new Date('2027-02-26T06:00:00Z'); // week 22 Feb to 28 Feb
    expect(birthdayInWeek('2000-02-29', nonLeap, tz)).toBe(true);
    const leap = new Date('2028-02-23T06:00:00Z'); // week 21 Feb to 27 Feb 2028
    expect(birthdayInWeek('2000-02-29', leap, tz)).toBe(false);
    const leapDay = new Date('2028-02-29T06:00:00Z'); // week 28 Feb to 5 Mar 2028
    expect(birthdayInWeek('2000-02-29', leapDay, tz)).toBe(true);
    expect(birthdayInWeek('2000-02-28', leapDay, tz)).toBe(true);
  });
  it('handles missing or invalid birthdays', () => {
    expect(birthdayInWeek(null, today, tz)).toBe(false);
    expect(birthdayInWeek(undefined, today, tz)).toBe(false);
    expect(birthdayInWeek('', today, tz)).toBe(false);
    expect(birthdayInWeek('garbage', today, tz)).toBe(false);
    expect(birthdayInWeek(new Date('nope'), today, tz)).toBe(false);
  });
});

describe('isLapsed', () => {
  const today = new Date('2026-11-30T12:00:00Z');
  it('is true at or beyond the threshold', () => {
    expect(isLapsed(new Date('2026-10-01T12:00:00Z'), today, 60)).toBe(true);
    expect(isLapsed(new Date('2026-09-01T00:00:00Z'), today, 60)).toBe(true);
  });
  it('is false inside the threshold', () => {
    expect(isLapsed(new Date('2026-10-02T12:00:00Z'), today, 60)).toBe(false);
    expect(isLapsed(today, today, 60)).toBe(false);
  });
  it('is false for a customer who never visited', () => {
    expect(isLapsed(null, today, 60)).toBe(false);
    expect(isLapsed(undefined, today, 60)).toBe(false);
  });
});
