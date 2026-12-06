import { Prisma } from '@prisma/client';
import { dayWindow } from '../../orders/business-day-window';
import { addDays } from '../../reservations/reservation-time';
import { PostLineInput } from '../../accounting/ledger.service';

/** Pure tips-pool maths (Phase 8 H-C). No I/O. */

type Dec = Prisma.Decimal;
const D = (v: Prisma.Decimal | string | number) => new Prisma.Decimal(v);
export const money2 = (v: Prisma.Decimal | string | number): Dec => D(v).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);

/** The week's [from, to) instants: 05:00 on Monday to 05:00 on the next Monday, outlet time (business dates). */
export function weekWindow(weekStart: string, tz: string): { from: Date; to: Date; weekEnd: string } {
  const weekEnd = addDays(weekStart, 6);
  return { from: dayWindow(weekStart, tz).start, to: dayWindow(weekEnd, tz).end, weekEnd };
}

export interface PoolFigures {
  tips: Dec;
  serviceCharge: Dec;
  houseShare: Dec;
  pool: Dec;
}

/** house share = housePercent of the service charge (2 dp, half up); pool = tips + service charge - house share. */
export function poolFigures(tips: Prisma.Decimal | string | number, serviceCharge: Prisma.Decimal | string | number, housePercentOfService: number): PoolFigures {
  const t = money2(tips);
  const s = money2(serviceCharge);
  const house = money2(s.times(housePercentOfService).div(100));
  return { tips: t, serviceCharge: s, houseShare: house, pool: t.plus(s).minus(house) };
}

/**
 * The TIP_PAYOUT journal lines (PLAN 2.5), zero lines left out:
 * - Dr TIPS_PAYABLE tips, Dr SERVICE_CHARGE service charge;
 * - Cr PAYROLL_PAYABLE pool + adjustments (what the staff are owed);
 * - Cr SERVICE_CHARGE_INCOME the house share;
 * - adjustments are funded by the house: a positive total is Dr SERVICE_CHARGE_INCOME, a negative one Cr.
 *
 * Balance: Dr = tips + service + A+, Cr = (pool + A+ - A-) + house + A- = tips + service + A+, provided the split
 * allocated the whole pool (the caller refuses to lock otherwise).
 */
export function tipPayoutLines(input: { figures: PoolFigures; adjustments: readonly (Prisma.Decimal | string | number)[] }): PostLineInput[] {
  const { figures: f } = input;
  let pos = D(0);
  let neg = D(0);
  for (const a of input.adjustments) {
    const v = money2(a);
    if (v.gt(0)) pos = pos.plus(v);
    else if (v.lt(0)) neg = neg.plus(v.abs());
  }
  const payable = f.pool.plus(pos).minus(neg);
  const lines: PostLineInput[] = [];
  const add = (l: PostLineInput, amount: Dec) => {
    if (amount.gt(0)) lines.push(l);
  };
  add({ accountKey: 'TIPS_PAYABLE', debit: f.tips, memo: 'Tips collected' }, f.tips);
  add({ accountKey: 'SERVICE_CHARGE', debit: f.serviceCharge, memo: 'Service charge collected' }, f.serviceCharge);
  add({ accountKey: 'SERVICE_CHARGE_INCOME', debit: pos, memo: 'Tip adjustments (added, funded by the house)' }, pos);
  add({ accountKey: 'PAYROLL_PAYABLE', credit: payable, memo: 'Tips and service share owed to staff' }, payable);
  add({ accountKey: 'SERVICE_CHARGE_INCOME', credit: f.houseShare, memo: 'House share of the service charge' }, f.houseShare);
  add({ accountKey: 'SERVICE_CHARGE_INCOME', credit: neg, memo: 'Tip adjustments (deducted, back to the house)' }, neg);
  return lines;
}
