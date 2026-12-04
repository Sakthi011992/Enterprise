import {
  allocateOvertime,
  applyOvertime,
  buildDays,
  clockState,
  dayStatus,
  isValidClockAction,
  matchShift,
  withRosterOnlyDays,
} from './attendance-calc';
import { at, ev, shift, TZ } from './attendance-test-kit';

const GRACE = { lateGraceMinutes: 5, absentAfterMinutes: 15 };

describe('matchShift', () => {
  const evening = shift('evening', 's1', '2026-11-20', '16:00', '00:00');
  const late = shift('late', 's1', '2026-11-20', '19:00', '02:00');

  it('takes the shift whose start is nearest', () => {
    expect(matchShift([evening, late], at('18:52'))?.id).toBe('late');
    expect(matchShift([evening, late], at('16:40'))?.id).toBe('evening');
  });

  it('only matches within 4 hours of the start, either side', () => {
    expect(matchShift([late], at('15:00'))?.id).toBe('late'); // exactly 4 h early
    expect(matchShift([late], at('14:59'))).toBeNull();
    expect(matchShift([late], at('23:00'))?.id).toBe('late'); // exactly 4 h late
    expect(matchShift([late], at('23:30'))).toBeNull();
  });

  it('matches across midnight: a clock-in just after midnight belongs to the 23:00 shift of the day before', () => {
    const night = shift('night', 's1', '2026-11-20', '23:00', '05:00');
    expect(matchShift([night], at('00:30', '2026-11-21'))?.id).toBe('night');
  });

  it('never matches a cancelled shift', () => {
    expect(matchShift([{ ...late, status: 'CANCELLED' }], at('19:00'))).toBeNull();
  });
});

describe('clock sequence', () => {
  const e = (type: any, hhmm: string) => ev('s1', type, at(hhmm));

  it('follows IN, (BREAK_START, BREAK_END)*, OUT', () => {
    expect(clockState([])).toBe('OUT');
    expect(clockState([e('CLOCK_IN', '19:00')])).toBe('IN');
    expect(clockState([e('CLOCK_IN', '19:00'), e('BREAK_START', '21:00')])).toBe('BREAK');
    expect(clockState([e('CLOCK_IN', '19:00'), e('BREAK_START', '21:00'), e('BREAK_END', '21:30')])).toBe('IN');
    expect(clockState([e('CLOCK_IN', '19:00'), e('CLOCK_OUT', '23:00')])).toBe('OUT');
  });

  it('ignores voided events and stray ones', () => {
    expect(clockState([{ ...e('CLOCK_IN', '19:00'), voidedAt: at('19:05') }])).toBe('OUT');
    expect(clockState([e('CLOCK_OUT', '19:00'), e('BREAK_END', '19:01')])).toBe('OUT');
  });

  it('allows only the valid next action', () => {
    expect(isValidClockAction('OUT', 'IN')).toBe(true);
    expect(isValidClockAction('OUT', 'OUT')).toBe(false);
    expect(isValidClockAction('OUT', 'BREAK_START')).toBe(false);
    expect(isValidClockAction('IN', 'IN')).toBe(false);
    expect(isValidClockAction('IN', 'BREAK_START')).toBe(true);
    expect(isValidClockAction('IN', 'OUT')).toBe(true);
    expect(isValidClockAction('IN', 'BREAK_END')).toBe(false);
    expect(isValidClockAction('BREAK', 'BREAK_END')).toBe(true);
    expect(isValidClockAction('BREAK', 'OUT')).toBe(false);
    expect(isValidClockAction('BREAK', 'IN')).toBe(false);
  });
});

describe('buildDays (D-14: breaks deducted)', () => {
  const late = shift('late', 's1', '2026-11-20', '19:00', '02:00');
  const NOW = at('10:00', '2026-11-21');

  it('the exit test: 18:52 to 02:05 with a 30 min break is 7 h 13 m on site and 6 h 43 m worked', () => {
    const events = [
      ev('s1', 'CLOCK_IN', at('18:52'), { shiftId: 'late' }),
      ev('s1', 'BREAK_START', at('22:00'), { shiftId: 'late' }),
      ev('s1', 'BREAK_END', at('22:30'), { shiftId: 'late' }),
      ev('s1', 'CLOCK_OUT', at('02:05', '2026-11-21'), { shiftId: 'late' }),
    ];
    const [day] = applyOvertime(buildDays({ events, shifts: [late], tz: TZ, now: NOW }), 9, 48);
    expect(day.date).toBe('2026-11-20');
    expect(day.worked.workedMinutes).toBe(6 * 60 + 43);
    expect(day.worked.breakMinutes).toBe(30);
    expect(day.overtimeMinutes).toBe(0);
    expect(day.open).toBe(false);
    expect(day.edited).toBe(false);
  });

  it('puts events without a shift on the 05:00 business date, so a 02:05 clock-out stays on the evening', () => {
    const events = [ev('s1', 'CLOCK_IN', at('18:52')), ev('s1', 'CLOCK_OUT', at('02:05', '2026-11-21'))];
    const days = buildDays({ events, shifts: [], tz: TZ, now: NOW });
    expect(days).toHaveLength(1);
    expect(days[0].date).toBe('2026-11-20');
    expect(days[0].shift).toBeNull();
    expect(days[0].worked.workedMinutes).toBe(433);
  });

  it('flags a clock-in with no clock-out once shift end + 4 h has passed, and counts no time for it', () => {
    const events = [ev('s1', 'CLOCK_IN', at('19:00'), { shiftId: 'late' })];
    const open = buildDays({ events, shifts: [late], tz: TZ, now: at('05:00', '2026-11-21') })[0];
    expect(open.worked.missingClockOut).toBe(false);
    expect(open.open).toBe(true);
    const missing = buildDays({ events, shifts: [late], tz: TZ, now: at('06:30', '2026-11-21') })[0];
    expect(missing.worked.missingClockOut).toBe(true);
    expect(missing.worked.workedMinutes).toBe(0);
  });

  it('marks days with manager or voided events as edited, and ignores voided events in the time', () => {
    const events = [
      ev('s1', 'CLOCK_IN', at('19:00'), { shiftId: 'late' }),
      ev('s1', 'CLOCK_OUT', at('23:00'), { shiftId: 'late', voidedAt: at('09:00', '2026-11-21') }),
      ev('s1', 'CLOCK_OUT', at('23:30'), { shiftId: 'late', source: 'MANAGER', editedById: 'u-mgr', editReason: 'forgot' }),
    ];
    const [day] = buildDays({ events, shifts: [late], tz: TZ, now: NOW });
    expect(day.edited).toBe(true);
    expect(day.worked.workedMinutes).toBe(270);
  });

  it('keeps one record per staff member and date, with several sessions summed', () => {
    const events = [
      ev('s1', 'CLOCK_IN', at('12:00')),
      ev('s1', 'CLOCK_OUT', at('14:00')),
      ev('s1', 'CLOCK_IN', at('18:00')),
      ev('s1', 'CLOCK_OUT', at('22:00')),
      ev('s2', 'CLOCK_IN', at('18:00')),
    ];
    const days = buildDays({ events, shifts: [], tz: TZ, now: NOW });
    expect(days).toHaveLength(2);
    expect(days.find((d) => d.staffId === 's1')!.worked.workedMinutes).toBe(360);
  });

  it('withRosterOnlyDays adds rostered days without events but not cancelled ones or days already covered', () => {
    const fri = shift('a', 's2', '2026-11-20', '16:00', '00:00');
    const cancelled = shift('b', 's3', '2026-11-20', '16:00', '00:00', { status: 'CANCELLED' });
    const covered = buildDays({ events: [ev('s1', 'CLOCK_IN', at('18:52'), { shiftId: 'late' })], shifts: [late], tz: TZ, now: NOW });
    const all = withRosterOnlyDays(covered, [late, fri, cancelled]);
    expect(all.map((d) => d.staffId).sort()).toEqual(['s1', 's2']);
    expect(all.find((d) => d.staffId === 's2')!.events).toEqual([]);
  });
});

describe('overtime (D-5: the greater of daily and weekly, never both)', () => {
  const week = (hours: number[]) => hours.map((h, i) => ({ date: `2026-11-${16 + i}`, minutes: h * 60 }));
  const total = (m: Map<string, number>) => [...m.values()].reduce((a, b) => a + b, 0);

  it('daily overtime when only one day runs long', () => {
    const m = allocateOvertime(week([5, 5, 10, 5, 5]), 9, 48);
    expect(m.get('2026-11-18')).toBe(60);
    expect(total(m)).toBe(60);
  });

  it('weekly overtime when many ordinary days add up over 48 h, put on the last worked day', () => {
    const m = allocateOvertime(week([9, 9, 9, 9, 9, 9]), 9, 48); // 54 h, no day over 9 h
    expect(total(m)).toBe(6 * 60);
    expect(m.get('2026-11-21')).toBe(360);
    expect(m.get('2026-11-16')).toBe(0);
  });

  it('takes the larger of the two, not the sum', () => {
    // 10 h x 5 days = 50 h: daily excess 5 h, weekly excess 2 h -> 5 h
    const daily = allocateOvertime(week([10, 10, 10, 10, 10]), 9, 48);
    expect(total(daily)).toBe(300);
    // 12 h x 5 days = 60 h: daily excess 15 h, weekly excess 12 h -> 15 h
    expect(total(allocateOvertime(week([12, 12, 12, 12, 12]), 9, 48))).toBe(900);
    // 9.5 h x 6 days = 57 h: daily excess 3 h, weekly excess 9 h -> 9 h
    const weekly = allocateOvertime(week([9.5, 9.5, 9.5, 9.5, 9.5, 9.5]), 9, 48);
    expect(total(weekly)).toBe(540);
  });

  it('has none under both limits', () => {
    expect(total(allocateOvertime(week([8, 8, 8]), 9, 48))).toBe(0);
  });

  it('applyOvertime works per staff and per Monday-Sunday week', () => {
    const mk = (staffId: string, date: string, hours: number) => ({
      staffId, date, shift: null, events: [], overtimeMinutes: 0, edited: false, open: false,
      worked: { workedMinutes: hours * 60, breakMinutes: 0, firstIn: null, lastOut: null, missingClockOut: false, onBreak: false },
    });
    const days = [mk('a', '2026-11-22', 10), mk('a', '2026-11-23', 10), mk('b', '2026-11-22', 8)]; // Sunday, then next Monday
    applyOvertime(days, 9, 48);
    expect(days.map((d) => d.overtimeMinutes)).toEqual([60, 60, 0]);
  });
});

describe('dayStatus', () => {
  const late = shift('late', 's1', '2026-11-20', '19:00', '02:00');
  const day = (events: ReturnType<typeof ev>[], now: Date, sh: typeof late | null = late) => {
    const [d] = buildDays({ events, shifts: sh ? [sh] : [], tz: TZ, now });
    return d ?? { staffId: 's1', date: '2026-11-20', shift: sh, events: [], overtimeMinutes: 0, edited: false, open: false, worked: { workedMinutes: 0, breakMinutes: 0, firstIn: null, lastOut: null, missingClockOut: false, onBreak: false } };
  };

  it('is scheduled within the grace, late while waiting, absent at start + 15', () => {
    expect(dayStatus(day([], at('19:03')), at('19:03'), GRACE, false)).toEqual({ status: 'SCHEDULED', lateMinutes: 0 });
    expect(dayStatus(day([], at('19:10')), at('19:10'), GRACE, false)).toEqual({ status: 'LATE', lateMinutes: 10 });
    expect(dayStatus(day([], at('19:15')), at('19:15'), GRACE, false).status).toBe('ABSENT');
  });

  it('on time, late N min and on break', () => {
    const now = at('21:00');
    expect(dayStatus(day([ev('s1', 'CLOCK_IN', at('18:52'), { shiftId: 'late' })], now), now, GRACE, false)).toEqual({ status: 'ON_SHIFT', lateMinutes: 0 });
    expect(dayStatus(day([ev('s1', 'CLOCK_IN', at('19:14'), { shiftId: 'late' })], now), now, GRACE, false)).toEqual({ status: 'LATE', lateMinutes: 14 });
    const brk = [ev('s1', 'CLOCK_IN', at('18:52'), { shiftId: 'late' }), ev('s1', 'BREAK_START', at('20:50'), { shiftId: 'late' })];
    expect(dayStatus(day(brk, now), now, GRACE, false).status).toBe('ON_BREAK');
  });

  it('done after the clock-out, missing clock-out after end + 4 h, on leave without a clock-in', () => {
    const done = [ev('s1', 'CLOCK_IN', at('18:52'), { shiftId: 'late' }), ev('s1', 'CLOCK_OUT', at('02:05', '2026-11-21'), { shiftId: 'late' })];
    const now = at('08:00', '2026-11-21');
    expect(dayStatus(day(done, now), now, GRACE, false).status).toBe('DONE');
    const open = [ev('s1', 'CLOCK_IN', at('18:52'), { shiftId: 'late' })];
    expect(dayStatus(day(open, now), now, GRACE, false).status).toBe('MISSING_CLOCK_OUT');
    expect(dayStatus(day([], at('19:30')), at('19:30'), GRACE, true).status).toBe('ON_LEAVE');
  });

  it('derives a status for a day without a roster shift', () => {
    const now = at('21:00');
    expect(dayStatus(day([ev('s1', 'CLOCK_IN', at('18:00'))], now, null), now, GRACE, false).status).toBe('ON_SHIFT');
    const brk = [ev('s1', 'CLOCK_IN', at('18:00')), ev('s1', 'BREAK_START', at('20:45'))];
    expect(dayStatus(day(brk, now, null), now, GRACE, false).status).toBe('ON_BREAK');
    const done = [ev('s1', 'CLOCK_IN', at('18:00')), ev('s1', 'CLOCK_OUT', at('20:00'))];
    expect(dayStatus(day(done, now, null), now, GRACE, false).status).toBe('DONE');
    const missing = [ev('s1', 'CLOCK_IN', at('18:00'))];
    const later = at('12:00', '2026-11-21'); // 18:00 + 12 h + 4 h = 10:00 next day
    expect(dayStatus(day(missing, later, null), later, GRACE, false).status).toBe('MISSING_CLOCK_OUT');
  });
});
