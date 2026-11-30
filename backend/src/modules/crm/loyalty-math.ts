import { localParts } from '../../common/pricing/business-date';
import type { LoyaltyTier } from '../crm-config/crm-config.types';

/** Pure CRM / loyalty maths (docs/phase-6/PLAN.md 2.3). No I/O, no Prisma. */

const EPS = 1e-9;
const round2 = (n: number) => Math.round((n + Number.EPSILON) * 100) / 100;
const DAY_MS = 86_400_000;

/** The highest tier whose `minLifetimeSpend` is at or below the spend (tiers need not be pre-sorted). */
export function tierFor(lifetimeSpend: number, tiers: LoyaltyTier[]): LoyaltyTier {
  if (tiers.length === 0) throw new Error('At least one loyalty tier is required');
  let best: LoyaltyTier | null = null;
  for (const t of tiers) {
    if (t.minLifetimeSpend <= lifetimeSpend && (best === null || t.minLifetimeSpend > best.minLifetimeSpend)) best = t;
  }
  // Spend below every tier (negative, or no tier starts at 0): the lowest tier.
  return best ?? tiers.reduce((lo, t) => (t.minLifetimeSpend < lo.minLifetimeSpend ? t : lo));
}

export interface EarnInput {
  eligibleAmount: number;
  earnPointsPer100: number;
  multiplier: number;
}

/** floor(eligibleAmount x earnPointsPer100 / 100 x multiplier). Never negative. */
export function earnPoints({ eligibleAmount, earnPointsPer100, multiplier }: EarnInput): number {
  if (!(eligibleAmount > 0) || !(earnPointsPer100 > 0) || !(multiplier > 0)) return 0;
  // Work in paise so 990.00 x 2 / 100 does not drift below an exact integer.
  const paise = Math.round(eligibleAmount * 100);
  return Math.max(0, Math.floor((paise * earnPointsPer100 * multiplier) / 10_000 + EPS));
}

export interface EligibleInput {
  lines: { amount: number; isLiquor: boolean }[];
  earnOnLiquor: boolean;
  paidByPoints: number;
  total: number;
}

/**
 * The spend that earns points: line amounts (non-liquor only unless `earnOnLiquor`), scaled by the share of the
 * bill not paid with points, rounded to 2 decimals.
 */
export function eligibleAmount({ lines, earnOnLiquor, paidByPoints, total }: EligibleInput): number {
  if (!(total > 0)) return 0;
  const base = lines.reduce((sum, l) => (earnOnLiquor || !l.isLiquor ? sum + l.amount : sum), 0);
  const paid = Math.min(Math.max(paidByPoints, 0), total);
  return round2((base * (total - paid)) / total);
}

export interface RedeemInput {
  balance: number;
  amountDue: number;
  pointValue: number;
  maxRedeemPercent: number;
  minRedeemPoints: number;
}

/** The most points (and their rupee value) a customer can pay with on a bill. 0 when below the minimum. */
export function maxRedeemable({
  balance,
  amountDue,
  pointValue,
  maxRedeemPercent,
  minRedeemPoints,
}: RedeemInput): { points: number; value: number } {
  if (!(balance > 0) || !(amountDue > 0) || !(pointValue > 0)) return { points: 0, value: 0 };
  const cap = Math.floor((amountDue * maxRedeemPercent) / 100 / pointValue + EPS);
  const points = Math.min(Math.floor(balance), cap);
  if (points <= 0 || points < minRedeemPoints) return { points: 0, value: 0 };
  return { points, value: round2(points * pointValue) };
}

const roundHalfUp = (n: number) => Math.floor(n + 0.5 + EPS);

/**
 * Points for a partial or full refund. `takeBack` reverses part of the earned points, `giveBack` returns part of
 * the redeemed points, both rounded half up. The ratio is clamped to 0..1.
 */
export function reverseFor({
  earned,
  redeemed,
  refundRatio,
}: {
  earned: number;
  redeemed: number;
  refundRatio: number;
}): { takeBack: number; giveBack: number } {
  const ratio = Math.min(Math.max(Number.isFinite(refundRatio) ? refundRatio : 0, 0), 1);
  return {
    takeBack: roundHalfUp(Math.max(earned, 0) * ratio),
    giveBack: roundHalfUp(Math.max(redeemed, 0) * ratio),
  };
}

/** Accepts a Date (a `@db.Date` column, UTC midnight) or "YYYY-MM-DD". Returns month and day (1-based). */
function monthDay(birthday: Date | string): { month: number; day: number } | null {
  if (typeof birthday === 'string') {
    const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(birthday);
    return m ? { month: Number(m[2]), day: Number(m[3]) } : null;
  }
  if (Number.isNaN(birthday.getTime())) return null;
  return { month: birthday.getUTCMonth() + 1, day: birthday.getUTCDate() };
}

const isLeap = (y: number) => (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;

/**
 * True when the birthday's month and day fall in the Monday to Sunday week containing `today` (the calendar date
 * in the outlet time zone `tz`). The year is ignored; Feb 29 counts as Feb 28 in non-leap years.
 */
export function birthdayInWeek(birthday: Date | string | null | undefined, today: Date, tz: string): boolean {
  if (!birthday) return false;
  const bd = monthDay(birthday);
  if (!bd) return false;
  const p = localParts(today, tz);
  const base = Date.UTC(p.year, p.month - 1, p.day);
  const sinceMonday = (new Date(base).getUTCDay() + 6) % 7;
  for (let i = 0; i < 7; i++) {
    const d = new Date(base + (i - sinceMonday) * DAY_MS);
    const month = d.getUTCMonth() + 1;
    const day = d.getUTCDate();
    if (month === bd.month && day === bd.day) return true;
    if (bd.month === 2 && bd.day === 29 && month === 2 && day === 28 && !isLeap(d.getUTCFullYear())) return true;
  }
  return false;
}

/** True when the last visit is `days` or more ago. A customer who never visited is not "lapsed". */
export function isLapsed(lastVisitAt: Date | null | undefined, today: Date, days: number): boolean {
  if (!lastVisitAt) return false;
  return today.getTime() - lastVisitAt.getTime() >= days * DAY_MS;
}
