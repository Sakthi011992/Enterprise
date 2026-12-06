import { Prisma } from '@prisma/client';
import { zonedInstant } from '../reservations/reservation-math';
import { addDays } from '../reservations/reservation-time';

/**
 * Pure staff & HR maths (docs/phase-8/PLAN.md 2.3). No I/O.
 *
 * Conventions: dates are outlet-local "YYYY-MM-DD" strings, instants are `Date`s, durations are whole minutes.
 * Money uses `Prisma.Decimal`.
 */

const D = Prisma.Decimal;
type DecimalValue = Prisma.Decimal | string | number;

const MIN_MS = 60_000;
const HOUR_MIN = 60;
const DAY_MIN = 1440;

/** A clock-in with no clock-out is flagged this long after the shift's end. */
export const MISSING_CLOCK_OUT_AFTER_MINUTES = 240;
/** Without a roster shift, a clock-in is assumed to belong to a shift this long. */
export const UNSCHEDULED_SHIFT_MINUTES = 12 * HOUR_MIN;

const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;
const HHMM = /^([01]\d|2[0-3]):([0-5]\d)$/;

const minutesBetween = (a: Date, b: Date) => (b.getTime() - a.getTime()) / MIN_MS;

// ---------------------------------------------------------------------------------------------------------------
// Dates and week helpers
// ---------------------------------------------------------------------------------------------------------------

/** Monday (ISO week start) of the week containing `isoDate`. */
export function mondayOf(isoDate: string): string {
  const [y, m, d] = isoDate.split('-').map(Number);
  const dow = new Date(Date.UTC(y, m - 1, d)).getUTCDay(); // 0 = Sunday
  return addDays(isoDate, -((dow + 6) % 7));
}

/** The seven dates of the week starting at `weekStart`. */
export function weekDates(weekStart: string): string[] {
  return Array.from({ length: 7 }, (_, i) => addDays(weekStart, i));
}

/** Inclusive list of dates from `from` to `to` (empty when `from` is after `to`). */
export function datesBetween(from: string, to: string): string[] {
  const out: string[] = [];
  for (let d = from; d <= to; d = addDays(d, 1)) out.push(d);
  return out;
}

/**
 * The leave year `isoDate` falls in, given the month the leave year starts (1 = January). A year starting in
 * April is named after the calendar year it starts in: 2026-02-10 with start month 4 is leave year 2025.
 */
export function leaveYearOf(isoDate: string, startMonth: number): number {
  const [y, m] = isoDate.split('-').map(Number);
  return m >= startMonth ? y : y - 1;
}

// ---------------------------------------------------------------------------------------------------------------
// Shifts
// ---------------------------------------------------------------------------------------------------------------

export interface Interval {
  startAt: Date;
  endAt: Date;
}

function parseTime(t: string): number {
  const m = HHMM.exec(t);
  if (!m) throw new Error(`Invalid time: ${t}`);
  return Number(m[1]) * HOUR_MIN + Number(m[2]);
}

/**
 * UTC instants of a shift on outlet-local `date` with outlet-local "HH:MM" times. An end at or before the start
 * means the next calendar day ("19:00" to "02:00", or "16:00" to "00:00"). The shift still belongs to `date`.
 * Wall-clock arithmetic goes through `zonedInstant`, so a DST change inside the shift is honoured.
 */
export function shiftInstants(date: string, startTime: string, endTime: string, tz: string): Interval {
  if (!ISO_DATE.test(date)) throw new Error(`Invalid date: ${date}`);
  const start = parseTime(startTime);
  let end = parseTime(endTime);
  if (end <= start) end += DAY_MIN;
  return { startAt: zonedInstant(date, start, tz), endAt: zonedInstant(date, end, tz) };
}

/** Half-open interval overlap: touching shifts (one ends when the next starts) do not overlap. */
export function overlaps(a: Interval, b: Interval): boolean {
  return a.startAt.getTime() < b.endAt.getTime() && b.startAt.getTime() < a.endAt.getTime();
}

export interface ScheduledShift extends Interval {
  breakMinutes: number;
  status?: string;
}

/** Scheduled minutes of the shifts minus their breaks (cancelled shifts are ignored). */
export function weekHours(shifts: readonly ScheduledShift[]): number {
  let total = 0;
  for (const s of shifts) {
    if (s.status === 'CANCELLED') continue;
    total += Math.max(0, Math.round(minutesBetween(s.startAt, s.endAt)) - s.breakMinutes);
  }
  return total;
}

// ---------------------------------------------------------------------------------------------------------------
// Attendance
// ---------------------------------------------------------------------------------------------------------------

export type AttendanceKind = 'CLOCK_IN' | 'BREAK_START' | 'BREAK_END' | 'CLOCK_OUT';

export interface AttendanceLike {
  type: AttendanceKind;
  at: Date;
  voidedAt?: Date | null;
}

export interface WorkedResult {
  workedMinutes: number;
  breakMinutes: number;
  firstIn: Date | null;
  lastOut: Date | null;
  missingClockOut: boolean;
  onBreak: boolean;
}

export interface WorkedOptions {
  /**
   * When true, recorded break minutes are subtracted from `workedMinutes` (unpaid breaks). Default false: the
   * clocked span counts, as in the exit test (clock in 18:52, out 02:05 with a 30 min break = 7 h 13 m worked);
   * `breakMinutes` is reported separately.
   */
  deductBreaks?: boolean;
}

/**
 * Worked time from a day's attendance events.
 *
 * - Voided events are ignored; the rest are processed in time order (ties keep input order).
 * - Valid order is IN, (BREAK_START, BREAK_END)*, OUT, repeated. Stray events are ignored: a second IN while in,
 *   a BREAK_START while out or already on break, a BREAK_END with no open break, an OUT while out.
 * - A CLOCK_OUT while on a break closes the break at the same instant.
 * - An open session (no OUT) counts up to `now` while it is not yet missing. Once `now` is past the shift's end
 *   plus 4 h (without a shift: the last clock-in plus 12 h plus 4 h) it is `missingClockOut` and contributes no
 *   time, because the real end is unknown.
 * - `onBreak` is true while a break is open in an open session.
 */
export function workedFromEvents(
  events: readonly AttendanceLike[],
  shift?: Interval | null,
  now: Date = new Date(),
  opts: WorkedOptions = {},
): WorkedResult {
  const { open: _open, ...result } = analyseEvents(events, shift, now, opts);
  return result;
}

/** `workedFromEvents` plus `open`: after the last valid event the person is clocked in (an IN with no OUT). */
function analyseEvents(
  events: readonly AttendanceLike[],
  shift: Interval | null | undefined,
  now: Date,
  opts: WorkedOptions,
): WorkedResult & { open: boolean } {
  const live = events
    .map((e, i) => ({ e, i }))
    .filter(({ e }) => !e.voidedAt)
    .sort((a, b) => a.e.at.getTime() - b.e.at.getTime() || a.i - b.i)
    .map(({ e }) => e);

  let worked = 0;
  let breaks = 0;
  let firstIn: Date | null = null;
  let lastOut: Date | null = null;
  let inAt: Date | null = null;
  let breakAt: Date | null = null;
  let sessionBreaks = 0;
  let lastIn: Date | null = null;

  const closeBreak = (at: Date) => {
    if (breakAt) {
      sessionBreaks += minutesBetween(breakAt, at);
      breakAt = null;
    }
  };
  const closeSession = (at: Date) => {
    closeBreak(at);
    const span = minutesBetween(inAt!, at);
    breaks += sessionBreaks;
    worked += opts.deductBreaks ? Math.max(0, span - sessionBreaks) : span;
    sessionBreaks = 0;
    inAt = null;
  };

  for (const ev of live) {
    switch (ev.type) {
      case 'CLOCK_IN':
        if (!inAt) {
          inAt = ev.at;
          lastIn = ev.at;
          if (!firstIn) firstIn = ev.at;
        }
        break;
      case 'BREAK_START':
        if (inAt && !breakAt) breakAt = ev.at;
        break;
      case 'BREAK_END':
        if (inAt && breakAt) closeBreak(ev.at);
        break;
      case 'CLOCK_OUT':
        if (inAt) {
          closeSession(ev.at);
          lastOut = ev.at;
        }
        break;
    }
  }

  const open = inAt !== null;
  let missingClockOut = false;
  let onBreak = false;
  if (inAt) {
    const refEnd = shift ? shift.endAt : new Date((lastIn as Date).getTime() + UNSCHEDULED_SHIFT_MINUTES * MIN_MS);
    const deadline = refEnd.getTime() + MISSING_CLOCK_OUT_AFTER_MINUTES * MIN_MS;
    if (now.getTime() > deadline) {
      missingClockOut = true;
      sessionBreaks = 0;
    } else {
      onBreak = breakAt !== null;
      const until = now.getTime() > (inAt as Date).getTime() ? now : (inAt as Date);
      closeSession(until);
    }
  }

  return {
    workedMinutes: Math.round(worked),
    breakMinutes: Math.round(breaks),
    firstIn,
    lastOut,
    missingClockOut,
    onBreak,
    open,
  };
}

export type AttendanceStatus =
  | 'SCHEDULED'
  | 'ON_SHIFT'
  | 'ON_BREAK'
  | 'LATE'
  | 'ABSENT'
  | 'DONE'
  | 'MISSING_CLOCK_OUT'
  | 'ON_LEAVE';

export interface AttendanceStatusResult {
  status: AttendanceStatus;
  /** Minutes late: the clock-in delay once clocked in, or the wait so far while not yet clocked in. 0 when not late. */
  lateMinutes: number;
}

export interface AttendanceStatusInput {
  shift: Interval;
  events: readonly AttendanceLike[];
  now: Date;
  /** Minutes after the shift start before a clock-in counts as late (default config 5). */
  lateGrace: number;
  /** Minutes after the shift start with no clock-in before the person is absent (default config 15). */
  absentAfter: number;
  /** Approved leave covers the shift's date. */
  onLeave?: boolean;
}

/**
 * Where one rostered shift stands.
 *
 * - Approved leave with no clock-in: ON_LEAVE.
 * - Clocked in: MISSING_CLOCK_OUT (see `workedFromEvents`), DONE (clocked out), ON_BREAK, LATE (clocked in more
 *   than `lateGrace` after the start, still on shift) or ON_SHIFT. `lateMinutes` is set whenever the clock-in was
 *   late, whatever the status.
 * - Not clocked in: SCHEDULED until `lateGrace` has passed, LATE (waiting, with minutes) until `absentAfter`, then
 *   ABSENT (including after the shift has ended).
 */
export function attendanceStatus(input: AttendanceStatusInput): AttendanceStatusResult {
  const { shift, events, now, lateGrace, absentAfter } = input;
  const w = analyseEvents(events, shift, now, {});
  const startMs = shift.startAt.getTime();

  if (!w.firstIn) {
    if (input.onLeave) return { status: 'ON_LEAVE', lateMinutes: 0 };
    const waited = (now.getTime() - startMs) / MIN_MS;
    if (waited >= absentAfter) return { status: 'ABSENT', lateMinutes: 0 };
    if (waited > lateGrace) return { status: 'LATE', lateMinutes: Math.floor(waited) };
    return { status: 'SCHEDULED', lateMinutes: 0 };
  }

  const delay = (w.firstIn.getTime() - startMs) / MIN_MS;
  const lateMinutes = delay > lateGrace ? Math.floor(delay) : 0;
  if (w.missingClockOut) return { status: 'MISSING_CLOCK_OUT', lateMinutes };
  if (w.lastOut && !w.open) return { status: 'DONE', lateMinutes };
  if (w.onBreak) return { status: 'ON_BREAK', lateMinutes };
  return { status: lateMinutes > 0 ? 'LATE' : 'ON_SHIFT', lateMinutes };
}

/**
 * Overtime minutes for a week: the greater of the daily overtime (sum over days of minutes above the daily limit)
 * and the weekly excess (total minutes above the weekly limit). Never both, so no double counting.
 */
export function overtime(input: { dailyMinutes: readonly number[]; dailyLimitH: number; weeklyLimitH: number }): number {
  const dailyLimit = input.dailyLimitH * HOUR_MIN;
  const weeklyLimit = input.weeklyLimitH * HOUR_MIN;
  let daily = 0;
  let total = 0;
  for (const m of input.dailyMinutes) {
    daily += Math.max(0, m - dailyLimit);
    total += m;
  }
  return Math.round(Math.max(daily, Math.max(0, total - weeklyLimit)));
}

// ---------------------------------------------------------------------------------------------------------------
// Leave
// ---------------------------------------------------------------------------------------------------------------

/**
 * Leave days from `from` to `to`, inclusive, as a Decimal (calendar days). `halfDay` makes a single-day request
 * 0.5; on a multi-day range it is an error (callers validate first).
 */
export function leaveDays(from: string, to: string, halfDay = false): Prisma.Decimal {
  if (!ISO_DATE.test(from) || !ISO_DATE.test(to)) throw new Error('Invalid leave dates');
  if (from > to) throw new Error('Leave ends before it starts');
  const days = datesBetween(from, to).length;
  if (halfDay) {
    if (days !== 1) throw new Error('A half day needs a single-day request');
    return new D('0.5');
  }
  return new D(days);
}

/** `available` = entitled + adjusted - approved; `afterPending` = available - pending. May go negative. */
export function leaveBalance(
  entitled: DecimalValue,
  adjusted: DecimalValue,
  approvedDays: DecimalValue,
  pendingDays: DecimalValue,
): { available: Prisma.Decimal; afterPending: Prisma.Decimal } {
  const available = new D(entitled).plus(adjusted).minus(approvedDays);
  return { available, afterPending: available.minus(pendingDays) };
}

export interface CoverageStaff {
  id: string;
  roleKey: string;
  active?: boolean;
}

export interface CoverageShift {
  staffId: string;
  /** Outlet-local date the shift belongs to. */
  date: string;
  status?: string;
}

export interface CoverageLeave {
  staffId: string;
  fromDate: string;
  toDate: string;
  status: string;
}

const onApprovedLeave = (staffId: string, date: string, leaves: readonly CoverageLeave[]) =>
  leaves.some((l) => l.staffId === staffId && l.status === 'APPROVED' && l.fromDate <= date && date <= l.toDate);

/**
 * Head count per role key who are rostered on `date` (a non-cancelled shift, active staff, counted once) and not
 * on approved leave that day.
 */
export function roleCoverage(
  date: string,
  shifts: readonly CoverageShift[],
  leaves: readonly CoverageLeave[],
  staff: readonly CoverageStaff[],
): Record<string, number> {
  const out: Record<string, number> = {};
  const rostered = new Set(shifts.filter((s) => s.date === date && s.status !== 'CANCELLED').map((s) => s.staffId));
  for (const s of staff) {
    if (s.active === false || !rostered.has(s.id) || onApprovedLeave(s.id, date, leaves)) continue;
    out[s.roleKey] = (out[s.roleKey] ?? 0) + 1;
  }
  return out;
}

export interface ClashRequest {
  staffId: string;
  fromDate: string;
  toDate: string;
}

export interface Clash {
  roleKey: string;
  /** People of the role still rostered that day, without the requester. */
  remaining: number;
  min: number;
  /** The worst day of the request (fewest remaining; the earliest on a tie). */
  date: string;
}

/**
 * The clash approving `request` would cause, or null. For each day of the request on which the requester is
 * rostered, count their role's rostered people who stay (other approved leave excluded, the requester removed);
 * a day clashes when that is below the role's `minPerDay`. Returns the worst day.
 */
export function clashFor(
  request: ClashRequest,
  shifts: readonly CoverageShift[],
  leaves: readonly CoverageLeave[],
  staff: readonly CoverageStaff[],
  roles: readonly { key: string; minPerDay: number }[],
): Clash | null {
  const me = staff.find((s) => s.id === request.staffId);
  const role = me ? roles.find((r) => r.key === me.roleKey) : undefined;
  if (!me || !role) return null;
  const withRequest: CoverageLeave[] = [
    ...leaves,
    { staffId: request.staffId, fromDate: request.fromDate, toDate: request.toDate, status: 'APPROVED' },
  ];
  let worst: Clash | null = null;
  for (const date of datesBetween(request.fromDate, request.toDate)) {
    const rosteredMe = shifts.some((s) => s.staffId === me.id && s.date === date && s.status !== 'CANCELLED');
    if (!rosteredMe) continue;
    const remaining = roleCoverage(date, shifts, withRequest, staff)[me.roleKey] ?? 0;
    if (remaining < role.minPerDay && (!worst || remaining < worst.remaining)) {
      worst = { roleKey: me.roleKey, remaining, min: role.minPerDay, date };
    }
  }
  return worst;
}

export interface CoverStaff {
  id: string;
  roleKey: string;
  active?: boolean;
  maxWeeklyHours: number;
}

export interface CoverShift extends Interval {
  id?: string;
  staffId: string;
  date: string;
  breakMinutes?: number;
  status?: string;
}

/**
 * Who can cover `shift`, best first. Candidates are active staff other than the shift's holder with the same role
 * as the holder, who are not rostered on the shift's date or in an overlapping shift, not on approved leave that
 * day, and stay within `maxWeeklyHours` once the shift is added. `weekly` maps staff id to scheduled minutes in the
 * shift's week (the shift itself excluded; missing = 0). Ranked by fewest hours this week, then input order.
 */
export function coverCandidates<T extends CoverStaff>(
  shift: CoverShift,
  staff: readonly T[],
  shifts: readonly CoverShift[],
  leaves: readonly CoverageLeave[],
  weekly: Readonly<Record<string, number>>,
): T[] {
  const holder = staff.find((s) => s.id === shift.staffId);
  if (!holder) return [];
  const extra = Math.max(0, Math.round(minutesBetween(shift.startAt, shift.endAt)) - (shift.breakMinutes ?? 0));
  const live = shifts.filter((s) => s.status !== 'CANCELLED' && s.id !== shift.id);
  return staff
    .map((s, i) => ({ s, i }))
    .filter(({ s }) => {
      if (s.id === holder.id || s.active === false || s.roleKey !== holder.roleKey) return false;
      if (live.some((x) => x.staffId === s.id && (x.date === shift.date || overlaps(x, shift)))) return false;
      if (onApprovedLeave(s.id, shift.date, leaves)) return false;
      return (weekly[s.id] ?? 0) + extra <= s.maxWeeklyHours * HOUR_MIN;
    })
    .sort((a, b) => (weekly[a.s.id] ?? 0) - (weekly[b.s.id] ?? 0) || a.i - b.i)
    .map(({ s }) => s);
}

// ---------------------------------------------------------------------------------------------------------------
// Tips
// ---------------------------------------------------------------------------------------------------------------

export type TipMethod = 'HOURS_X_POINTS' | 'EQUAL' | 'HOURS';

export interface TipLineInput {
  staffId: string;
  hours: DecimalValue;
  points: DecimalValue;
}

export interface TipSplitLine {
  staffId: string;
  /** Fraction 0 to 1, 4 dp (display; the amounts are what is exact). */
  share: Prisma.Decimal;
  amount: Prisma.Decimal;
}

const WEIGHT_SCALE = 1_000_000n;

function scaled(v: Prisma.Decimal): bigint {
  return BigInt(v.times(WEIGHT_SCALE.toString()).toDecimalPlaces(0, Prisma.Decimal.ROUND_HALF_UP).toFixed(0));
}

/**
 * Splits `pool` between staff. Weights: HOURS_X_POINTS = hours x points, HOURS = hours, EQUAL = 1 for everyone
 * who worked. Zero (or negative) hours always means zero share. Amounts are whole paise and sum to the pool
 * exactly: floor each exact share, then hand the leftover paise to the largest remainders (ties go to the earlier
 * line). With no weight at all every share and amount is zero (nothing can be split). The output keeps the input
 * order.
 */
export function splitTips(input: { pool: DecimalValue; lines: readonly TipLineInput[]; method: TipMethod }): TipSplitLine[] {
  const poolPaise = BigInt(new D(input.pool).times(100).toDecimalPlaces(0, Prisma.Decimal.ROUND_HALF_UP).toFixed(0));
  const weights = input.lines.map((l) => {
    const hours = new D(l.hours);
    if (hours.lte(0)) return 0n;
    if (input.method === 'EQUAL') return 1n;
    const w = input.method === 'HOURS' ? hours : hours.times(l.points);
    const s = scaled(w);
    return s > 0n ? s : 0n;
  });
  const total = weights.reduce((a, b) => a + b, 0n);
  if (total === 0n || poolPaise <= 0n) {
    return input.lines.map((l) => ({ staffId: l.staffId, share: new D(0), amount: new D(0) }));
  }
  const parts = weights.map((w, i) => ({ i, q: (poolPaise * w) / total, r: (poolPaise * w) % total, w }));
  let left = poolPaise - parts.reduce((a, p) => a + p.q, 0n);
  const order = parts.filter((p) => p.w > 0n).sort((a, b) => (a.r === b.r ? a.i - b.i : a.r > b.r ? -1 : 1));
  for (const p of order) {
    if (left <= 0n) break;
    p.q += 1n;
    left -= 1n;
  }
  return parts.map((p) => ({
    staffId: input.lines[p.i].staffId,
    share: new D(p.w.toString()).div(total.toString()).toDecimalPlaces(4, Prisma.Decimal.ROUND_HALF_UP),
    amount: new D(p.q.toString()).div(100),
  }));
}

// ---------------------------------------------------------------------------------------------------------------
// Labour cost and forecast
// ---------------------------------------------------------------------------------------------------------------

export interface ScheduledCost {
  minutes: number;
  hourlyCost: DecimalValue | null;
}

export interface LabourCost {
  /** Estimated cost of the staff that have an hourly cost, 2 dp. */
  cost: Prisma.Decimal;
  /** Cost as a percent of the forecast, 1 dp; null with no (or zero) forecast. */
  percent: number | null;
  /** Staff with scheduled time and no hourly cost: excluded from the cost. */
  uncostedStaff: number;
}

/** Labour cost estimate: scheduled hours x hourly cost against the forecast net sales. */
export function labourCost(input: { scheduled: readonly ScheduledCost[]; forecastSales: DecimalValue | null }): LabourCost {
  let cost = new D(0);
  let uncosted = 0;
  for (const s of input.scheduled) {
    if (s.hourlyCost === null || s.hourlyCost === undefined) {
      if (s.minutes > 0) uncosted += 1;
      continue;
    }
    cost = cost.plus(new D(s.hourlyCost).times(s.minutes).div(HOUR_MIN));
  }
  cost = cost.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);
  const forecast = input.forecastSales === null || input.forecastSales === undefined ? null : new D(input.forecastSales);
  const percent =
    forecast && forecast.gt(0)
      ? cost.div(forecast).times(100).toDecimalPlaces(1, Prisma.Decimal.ROUND_HALF_UP).toNumber()
      : null;
  return { cost, percent, uncostedStaff: uncosted };
}

/** `labourCost(...).percent`: a number with 1 dp, or null with no forecast. */
export function labourCostPercent(input: { scheduled: readonly ScheduledCost[]; forecastSales: DecimalValue | null }): number | null {
  return labourCost(input).percent;
}

/**
 * Forecast net sales per date: the average of the same weekday over the four weeks before it (d-7, d-14, d-21,
 * d-28). Weeks with no history row are left out of the average rather than counted as zero; several rows on one
 * date are summed. A date with no history in those weeks gets null. Rounded to 2 dp.
 */
export function forecastSales(
  history: readonly { date: string; net: DecimalValue }[],
  dates: readonly string[],
): Record<string, number | null> {
  const byDate = new Map<string, Prisma.Decimal>();
  for (const h of history) byDate.set(h.date, (byDate.get(h.date) ?? new D(0)).plus(h.net));
  const out: Record<string, number | null> = {};
  for (const date of dates) {
    const vals = [7, 14, 21, 28].map((n) => byDate.get(addDays(date, -n))).filter((v): v is Prisma.Decimal => v !== undefined);
    out[date] =
      vals.length === 0
        ? null
        : vals
            .reduce((a, b) => a.plus(b), new D(0))
            .div(vals.length)
            .toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP)
            .toNumber();
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------
// Payroll export
// ---------------------------------------------------------------------------------------------------------------

export interface PayrollStaff {
  staffId: string;
  name: string;
  roleKey: string;
  designation: string | null;
  outlet: string;
  /** Optional employee code for the payroll software. */
  employeeCode?: string | null;
}

export interface PayrollWorkedDay {
  staffId: string;
  date: string;
  workedMinutes: number;
  overtimeMinutes: number;
}

export interface PayrollLeaveDay {
  staffId: string;
  date: string;
  /** 1 or 0.5. */
  days: DecimalValue;
  paid: boolean;
}

export interface PayrollTip {
  staffId: string;
  /** Tips plus service-charge share, adjustments included. */
  amount: DecimalValue;
}

export interface PayrollRow {
  staffId: string;
  employeeCode: string;
  name: string;
  role: string;
  designation: string;
  outlet: string;
  periodDays: number;
  presentDays: number;
  absentDays: number;
  paidLeaveDays: number;
  unpaidLeaveDays: number;
  hours: number;
  overtimeHours: number;
  tipsAndService: number;
}

const round2 = (v: Prisma.Decimal) => v.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP).toNumber();

/**
 * One row per staff member for the period (sorted by name, then id). Present days are distinct dates with worked
 * time; absent days are rostered dates (`scheduled`) with no work and no leave; leave days are summed per paid and
 * unpaid. Hours and overtime are rounded to 2 dp. Only dates inside [from, to] count.
 */
export function payrollRows(input: {
  from: string;
  to: string;
  staff: readonly PayrollStaff[];
  worked: readonly PayrollWorkedDay[];
  scheduled: readonly { staffId: string; date: string }[];
  leave: readonly PayrollLeaveDay[];
  tips: readonly PayrollTip[];
}): PayrollRow[] {
  const { from, to } = input;
  const inside = (d: string) => d >= from && d <= to;
  const rows = input.staff.map((s): PayrollRow => {
    const worked = input.worked.filter((w) => w.staffId === s.staffId && inside(w.date));
    const presentDates = new Set(worked.filter((w) => w.workedMinutes > 0).map((w) => w.date));
    const leave = input.leave.filter((l) => l.staffId === s.staffId && inside(l.date));
    const leaveDates = new Set(leave.map((l) => l.date));
    const absentDates = new Set(
      input.scheduled.filter((x) => x.staffId === s.staffId && inside(x.date) && !presentDates.has(x.date) && !leaveDates.has(x.date)).map((x) => x.date),
    );
    const leaveSum = (paid: boolean) => leave.filter((l) => l.paid === paid).reduce((a, l) => a.plus(l.days), new D(0));
    const tips = input.tips.filter((t) => t.staffId === s.staffId).reduce((a, t) => a.plus(t.amount), new D(0));
    return {
      staffId: s.staffId,
      employeeCode: s.employeeCode ?? '',
      name: s.name,
      role: s.roleKey,
      designation: s.designation ?? '',
      outlet: s.outlet,
      periodDays: datesBetween(from, to).length,
      presentDays: presentDates.size,
      absentDays: absentDates.size,
      paidLeaveDays: leaveSum(true).toNumber(),
      unpaidLeaveDays: leaveSum(false).toNumber(),
      hours: round2(new D(worked.reduce((a, w) => a + w.workedMinutes, 0)).div(HOUR_MIN)),
      overtimeHours: round2(new D(worked.reduce((a, w) => a + w.overtimeMinutes, 0)).div(HOUR_MIN)),
      tipsAndService: round2(tips),
    };
  });
  return rows.sort((a, b) => a.name.localeCompare(b.name) || a.staffId.localeCompare(b.staffId));
}

export type CsvCell = string | number | null | undefined;

export interface CsvColumn<R> {
  header: string;
  value: (row: R) => CsvCell;
}

const csvCell = (v: CsvCell): string => {
  if (v === null || v === undefined) return '';
  const s = typeof v === 'number' ? String(v) : v;
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
};

/** RFC 4180 CSV: header row, CRLF line ends, a trailing CRLF; cells with commas, quotes or newlines are quoted. */
export function toCsv<R>(rows: readonly R[], columns: readonly CsvColumn<R>[]): string {
  const lines = [columns.map((c) => csvCell(c.header)).join(',')];
  for (const r of rows) lines.push(columns.map((c) => csvCell(c.value(r))).join(','));
  return lines.join('\r\n') + '\r\n';
}

/** Generic Excel sheet / CSV layout. */
export const PAYROLL_GENERIC_COLUMNS: readonly CsvColumn<PayrollRow>[] = [
  { header: 'Employee code', value: (r) => r.employeeCode },
  { header: 'Name', value: (r) => r.name },
  { header: 'Role', value: (r) => r.role },
  { header: 'Designation', value: (r) => r.designation },
  { header: 'Outlet', value: (r) => r.outlet },
  { header: 'Days in period', value: (r) => r.periodDays },
  { header: 'Days present', value: (r) => r.presentDays },
  { header: 'Days absent', value: (r) => r.absentDays },
  { header: 'Paid leave days', value: (r) => r.paidLeaveDays },
  { header: 'Unpaid leave days', value: (r) => r.unpaidLeaveDays },
  { header: 'Hours worked', value: (r) => r.hours },
  { header: 'Overtime hours', value: (r) => r.overtimeHours },
  { header: 'Tips & service share', value: (r) => r.tipsAndService },
];

/**
 * Zoho Payroll bulk-import layout (one row per employee). Best-effort column names; confirm against the
 * customer's Zoho Payroll import template.
 */
export const PAYROLL_ZOHO_COLUMNS: readonly CsvColumn<PayrollRow>[] = [
  { header: 'Employee ID', value: (r) => r.employeeCode || r.staffId },
  { header: 'Employee Name', value: (r) => r.name },
  { header: 'Present Days', value: (r) => r.presentDays },
  { header: 'Absent Days', value: (r) => r.absentDays },
  { header: 'Paid Leave Days', value: (r) => r.paidLeaveDays },
  { header: 'Unpaid Leave Days', value: (r) => r.unpaidLeaveDays },
  { header: 'Overtime Hours', value: (r) => r.overtimeHours },
  { header: 'Tips & Service Share', value: (r) => r.tipsAndService },
];

/** One line of the Tally attendance-import CSV (Employee, Attendance/Production Type, Value). */
export interface TallyAttendanceLine {
  date: string;
  employee: string;
  type: string;
  value: number;
}

/** Tally attendance types, in the order they are written per employee. Best-effort; mirror the company's masters. */
export const TALLY_ATTENDANCE_TYPES = {
  present: 'Present',
  absent: 'Absent',
  paidLeave: 'Leave with Pay',
  unpaidLeave: 'Leave without Pay',
  overtime: 'Overtime',
  tips: 'Tips & Service Share',
} as const;

export const PAYROLL_TALLY_COLUMNS: readonly CsvColumn<TallyAttendanceLine>[] = [
  { header: 'Date', value: (l) => l.date },
  { header: 'Employee Name', value: (l) => l.employee },
  { header: 'Attendance/Production Type', value: (l) => l.type },
  { header: 'Value', value: (l) => l.value },
];

/**
 * Tally attendance lines for `rows`: per employee, present, absent, paid and unpaid leave (days), overtime
 * (hours) and tips (amount); zero values are skipped. Dated at the last day of the period as DD-MM-YYYY.
 */
export function tallyLines(rows: readonly PayrollRow[], periodEnd: string): TallyAttendanceLine[] {
  const [y, m, d] = periodEnd.split('-');
  const date = `${d}-${m}-${y}`;
  const out: TallyAttendanceLine[] = [];
  for (const r of rows) {
    const values: [string, number][] = [
      [TALLY_ATTENDANCE_TYPES.present, r.presentDays],
      [TALLY_ATTENDANCE_TYPES.absent, r.absentDays],
      [TALLY_ATTENDANCE_TYPES.paidLeave, r.paidLeaveDays],
      [TALLY_ATTENDANCE_TYPES.unpaidLeave, r.unpaidLeaveDays],
      [TALLY_ATTENDANCE_TYPES.overtime, r.overtimeHours],
      [TALLY_ATTENDANCE_TYPES.tips, r.tipsAndService],
    ];
    for (const [type, value] of values) if (value !== 0) out.push({ date, employee: r.name, type, value });
  }
  return out;
}
