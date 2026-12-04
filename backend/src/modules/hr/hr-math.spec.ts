import { Prisma } from '@prisma/client';
import {
  AttendanceLike,
  PAYROLL_GENERIC_COLUMNS,
  PAYROLL_TALLY_COLUMNS,
  PAYROLL_ZOHO_COLUMNS,
  PayrollRow,
  attendanceStatus,
  clashFor,
  coverCandidates,
  datesBetween,
  forecastSales,
  labourCost,
  labourCostPercent,
  leaveBalance,
  leaveDays,
  leaveYearOf,
  mondayOf,
  overlaps,
  overtime,
  payrollRows,
  roleCoverage,
  shiftInstants,
  splitTips,
  tallyLines,
  toCsv,
  weekDates,
  weekHours,
  workedFromEvents,
} from './hr-math';

const IST = 'Asia/Kolkata';
const NY = 'America/New_York';
const d = (iso: string) => new Date(iso);
const iso = (x: Date) => x.toISOString();
const dec = (x: Prisma.Decimal) => x.toFixed(2);

// IST is UTC+05:30: 19:00 IST on 21 Nov is 13:30Z.
const ev = (type: AttendanceLike['type'], at: string, voided = false): AttendanceLike => ({
  type,
  at: d(at),
  voidedAt: voided ? d('2026-11-22T00:00:00Z') : null,
});

describe('week and date helpers', () => {
  it('mondayOf finds the Monday for every weekday', () => {
    expect(mondayOf('2026-11-16')).toBe('2026-11-16'); // Monday
    expect(mondayOf('2026-11-20')).toBe('2026-11-16'); // Friday
    expect(mondayOf('2026-11-22')).toBe('2026-11-16'); // Sunday
    expect(mondayOf('2026-11-23')).toBe('2026-11-23'); // next Monday
    expect(mondayOf('2027-01-01')).toBe('2026-12-28'); // across the year end
  });

  it('weekDates and datesBetween', () => {
    expect(weekDates('2026-11-16')).toEqual([
      '2026-11-16', '2026-11-17', '2026-11-18', '2026-11-19', '2026-11-20', '2026-11-21', '2026-11-22',
    ]);
    expect(datesBetween('2026-11-29', '2026-12-02')).toEqual(['2026-11-29', '2026-11-30', '2026-12-01', '2026-12-02']);
    expect(datesBetween('2026-11-30', '2026-11-30')).toEqual(['2026-11-30']);
    expect(datesBetween('2026-12-01', '2026-11-30')).toEqual([]);
  });

  it('leaveYearOf follows the configured start month', () => {
    expect(leaveYearOf('2026-11-30', 1)).toBe(2026);
    expect(leaveYearOf('2026-01-01', 1)).toBe(2026);
    expect(leaveYearOf('2026-02-10', 4)).toBe(2025);
    expect(leaveYearOf('2026-04-01', 4)).toBe(2026);
    expect(leaveYearOf('2026-12-31', 4)).toBe(2026);
  });
});

describe('shiftInstants', () => {
  it('Evening 16:00 to 00:00 IST ends the next day', () => {
    const s = shiftInstants('2026-11-17', '16:00', '00:00', IST);
    expect(iso(s.startAt)).toBe('2026-11-17T10:30:00.000Z');
    expect(iso(s.endAt)).toBe('2026-11-17T18:30:00.000Z');
  });

  it('Late 19:00 to 02:00 IST (overnight)', () => {
    const s = shiftInstants('2026-11-21', '19:00', '02:00', IST);
    expect(iso(s.startAt)).toBe('2026-11-21T13:30:00.000Z');
    expect(iso(s.endAt)).toBe('2026-11-21T20:30:00.000Z');
  });

  it('a same-day shift stays on the day and has no DST in IST', () => {
    const s = shiftInstants('2026-03-08', '09:00', '17:30', IST);
    expect(iso(s.startAt)).toBe('2026-03-08T03:30:00.000Z');
    expect(iso(s.endAt)).toBe('2026-03-08T12:00:00.000Z');
  });

  it('an end equal to the start means 24 hours', () => {
    const s = shiftInstants('2026-11-17', '08:00', '08:00', IST);
    expect(s.endAt.getTime() - s.startAt.getTime()).toBe(24 * 3600_000);
  });

  it('honours DST in a non-IST zone (New York): 9 h on fall-back night, 7 h on spring-forward night', () => {
    // the clocks go back at 02:00 on Sunday 1 Nov: 22:00 EDT on Saturday to 06:00 EST is nine hours
    const fall = shiftInstants('2026-10-31', '22:00', '06:00', NY);
    expect(iso(fall.startAt)).toBe('2026-11-01T02:00:00.000Z');
    expect(iso(fall.endAt)).toBe('2026-11-01T11:00:00.000Z');
    const spring = shiftInstants('2026-03-07', '22:00', '06:00', NY);
    expect(iso(spring.startAt)).toBe('2026-03-08T03:00:00.000Z');
    expect(iso(spring.endAt)).toBe('2026-03-08T10:00:00.000Z');
  });

  it('rejects bad input', () => {
    expect(() => shiftInstants('2026-11-17', '25:00', '02:00', IST)).toThrow('Invalid time');
    expect(() => shiftInstants('2026-11-17', '16:00', '9am', IST)).toThrow('Invalid time');
    expect(() => shiftInstants('17-11-2026', '16:00', '20:00', IST)).toThrow('Invalid date');
  });
});

describe('overlaps and weekHours', () => {
  const a = { startAt: d('2026-11-17T10:00:00Z'), endAt: d('2026-11-17T14:00:00Z') };
  it('half-open intervals', () => {
    expect(overlaps(a, { startAt: d('2026-11-17T13:59:00Z'), endAt: d('2026-11-17T16:00:00Z') })).toBe(true);
    expect(overlaps(a, { startAt: d('2026-11-17T14:00:00Z'), endAt: d('2026-11-17T16:00:00Z') })).toBe(false); // touching
    expect(overlaps(a, { startAt: d('2026-11-17T06:00:00Z'), endAt: d('2026-11-17T10:00:00Z') })).toBe(false);
    expect(overlaps(a, { startAt: d('2026-11-17T11:00:00Z'), endAt: d('2026-11-17T12:00:00Z') })).toBe(true); // inside
    expect(overlaps({ startAt: d('2026-11-17T11:00:00Z'), endAt: d('2026-11-17T12:00:00Z') }, a)).toBe(true); // contains
  });

  it('weekHours subtracts breaks and skips cancelled shifts', () => {
    const evening = { ...shiftInstants('2026-11-17', '16:00', '00:00', IST), breakMinutes: 30 };
    const late = { ...shiftInstants('2026-11-18', '19:00', '02:00', IST), breakMinutes: 30 };
    const gone = { ...shiftInstants('2026-11-19', '19:00', '02:00', IST), breakMinutes: 30, status: 'CANCELLED' };
    expect(weekHours([evening, late, gone])).toBe(450 + 390);
    expect(weekHours([])).toBe(0);
    // a break longer than the shift never goes negative
    expect(weekHours([{ startAt: d('2026-11-17T10:00:00Z'), endAt: d('2026-11-17T10:20:00Z'), breakMinutes: 30 }])).toBe(0);
  });
});

describe('workedFromEvents', () => {
  const shift = shiftInstants('2026-11-21', '19:00', '02:00', IST);
  const NOW = d('2026-11-22T22:00:00Z'); // long after the shift

  it('the exit-test shift: in 18:52, 30 min break, out 02:05 = 7 h 13 m', () => {
    const r = workedFromEvents(
      [
        ev('CLOCK_IN', '2026-11-21T13:22:00Z'),
        ev('BREAK_START', '2026-11-21T16:00:00Z'),
        ev('BREAK_END', '2026-11-21T16:30:00Z'),
        ev('CLOCK_OUT', '2026-11-21T20:35:00Z'),
      ],
      shift,
      NOW,
    );
    expect(r.workedMinutes).toBe(433);
    expect(r.breakMinutes).toBe(30);
    expect(iso(r.firstIn!)).toBe('2026-11-21T13:22:00.000Z');
    expect(iso(r.lastOut!)).toBe('2026-11-21T20:35:00.000Z');
    expect(r.missingClockOut).toBe(false);
    expect(r.onBreak).toBe(false);
  });

  it('deductBreaks takes the breaks off the worked time', () => {
    const r = workedFromEvents(
      [
        ev('CLOCK_IN', '2026-11-21T13:22:00Z'),
        ev('BREAK_START', '2026-11-21T16:00:00Z'),
        ev('BREAK_END', '2026-11-21T16:30:00Z'),
        ev('CLOCK_OUT', '2026-11-21T20:35:00Z'),
      ],
      shift,
      NOW,
      { deductBreaks: true },
    );
    expect(r.workedMinutes).toBe(403);
    expect(r.breakMinutes).toBe(30);
  });

  it('sorts events by time and ignores voided ones', () => {
    const r = workedFromEvents(
      [
        ev('CLOCK_OUT', '2026-11-21T20:30:00Z'),
        ev('CLOCK_IN', '2026-11-21T13:00:00Z', true), // voided: replaced by the manager's 13:30
        ev('CLOCK_IN', '2026-11-21T13:30:00Z'),
      ],
      shift,
      NOW,
    );
    expect(r.workedMinutes).toBe(420);
    expect(iso(r.firstIn!)).toBe('2026-11-21T13:30:00.000Z');
  });

  it('keeps input order for events at the same instant', () => {
    const t = '2026-11-21T13:30:00Z';
    const r = workedFromEvents([ev('CLOCK_IN', t), ev('CLOCK_OUT', t), ev('CLOCK_IN', t), ev('CLOCK_OUT', '2026-11-21T14:30:00Z')], shift, NOW);
    expect(r.workedMinutes).toBe(60);
  });

  it('ignores stray events: duplicate IN, orphan BREAK_END, BREAK_START while out, OUT while out', () => {
    const r = workedFromEvents(
      [
        ev('BREAK_START', '2026-11-21T13:00:00Z'), // not clocked in
        ev('CLOCK_OUT', '2026-11-21T13:10:00Z'), // not clocked in
        ev('CLOCK_IN', '2026-11-21T13:30:00Z'),
        ev('CLOCK_IN', '2026-11-21T13:40:00Z'), // duplicate
        ev('BREAK_END', '2026-11-21T14:00:00Z'), // no open break
        ev('BREAK_START', '2026-11-21T15:00:00Z'),
        ev('BREAK_START', '2026-11-21T15:10:00Z'), // already on break
        ev('BREAK_END', '2026-11-21T15:20:00Z'),
        ev('CLOCK_OUT', '2026-11-21T17:30:00Z'),
        ev('CLOCK_OUT', '2026-11-21T18:00:00Z'), // already out
      ],
      shift,
      NOW,
    );
    expect(r.workedMinutes).toBe(240);
    expect(r.breakMinutes).toBe(20);
    expect(iso(r.lastOut!)).toBe('2026-11-21T17:30:00.000Z');
  });

  it('a CLOCK_OUT while on a break closes the break', () => {
    const r = workedFromEvents(
      [ev('CLOCK_IN', '2026-11-21T13:30:00Z'), ev('BREAK_START', '2026-11-21T17:00:00Z'), ev('CLOCK_OUT', '2026-11-21T17:15:00Z')],
      shift,
      NOW,
    );
    expect(r.workedMinutes).toBe(225);
    expect(r.breakMinutes).toBe(15);
    expect(r.onBreak).toBe(false);
  });

  it('adds up two sessions in one day', () => {
    const r = workedFromEvents(
      [
        ev('CLOCK_IN', '2026-11-21T13:30:00Z'),
        ev('CLOCK_OUT', '2026-11-21T15:30:00Z'),
        ev('CLOCK_IN', '2026-11-21T16:30:00Z'),
        ev('CLOCK_OUT', '2026-11-21T18:00:00Z'),
      ],
      shift,
      NOW,
    );
    expect(r.workedMinutes).toBe(210);
    expect(iso(r.firstIn!)).toBe('2026-11-21T13:30:00.000Z');
    expect(iso(r.lastOut!)).toBe('2026-11-21T18:00:00.000Z');
  });

  it('an open session counts up to now while it is not yet missing, and reports an open break', () => {
    const r = workedFromEvents(
      [ev('CLOCK_IN', '2026-11-21T13:30:00Z'), ev('BREAK_START', '2026-11-21T15:00:00Z')],
      shift,
      d('2026-11-21T15:30:00Z'),
    );
    expect(r.workedMinutes).toBe(120);
    expect(r.breakMinutes).toBe(30);
    expect(r.onBreak).toBe(true);
    expect(r.missingClockOut).toBe(false);
    expect(r.lastOut).toBeNull();
  });

  it('a now before the clock-in adds nothing', () => {
    const r = workedFromEvents([ev('CLOCK_IN', '2026-11-21T13:30:00Z')], shift, d('2026-11-21T13:00:00Z'));
    expect(r.workedMinutes).toBe(0);
  });

  it('missing clock-out: flagged once the shift end + 4 h has passed, and counts no time', () => {
    const events = [ev('CLOCK_IN', '2026-11-21T13:30:00Z'), ev('BREAK_START', '2026-11-21T15:00:00Z')];
    // shift ends 20:30Z; the deadline is 00:30Z on the 22nd
    const atDeadline = workedFromEvents(events, shift, d('2026-11-22T00:30:00Z'));
    expect(atDeadline.missingClockOut).toBe(false);
    const after = workedFromEvents(events, shift, d('2026-11-22T00:31:00Z'));
    expect(after.missingClockOut).toBe(true);
    expect(after.workedMinutes).toBe(0);
    expect(after.breakMinutes).toBe(0);
    expect(after.onBreak).toBe(false);
    expect(iso(after.firstIn!)).toBe('2026-11-21T13:30:00.000Z');
  });

  it('without a shift the deadline is 12 h + 4 h after the last clock-in', () => {
    const events = [ev('CLOCK_IN', '2026-11-21T10:00:00Z')];
    expect(workedFromEvents(events, null, d('2026-11-22T02:00:00Z')).missingClockOut).toBe(false);
    expect(workedFromEvents(events, undefined, d('2026-11-22T02:01:00Z')).missingClockOut).toBe(true);
  });

  it('a closed session earlier in the day is kept when a later one is missing its clock-out', () => {
    const r = workedFromEvents(
      [ev('CLOCK_IN', '2026-11-21T13:30:00Z'), ev('CLOCK_OUT', '2026-11-21T14:30:00Z'), ev('CLOCK_IN', '2026-11-21T15:00:00Z')],
      shift,
      d('2026-11-23T00:00:00Z'),
    );
    expect(r.workedMinutes).toBe(60);
    expect(r.missingClockOut).toBe(true);
  });

  it('no events', () => {
    expect(workedFromEvents([], shift, NOW)).toEqual({
      workedMinutes: 0,
      breakMinutes: 0,
      firstIn: null,
      lastOut: null,
      missingClockOut: false,
      onBreak: false,
    });
  });

  it('defaults now to the current time', () => {
    const r = workedFromEvents([ev('CLOCK_IN', '2020-01-01T10:00:00Z'), ev('CLOCK_OUT', '2020-01-01T11:00:00Z')]);
    expect(r.workedMinutes).toBe(60);
  });
});

describe('attendanceStatus', () => {
  const late = shiftInstants('2026-11-21', '19:00', '02:00', IST); // 13:30Z to 20:30Z
  const evening = shiftInstants('2026-11-21', '16:00', '00:00', IST); // 10:30Z to 18:30Z
  const base = { lateGrace: 5, absentAfter: 15 };
  const st = (shift: typeof late, events: AttendanceLike[], now: string, extra: { onLeave?: boolean } = {}) =>
    attendanceStatus({ shift, events, now: d(now), ...base, ...extra });

  it('not clocked in: SCHEDULED, then LATE with minutes, then ABSENT', () => {
    expect(st(late, [], '2026-11-21T12:00:00Z')).toEqual({ status: 'SCHEDULED', lateMinutes: 0 });
    expect(st(late, [], '2026-11-21T13:35:00Z')).toEqual({ status: 'SCHEDULED', lateMinutes: 0 }); // exactly the grace
    expect(st(late, [], '2026-11-21T13:36:00Z')).toEqual({ status: 'LATE', lateMinutes: 6 });
    expect(st(late, [], '2026-11-21T13:44:00Z')).toEqual({ status: 'LATE', lateMinutes: 14 });
    expect(st(late, [], '2026-11-21T13:45:00Z')).toEqual({ status: 'ABSENT', lateMinutes: 0 });
    expect(st(late, [], '2026-11-22T05:00:00Z')).toEqual({ status: 'ABSENT', lateMinutes: 0 }); // long after
  });

  it("Ravi: no clock-in by 16:15 is Absent for a 16:00 shift", () => {
    expect(st(evening, [], '2026-11-21T10:45:00Z')).toEqual({ status: 'ABSENT', lateMinutes: 0 });
  });

  it('on leave without a clock-in', () => {
    expect(st(late, [], '2026-11-21T14:30:00Z', { onLeave: true })).toEqual({ status: 'ON_LEAVE', lateMinutes: 0 });
    // a clock-in on a leave day still reads as attendance
    expect(st(late, [ev('CLOCK_IN', '2026-11-21T13:30:00Z')], '2026-11-21T14:30:00Z', { onLeave: true }).status).toBe('ON_SHIFT');
  });

  it("Meera clocks in at 18:52 (early): ON_SHIFT, 0 late", () => {
    expect(st(late, [ev('CLOCK_IN', '2026-11-21T13:22:00Z')], '2026-11-21T14:00:00Z')).toEqual({ status: 'ON_SHIFT', lateMinutes: 0 });
  });

  it("Arun clocks in at 19:14: LATE 14 min", () => {
    expect(st(late, [ev('CLOCK_IN', '2026-11-21T13:44:00Z')], '2026-11-21T14:00:00Z')).toEqual({ status: 'LATE', lateMinutes: 14 });
  });

  it('a clock-in exactly at the grace is on time', () => {
    expect(st(late, [ev('CLOCK_IN', '2026-11-21T13:35:00Z')], '2026-11-21T14:00:00Z')).toEqual({ status: 'ON_SHIFT', lateMinutes: 0 });
  });

  it('on a break (late or not)', () => {
    const events = [ev('CLOCK_IN', '2026-11-21T13:22:00Z'), ev('BREAK_START', '2026-11-21T15:00:00Z')];
    expect(st(late, events, '2026-11-21T15:10:00Z')).toEqual({ status: 'ON_BREAK', lateMinutes: 0 });
    const lateEvents = [ev('CLOCK_IN', '2026-11-21T13:50:00Z'), ev('BREAK_START', '2026-11-21T15:00:00Z')];
    expect(st(late, lateEvents, '2026-11-21T15:10:00Z')).toEqual({ status: 'ON_BREAK', lateMinutes: 20 });
  });

  it('DONE after the clock-out keeps the late minutes; a later open IN is not done', () => {
    const done = [ev('CLOCK_IN', '2026-11-21T13:44:00Z'), ev('CLOCK_OUT', '2026-11-21T20:35:00Z')];
    expect(st(late, done, '2026-11-21T21:00:00Z')).toEqual({ status: 'DONE', lateMinutes: 14 });
    const reopened = [...done, ev('CLOCK_IN', '2026-11-21T20:40:00Z')];
    expect(st(late, reopened, '2026-11-21T20:50:00Z').status).toBe('LATE'); // open again, and the first IN was late
  });

  it('MISSING_CLOCK_OUT four hours after the shift end', () => {
    const events = [ev('CLOCK_IN', '2026-11-21T13:22:00Z')];
    expect(st(late, events, '2026-11-22T00:30:00Z').status).toBe('ON_SHIFT');
    expect(st(late, events, '2026-11-22T00:31:00Z')).toEqual({ status: 'MISSING_CLOCK_OUT', lateMinutes: 0 });
  });

  it('ignores voided events', () => {
    const events = [ev('CLOCK_IN', '2026-11-21T13:22:00Z', true)];
    expect(st(late, events, '2026-11-21T13:36:00Z')).toEqual({ status: 'LATE', lateMinutes: 6 });
  });
});

describe('overtime', () => {
  const h = (n: number) => n * 60;
  it('daily overtime when the week stays under the weekly limit', () => {
    expect(overtime({ dailyMinutes: [h(10), h(10), h(9), h(8)], dailyLimitH: 9, weeklyLimitH: 48 })).toBe(120);
  });
  it('weekly excess when no single day is over the daily limit', () => {
    expect(overtime({ dailyMinutes: Array(7).fill(h(8)), dailyLimitH: 9, weeklyLimitH: 48 })).toBe(h(8));
  });
  it('is the greater of the two, never the sum', () => {
    // 6 x 9.5 h = 57 h: daily 6 x 30 = 180 min; weekly 57 - 48 = 9 h = 540 min
    expect(overtime({ dailyMinutes: Array(6).fill(h(9.5)), dailyLimitH: 9, weeklyLimitH: 48 })).toBe(540);
    // 4 x 12 h = 48 h: weekly 0; daily 4 x 3 h = 720
    expect(overtime({ dailyMinutes: Array(4).fill(h(12)), dailyLimitH: 9, weeklyLimitH: 48 })).toBe(720);
  });
  it('is zero for no work or a light week', () => {
    expect(overtime({ dailyMinutes: [], dailyLimitH: 9, weeklyLimitH: 48 })).toBe(0);
    expect(overtime({ dailyMinutes: [h(7), h(8)], dailyLimitH: 9, weeklyLimitH: 48 })).toBe(0);
  });
});

describe('leave maths', () => {
  it('leaveDays counts inclusive calendar days, half days for a single day', () => {
    expect(dec(leaveDays('2026-11-30', '2026-11-30'))).toBe('1.00');
    expect(dec(leaveDays('2026-11-28', '2026-12-02'))).toBe('5.00');
    expect(dec(leaveDays('2026-11-30', '2026-11-30', true))).toBe('0.50');
  });
  it('leaveDays rejects bad ranges', () => {
    expect(() => leaveDays('2026-12-02', '2026-12-01')).toThrow('ends before');
    expect(() => leaveDays('2026-12-01', '2026-12-02', true)).toThrow('single-day');
    expect(() => leaveDays('01-12-2026', '2026-12-02')).toThrow('Invalid');
  });
  it('leaveBalance: 6 -> 5 after Meera\'s casual day is approved; pending reduces afterPending', () => {
    const before = leaveBalance(8, 0, 2, 1);
    expect(dec(before.available)).toBe('6.00');
    expect(dec(before.afterPending)).toBe('5.00');
    const after = leaveBalance(8, 0, 3, 0);
    expect(dec(after.available)).toBe('5.00');
    expect(dec(after.afterPending)).toBe('5.00');
  });
  it('leaveBalance handles adjustments, halves and going negative', () => {
    expect(dec(leaveBalance('6.0', '-1.5', '0.5', '0').available)).toBe('4.00');
    expect(dec(leaveBalance(2, 0, 2, 1.5).afterPending)).toBe('-1.50');
  });
});

describe('coverage and clashes', () => {
  const staff = [
    { id: 'meera', roleKey: 'bartender' },
    { id: 'bar2', roleKey: 'bartender' },
    { id: 'bar3', roleKey: 'bartender', active: false },
    { id: 'arun', roleKey: 'captain' },
    { id: 'ravi', roleKey: 'cashier' },
  ];
  const roles = [
    { key: 'bartender', minPerDay: 2 },
    { key: 'captain', minPerDay: 1 },
    { key: 'cashier', minPerDay: 1 },
  ];
  const sh = (staffId: string, date: string, status?: string) => ({ staffId, date, status });
  const shifts = [
    sh('meera', '2026-11-30'),
    sh('bar2', '2026-11-30'),
    sh('bar3', '2026-11-30'), // inactive, not counted
    sh('arun', '2026-11-30'),
    sh('meera', '2026-12-01'),
    sh('bar2', '2026-12-01'),
    sh('meera', '2026-12-02'),
    sh('bar2', '2026-12-02', 'CANCELLED'),
  ];
  const leave = (staffId: string, from: string, to: string, status = 'APPROVED') => ({ staffId, fromDate: from, toDate: to, status });

  it('roleCoverage counts rostered, active, not-on-leave staff once per role', () => {
    expect(roleCoverage('2026-11-30', shifts, [], staff)).toEqual({ bartender: 2, captain: 1 });
    expect(roleCoverage('2026-11-30', [...shifts, sh('meera', '2026-11-30')], [], staff)).toEqual({ bartender: 2, captain: 1 }); // duplicate shift
    expect(roleCoverage('2026-11-30', shifts, [leave('bar2', '2026-11-29', '2026-11-30')], staff)).toEqual({ bartender: 1, captain: 1 });
    expect(roleCoverage('2026-11-30', shifts, [leave('bar2', '2026-11-30', '2026-11-30', 'PENDING')], staff)).toEqual({ bartender: 2, captain: 1 });
    expect(roleCoverage('2026-12-02', shifts, [], staff)).toEqual({ bartender: 1 }); // the cancelled shift does not count
    expect(roleCoverage('2026-12-05', shifts, [], staff)).toEqual({});
  });

  it('Match night: Meera on leave leaves 1 bartender against a minimum of 2', () => {
    const clash = clashFor({ staffId: 'meera', fromDate: '2026-11-30', toDate: '2026-11-30' }, shifts, [], staff, roles);
    expect(clash).toEqual({ roleKey: 'bartender', remaining: 1, min: 2, date: '2026-11-30' });
  });

  it('no clash when enough people remain, or the requester is not rostered those days', () => {
    expect(clashFor({ staffId: 'arun', fromDate: '2026-11-30', toDate: '2026-11-30' }, shifts, [], staff, roles)).toEqual({
      roleKey: 'captain', remaining: 0, min: 1, date: '2026-11-30',
    });
    expect(clashFor({ staffId: 'ravi', fromDate: '2026-11-30', toDate: '2026-11-30' }, shifts, [], staff, roles)).toBeNull(); // not rostered
    const three = [...shifts, sh('bar3', '2026-12-01')];
    const staffActive = staff.map((s) => ({ ...s, active: true }));
    expect(clashFor({ staffId: 'meera', fromDate: '2026-12-01', toDate: '2026-12-01' }, three, [], staffActive, roles)).toBeNull();
  });

  it('returns the worst day of a multi-day request (earliest on ties)', () => {
    // 30 Nov: 1 bartender left; 1 Dec: 1 left; 2 Dec: 0 left (bar2 cancelled, so Meera alone)
    const c = clashFor({ staffId: 'meera', fromDate: '2026-11-30', toDate: '2026-12-02' }, shifts, [], staff, roles);
    expect(c).toEqual({ roleKey: 'bartender', remaining: 0, min: 2, date: '2026-12-02' });
    const tie = clashFor({ staffId: 'meera', fromDate: '2026-11-30', toDate: '2026-12-01' }, shifts, [], staff, roles);
    expect(tie!.date).toBe('2026-11-30');
  });

  it("other people's approved leave counts against the day, pending leave does not", () => {
    const req = { staffId: 'meera', fromDate: '2026-12-01', toDate: '2026-12-01' };
    expect(clashFor(req, shifts, [leave('bar2', '2026-12-01', '2026-12-01')], staff, roles)!.remaining).toBe(0);
    expect(clashFor(req, shifts, [leave('bar2', '2026-12-01', '2026-12-01', 'PENDING')], staff, roles)!.remaining).toBe(1);
  });

  it('returns null for an unknown requester or a role with no rule', () => {
    expect(clashFor({ staffId: 'nobody', fromDate: '2026-11-30', toDate: '2026-11-30' }, shifts, [], staff, roles)).toBeNull();
    expect(clashFor({ staffId: 'meera', fromDate: '2026-11-30', toDate: '2026-11-30' }, shifts, [], staff, [])).toBeNull();
  });
});

describe('coverCandidates', () => {
  const night = (date: string, a: string, b: string) => ({ ...shiftInstants(date, a, b, IST), breakMinutes: 30, date });
  const raviShift = { id: 'rs', staffId: 'ravi', ...night('2026-11-21', '16:00', '00:00') };
  const staff = [
    { id: 'ravi', roleKey: 'cashier', maxWeeklyHours: 48, name: 'Ravi' },
    { id: 'lena', roleKey: 'cashier', maxWeeklyHours: 48, name: 'Lena' },
    { id: 'zed', roleKey: 'cashier', maxWeeklyHours: 48, name: 'Zed' },
    { id: 'amy', roleKey: 'cashier', maxWeeklyHours: 48, name: 'Amy' },
    { id: 'meera', roleKey: 'bartender', maxWeeklyHours: 48, name: 'Meera' },
  ];
  const ids = (xs: { id: string }[]) => xs.map((x) => x.id);

  it('suggests Lena: same role, not rostered, no leave, under the limit', () => {
    const shifts = [raviShift, { id: 'a', staffId: 'meera', ...night('2026-11-21', '19:00', '02:00') }];
    expect(ids(coverCandidates(raviShift, staff.slice(0, 2).concat(staff[4]), shifts, [], { ravi: 0, lena: 0 }))).toEqual(['lena']);
  });

  it('excludes the holder, other roles, inactive staff, people already rostered, overlapping or on leave', () => {
    const inactive = [...staff, { id: 'old', roleKey: 'cashier', maxWeeklyHours: 48, active: false }];
    const shifts = [
      raviShift,
      { id: 'z', staffId: 'zed', ...night('2026-11-21', '10:00', '14:00') }, // same date, no overlap: still rostered that day
      { id: 'prev', staffId: 'amy', ...night('2026-11-20', '19:00', '23:00') }, // other day, fine
    ];
    const leaves = [{ staffId: 'amy', fromDate: '2026-11-21', toDate: '2026-11-21', status: 'APPROVED' }];
    expect(ids(coverCandidates(raviShift, inactive, shifts, leaves, {}))).toEqual(['lena']);
    // pending leave does not block
    const pending = [{ staffId: 'amy', fromDate: '2026-11-21', toDate: '2026-11-21', status: 'PENDING' }];
    expect(ids(coverCandidates(raviShift, inactive, shifts, pending, {}))).toEqual(['lena', 'amy']);
  });

  it('excludes a person whose shift on the previous date runs into this one', () => {
    const spill = { id: 'sp', staffId: 'lena', ...night('2026-11-20', '19:00', '02:00') }; // ends 02:00 on the 21st, no overlap with 16:00
    const clash = { id: 'cl', staffId: 'zed', ...night('2026-11-20', '18:00', '20:00'), date: '2026-11-20' };
    const wide = { ...raviShift, ...shiftInstants('2026-11-20', '19:00', '02:00', IST) }; // Ravi covering the Late shift
    const out = coverCandidates({ ...wide, date: '2026-11-21' }, staff, [wide, spill, clash], [], {});
    // lena's own shift overlaps wide (19:00-02:00 on the 20th), zed's 18:00-20:00 overlaps too
    expect(ids(out)).toEqual(['amy']);
  });

  it('ignores cancelled shifts and the shift itself', () => {
    const shifts = [raviShift, { id: 'c', staffId: 'lena', status: 'CANCELLED', ...night('2026-11-21', '16:00', '00:00') }];
    expect(ids(coverCandidates(raviShift, staff, shifts, [], {}))).toEqual(['lena', 'zed', 'amy']);
  });

  it('enforces maxWeeklyHours after adding the shift and ranks by fewest hours', () => {
    // the shift is 7.5 h net (450 min)
    const weekly = { lena: 40 * 60, zed: 5 * 60, amy: 40 * 60 + 30 + 1 };
    const out = coverCandidates(raviShift, staff, [raviShift], [], weekly);
    // lena 2400 + 450 = 2850 <= 2880 ok; amy 2431 + 450 = 2881 > 2880 out; zed first (fewest)
    expect(ids(out)).toEqual(['zed', 'lena']);
  });

  it('keeps input order on equal hours and returns the original objects', () => {
    const out = coverCandidates(raviShift, staff, [raviShift], [], {});
    expect(ids(out)).toEqual(['lena', 'zed', 'amy']);
    expect(out[0]).toBe(staff[1]);
  });

  it('returns nothing for an unknown holder', () => {
    expect(coverCandidates({ ...raviShift, staffId: 'ghost' }, staff, [], [], {})).toEqual([]);
  });

  it('treats a missing breakMinutes as no break', () => {
    const noBreak = { staffId: 'ravi', ...shiftInstants('2026-11-21', '16:00', '00:00', IST), date: '2026-11-21' };
    expect(ids(coverCandidates(noBreak, staff, [], [], { lena: 40 * 60 }))).toEqual(['zed', 'amy', 'lena']); // 2400 + 480 = 2880 fits
  });
});

describe('splitTips', () => {
  const sum = (xs: { amount: Prisma.Decimal }[]) => xs.reduce((a, x) => a.plus(x.amount), new Prisma.Decimal(0));
  const amounts = (xs: { amount: Prisma.Decimal }[]) => xs.map((x) => dec(x.amount));

  it('the exit-test pool 43,732 splits to the paisa by hours x points', () => {
    const lines = [
      { staffId: 'meera', hours: 46, points: 1.2 },
      { staffId: 'arun', hours: 44.5, points: 1.3 },
      { staffId: 'priya', hours: 40, points: 1 },
      { staffId: 'daniel', hours: 41.75, points: 1.2 },
      { staffId: 'ravi', hours: 38.25, points: 1 },
      { staffId: 'lena', hours: 7.2167, points: 1 },
    ];
    const out = splitTips({ pool: '43732.00', lines, method: 'HOURS_X_POINTS' });
    expect(dec(sum(out))).toBe('43732.00');
    expect(out.map((o) => o.staffId)).toEqual(lines.map((l) => l.staffId));
    // weights 55.2, 57.85, 40, 50.1, 38.25, 7.2167 = 248.6167
    expect(out[0].share.toFixed(4)).toBe('0.2220');
    expect(Number(out[0].amount)).toBeGreaterThan(9709);
    expect(Number(out[0].amount)).toBeLessThan(9710.5);
  });

  it('largest remainder: 100 / 3 equal shares gives 33.34, 33.33, 33.33', () => {
    const out = splitTips({ pool: 100, lines: [1, 2, 3].map((n) => ({ staffId: `s${n}`, hours: 8, points: 1 })), method: 'HOURS' });
    expect(amounts(out)).toEqual(['33.34', '33.33', '33.33']);
    expect(out[0].share.toFixed(4)).toBe('0.3333');
  });

  it('the leftover paise go to the largest remainders, not just the first lines', () => {
    // weights 1, 1, 1, 4 over 0.10 (10 paise): exact 1.428.., 1.428.., 1.428.., 5.714.. -> floor 1,1,1,5 (8) + 2
    // remainders .4286, .4286, .4286, .7143: the 4-weight line is first in the queue, then the earliest of the ties
    const out = splitTips({
      pool: '0.10',
      lines: [
        { staffId: 'a', hours: 1, points: 1 },
        { staffId: 'b', hours: 1, points: 1 },
        { staffId: 'c', hours: 1, points: 1 },
        { staffId: 'd', hours: 4, points: 1 },
      ],
      method: 'HOURS',
    });
    expect(amounts(out)).toEqual(['0.02', '0.01', '0.01', '0.06']);
    expect(dec(sum(out))).toBe('0.10');
  });

  it('a single paisa goes to the first of equal lines', () => {
    const out = splitTips({ pool: '0.01', lines: ['a', 'b', 'c'].map((staffId) => ({ staffId, hours: 3, points: 1 })), method: 'EQUAL' });
    expect(amounts(out)).toEqual(['0.01', '0.00', '0.00']);
  });

  it('EQUAL ignores hours and points but not zero hours; HOURS ignores points', () => {
    const lines = [
      { staffId: 'a', hours: 10, points: 1.3 },
      { staffId: 'b', hours: 2, points: 1 },
      { staffId: 'c', hours: 0, points: 1.2 },
    ];
    expect(amounts(splitTips({ pool: 1000, lines, method: 'EQUAL' }))).toEqual(['500.00', '500.00', '0.00']);
    expect(amounts(splitTips({ pool: 1200, lines, method: 'HOURS' }))).toEqual(['1000.00', '200.00', '0.00']);
    expect(amounts(splitTips({ pool: 1200, lines, method: 'HOURS_X_POINTS' }))).toEqual(['1040.00', '160.00', '0.00']);
  });

  it('zero or negative hours mean zero share', () => {
    const out = splitTips({
      pool: 500,
      lines: [
        { staffId: 'a', hours: 0, points: 1 },
        { staffId: 'b', hours: -3, points: 1 },
        { staffId: 'c', hours: 5, points: 1 },
      ],
      method: 'HOURS_X_POINTS',
    });
    expect(amounts(out)).toEqual(['0.00', '0.00', '500.00']);
    expect(out[0].share.toFixed(4)).toBe('0.0000');
    expect(out[2].share.toFixed(4)).toBe('1.0000');
  });

  it('with no weight (nobody worked, or zero points) or no lines nothing is split', () => {
    expect(amounts(splitTips({ pool: 500, lines: [{ staffId: 'a', hours: 0, points: 1 }], method: 'HOURS' }))).toEqual(['0.00']);
    expect(amounts(splitTips({ pool: 500, lines: [{ staffId: 'a', hours: 5, points: 0 }], method: 'HOURS_X_POINTS' }))).toEqual(['0.00']);
    expect(splitTips({ pool: 500, lines: [], method: 'EQUAL' })).toEqual([]);
  });

  it('a zero or negative pool gives zeros', () => {
    const lines = [{ staffId: 'a', hours: 5, points: 1 }];
    expect(amounts(splitTips({ pool: 0, lines, method: 'HOURS' }))).toEqual(['0.00']);
    expect(amounts(splitTips({ pool: -10, lines, method: 'HOURS' }))).toEqual(['0.00']);
  });

  it('rounds a pool with sub-paisa digits half up before splitting', () => {
    const out = splitTips({ pool: '10.005', lines: [{ staffId: 'a', hours: 1, points: 1 }, { staffId: 'b', hours: 1, points: 1 }], method: 'HOURS' });
    expect(dec(sum(out))).toBe('10.01');
    expect(amounts(out)).toEqual(['5.01', '5.00']);
  });

  it('always sums exactly to the pool (many awkward cases)', () => {
    let seed = 12345;
    const rnd = () => {
      seed = (seed * 1103515245 + 12345) % 2147483648;
      return seed / 2147483648;
    };
    for (let n = 0; n < 300; n++) {
      const count = 1 + Math.floor(rnd() * 12);
      const lines = Array.from({ length: count }, (_, i) => ({
        staffId: `s${i}`,
        hours: rnd() < 0.15 ? 0 : Math.round(rnd() * 6000) / 100,
        points: [1, 1.2, 1.3, 0.85][Math.floor(rnd() * 4)],
      }));
      const pool = (Math.round(rnd() * 5_000_000) / 100).toFixed(2);
      const out = splitTips({ pool, lines, method: (['HOURS_X_POINTS', 'EQUAL', 'HOURS'] as const)[n % 3] });
      const weighted = out.some((o) => o.amount.gt(0));
      if (weighted) expect(dec(sum(out))).toBe(Number(pool).toFixed(2));
      for (const o of out) expect(o.amount.gte(0)).toBe(true);
    }
  });
});

describe('labour cost and forecast', () => {
  it('computes cost and percent of the forecast, 1 dp', () => {
    const r = labourCost({
      scheduled: [
        { minutes: 450, hourlyCost: 200 }, // 1500
        { minutes: 390, hourlyCost: '180.50' }, // 1173.25
        { minutes: 480, hourlyCost: null },
        { minutes: 0, hourlyCost: null }, // not scheduled: not counted as uncosted
      ],
      forecastSales: 14658,
    });
    expect(dec(r.cost)).toBe('2673.25');
    expect(r.percent).toBe(18.2);
    expect(r.uncostedStaff).toBe(1);
  });

  it('labourCostPercent is null with no forecast, a zero forecast or nothing costed', () => {
    const scheduled = [{ minutes: 60, hourlyCost: 100 }];
    expect(labourCostPercent({ scheduled, forecastSales: null })).toBeNull();
    expect(labourCostPercent({ scheduled, forecastSales: 0 })).toBeNull();
    expect(labourCostPercent({ scheduled, forecastSales: 1000 })).toBe(10);
    expect(labourCostPercent({ scheduled: [{ minutes: 60, hourlyCost: null }], forecastSales: 1000 })).toBe(0);
    expect(labourCost({ scheduled: [], forecastSales: undefined as any }).percent).toBeNull();
  });

  it('forecastSales averages the same weekday over the previous four weeks', () => {
    const history = [
      { date: '2026-11-20', net: 10000 }, // Fridays before 2026-11-27
      { date: '2026-11-13', net: 12000 },
      { date: '2026-11-06', net: 11000 },
      { date: '2026-10-30', net: 9000 },
      { date: '2026-10-23', net: 99999 }, // five weeks back: ignored
      { date: '2026-11-21', net: 5000 }, // a Saturday
    ];
    const out = forecastSales(history, ['2026-11-27', '2026-11-28']);
    expect(out['2026-11-27']).toBe(10500);
    expect(out['2026-11-28']).toBe(5000); // only 21 Nov (7 days back) has history for that Saturday
  });

  it('forecastSales leaves missing weeks out, sums rows of a date, rounds to 2 dp, and null without history', () => {
    const out = forecastSales(
      [
        { date: '2026-11-20', net: '100.00' },
        { date: '2026-11-20', net: '50.00' }, // two rows, one date = 150
        { date: '2026-11-06', net: '100.01' },
      ],
      ['2026-11-27', '2026-12-30'],
    );
    expect(out['2026-11-27']).toBe(125.01); // (150 + 100.01) / 2 = 125.005 -> half up
    expect(out['2026-12-30']).toBeNull();
  });
});

describe('payroll export', () => {
  const staff = [
    { staffId: 's2', name: 'Meera', roleKey: 'bartender', designation: 'Bartender', outlet: 'Main', employeeCode: 'E02' },
    { staffId: 's1', name: 'Arun', roleKey: 'captain', designation: null, outlet: 'Main' },
    { staffId: 's3', name: 'Priya, M', roleKey: 'manager', designation: 'Manager "GM"', outlet: 'Main' },
  ];
  const rows = payrollRows({
    from: '2026-11-01',
    to: '2026-11-30',
    staff,
    worked: [
      { staffId: 's2', date: '2026-11-03', workedMinutes: 433, overtimeMinutes: 0 },
      { staffId: 's2', date: '2026-11-04', workedMinutes: 600, overtimeMinutes: 60 },
      { staffId: 's2', date: '2026-11-04', workedMinutes: 30, overtimeMinutes: 0 }, // same date again: one present day
      { staffId: 's2', date: '2026-12-01', workedMinutes: 480, overtimeMinutes: 30 }, // outside the period
      { staffId: 's1', date: '2026-11-03', workedMinutes: 0, overtimeMinutes: 0 }, // no time: not present
    ],
    scheduled: [
      { staffId: 's2', date: '2026-11-03' },
      { staffId: 's2', date: '2026-11-05' }, // absent
      { staffId: 's2', date: '2026-11-06' }, // on leave
      { staffId: 's1', date: '2026-11-03' }, // absent (0 minutes worked)
      { staffId: 's1', date: '2026-11-03' }, // duplicate row, one day
      { staffId: 's1', date: '2026-12-02' }, // outside
    ],
    leave: [
      { staffId: 's2', date: '2026-11-06', days: 1, paid: true },
      { staffId: 's2', date: '2026-11-07', days: 0.5, paid: false },
      { staffId: 's2', date: '2026-12-07', days: 1, paid: true }, // outside
    ],
    tips: [
      { staffId: 's2', amount: '3420.00' },
      { staffId: 's2', amount: '100.005' },
    ],
  });

  it('builds one row per staff member sorted by name', () => {
    expect(rows.map((r) => r.name)).toEqual(['Arun', 'Meera', 'Priya, M']);
    const meera = rows[1];
    expect(meera).toEqual({
      staffId: 's2',
      employeeCode: 'E02',
      name: 'Meera',
      role: 'bartender',
      designation: 'Bartender',
      outlet: 'Main',
      periodDays: 30,
      presentDays: 2,
      absentDays: 1,
      paidLeaveDays: 1,
      unpaidLeaveDays: 0.5,
      hours: 17.72, // 1063 min / 60 = 17.7167
      overtimeHours: 1,
      tipsAndService: 3520.01,
    });
    expect(rows[0]).toMatchObject({ staffId: 's1', employeeCode: '', designation: '', presentDays: 0, absentDays: 1, hours: 0, tipsAndService: 0 });
    expect(rows[2]).toMatchObject({ presentDays: 0, absentDays: 0 });
  });

  it('sorts equal names by id', () => {
    const r = payrollRows({
      from: '2026-11-01',
      to: '2026-11-01',
      staff: [
        { staffId: 'b', name: 'Sam', roleKey: 'waiter', designation: null, outlet: 'M' },
        { staffId: 'a', name: 'Sam', roleKey: 'waiter', designation: null, outlet: 'M' },
      ],
      worked: [],
      scheduled: [],
      leave: [],
      tips: [],
    });
    expect(r.map((x) => x.staffId)).toEqual(['a', 'b']);
  });

  it('toCsv quotes cells with commas, quotes and newlines, and uses CRLF', () => {
    const csv = toCsv(rows, PAYROLL_GENERIC_COLUMNS);
    const lines = csv.split('\r\n');
    expect(lines[0]).toBe(
      'Employee code,Name,Role,Designation,Outlet,Days in period,Days present,Days absent,Paid leave days,Unpaid leave days,Hours worked,Overtime hours,Tips & service share',
    );
    expect(lines[2]).toBe('E02,Meera,bartender,Bartender,Main,30,2,1,1,0.5,17.72,1,3520.01');
    expect(lines[3]).toBe(',"Priya, M",manager,"Manager ""GM""",Main,30,0,0,0,0,0,0,0');
    expect(lines[4]).toBe('');
    expect(csv.endsWith('\r\n')).toBe(true);
  });

  it('toCsv handles nulls, newlines and empty input', () => {
    const cols = [
      { header: 'a', value: (r: { a: string | null }) => r.a },
      { header: 'b', value: () => undefined },
    ];
    expect(toCsv([{ a: 'x\ny' }, { a: null }], cols)).toBe('a,b\r\n"x\ny",\r\n,\r\n');
    expect(toCsv([], cols)).toBe('a,b\r\n');
  });

  it('Zoho layout', () => {
    const csv = toCsv(rows, PAYROLL_ZOHO_COLUMNS).split('\r\n');
    expect(csv[0]).toBe('Employee ID,Employee Name,Present Days,Absent Days,Paid Leave Days,Unpaid Leave Days,Overtime Hours,Tips & Service Share');
    expect(csv[1]).toBe('s1,Arun,0,1,0,0,0,0'); // no employee code: falls back to the staff id
    expect(csv[2]).toBe('E02,Meera,2,1,1,0.5,1,3520.01');
  });

  it('Tally attendance layout skips zero values and dates at the period end', () => {
    const lines = tallyLines(rows, '2026-11-30');
    expect(lines.filter((l) => l.employee === 'Arun')).toEqual([{ date: '30-11-2026', employee: 'Arun', type: 'Absent', value: 1 }]);
    expect(lines.filter((l) => l.employee === 'Meera').map((l) => [l.type, l.value])).toEqual([
      ['Present', 2],
      ['Absent', 1],
      ['Leave with Pay', 1],
      ['Leave without Pay', 0.5],
      ['Overtime', 1],
      ['Tips & Service Share', 3520.01],
    ]);
    const csv = toCsv(tallyLines(rows.slice(0, 1), '2026-11-30'), PAYROLL_TALLY_COLUMNS);
    expect(csv).toBe('Date,Employee Name,Attendance/Production Type,Value\r\n30-11-2026,Arun,Absent,1\r\n');
  });

  it('PayrollRow type is what the columns read', () => {
    const r: PayrollRow = rows[0];
    expect(PAYROLL_GENERIC_COLUMNS.length).toBe(13);
    expect(PAYROLL_GENERIC_COLUMNS[1].value(r)).toBe('Arun');
  });
});
