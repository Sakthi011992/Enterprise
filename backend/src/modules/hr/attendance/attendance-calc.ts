import { businessDateFor } from '../../../common/pricing/business-date';
import {
  attendanceStatus,
  AttendanceKind,
  AttendanceStatus,
  mondayOf,
  overtime,
  workedFromEvents,
  WorkedResult,
} from '../hr-math';

/**
 * Pure attendance calculations shared by the attendance, tips and payroll services (Phase 8 H-C). No I/O.
 *
 * D-14: worked time is the clocked span minus the breaks actually taken, so every caller here passes
 * `deductBreaks: true`.
 */

export const MATCH_WINDOW_MINUTES = 240;
const MIN_MS = 60_000;

export interface CalcEvent {
  id: string;
  staffId: string;
  shiftId: string | null;
  type: AttendanceKind;
  at: Date;
  voidedAt: Date | null;
  source?: string;
  editedById?: string | null;
  editReason?: string | null;
}

export interface CalcShift {
  id: string;
  staffId: string;
  /** Outlet-local date the shift belongs to (overnight shifts: the start date). */
  date: string;
  startAt: Date;
  endAt: Date;
  breakMinutes: number;
  status?: string;
}

export interface DayRecord {
  staffId: string;
  /** Outlet-local business date (the shift's date when matched; else the 05:00 cut-over date of the event). */
  date: string;
  shift: CalcShift | null;
  events: CalcEvent[];
  worked: WorkedResult;
  overtimeMinutes: number;
  /** Any event in the day was entered by a manager or voided by an edit. */
  edited: boolean;
  /** The last live event leaves the person clocked in (an IN, or a break end). */
  open: boolean;
}

// ---------------------------------------------------------------------------------------------------------------
// Shift matching and the clock sequence
// ---------------------------------------------------------------------------------------------------------------

/** The roster shift whose start is nearest to `at`, within +-4 h (across midnight too); cancelled shifts never match. */
export function matchShift<S extends { startAt: Date; status?: string }>(shifts: readonly S[], at: Date, windowMinutes = MATCH_WINDOW_MINUTES): S | null {
  let best: S | null = null;
  let bestGap = Infinity;
  for (const s of shifts) {
    if (s.status === 'CANCELLED') continue;
    const gap = Math.abs(s.startAt.getTime() - at.getTime());
    if (gap <= windowMinutes * MIN_MS && gap < bestGap) {
      best = s;
      bestGap = gap;
    }
  }
  return best;
}

export type ClockState = 'OUT' | 'IN' | 'BREAK';
export type ClockAction = 'IN' | 'OUT' | 'BREAK_START' | 'BREAK_END';

const live = <E extends { voidedAt: Date | null; at: Date }>(events: readonly E[]) =>
  events
    .map((e, i) => ({ e, i }))
    .filter(({ e }) => !e.voidedAt)
    .sort((a, b) => a.e.at.getTime() - b.e.at.getTime() || a.i - b.i)
    .map(({ e }) => e);

/** Where the staff member stands after the (non-voided) events: OUT, IN or on a BREAK. Stray events are ignored. */
export function clockState(events: readonly Pick<CalcEvent, 'type' | 'at' | 'voidedAt'>[]): ClockState {
  let state: ClockState = 'OUT';
  for (const e of live(events)) {
    if (e.type === 'CLOCK_IN' && state === 'OUT') state = 'IN';
    else if (e.type === 'BREAK_START' && state === 'IN') state = 'BREAK';
    else if (e.type === 'BREAK_END' && state === 'BREAK') state = 'IN';
    else if (e.type === 'CLOCK_OUT' && state === 'IN') state = 'OUT';
  }
  return state;
}

/** Valid order: IN, (BREAK_START, BREAK_END)*, OUT. */
export function isValidClockAction(state: ClockState, action: ClockAction): boolean {
  switch (action) {
    case 'IN':
      return state === 'OUT';
    case 'BREAK_START':
    case 'OUT':
      return state === 'IN';
    case 'BREAK_END':
      return state === 'BREAK';
  }
}

export const EVENT_TYPE_OF: Record<ClockAction, AttendanceKind> = {
  IN: 'CLOCK_IN',
  OUT: 'CLOCK_OUT',
  BREAK_START: 'BREAK_START',
  BREAK_END: 'BREAK_END',
};

// ---------------------------------------------------------------------------------------------------------------
// Days
// ---------------------------------------------------------------------------------------------------------------

const keyOf = (staffId: string, date: string) => `${staffId}|${date}`;

/**
 * Groups events into (staff, day) records. A matched event belongs to its shift's date, an unmatched one to the
 * 05:00 cut-over business date of its time (so a 02:05 clock-out still falls on the evening it belongs to).
 * Worked time deducts breaks taken (D-14).
 */
export function buildDays(input: { events: readonly CalcEvent[]; shifts: readonly CalcShift[]; tz: string; now: Date }): DayRecord[] {
  const shiftById = new Map(input.shifts.map((s) => [s.id, s]));
  const groups = new Map<string, { staffId: string; date: string; events: CalcEvent[]; shift: CalcShift | null }>();
  for (const e of input.events) {
    const shift = e.shiftId ? shiftById.get(e.shiftId) ?? null : null;
    const date = shift?.date ?? businessDateFor(e.at, input.tz);
    const key = keyOf(e.staffId, date);
    let g = groups.get(key);
    if (!g) {
      g = { staffId: e.staffId, date, events: [], shift: null };
      groups.set(key, g);
    }
    g.events.push(e);
    if (shift && (!g.shift || shift.startAt < g.shift.startAt)) g.shift = shift;
  }
  // A shift of that staff and date with no matched event still gives the day its roster shift.
  for (const s of input.shifts) {
    if (s.status === 'CANCELLED') continue;
    const g = groups.get(keyOf(s.staffId, s.date));
    if (g && !g.shift) g.shift = s;
  }
  return [...groups.values()].map((g) => {
    const evs = [...g.events].sort((a, b) => a.at.getTime() - b.at.getTime());
    const liveEvs = live(evs);
    const worked = workedFromEvents(evs, g.shift, input.now, { deductBreaks: true });
    return {
      staffId: g.staffId,
      date: g.date,
      shift: g.shift,
      events: evs,
      worked,
      overtimeMinutes: 0,
      edited: evs.some((e) => e.voidedAt || e.editedById || e.source === 'MANAGER'),
      open: liveEvs.length > 0 && liveEvs[liveEvs.length - 1].type !== 'CLOCK_OUT',
    };
  });
}

/** Rostered shifts that no event record covers become empty day records (so they can read SCHEDULED or ABSENT). */
export function withRosterOnlyDays(days: readonly DayRecord[], shifts: readonly CalcShift[]): DayRecord[] {
  const out = [...days];
  const have = new Set(days.map((d) => keyOf(d.staffId, d.date)));
  const sorted = [...shifts].filter((s) => s.status !== 'CANCELLED').sort((a, b) => a.startAt.getTime() - b.startAt.getTime());
  for (const s of sorted) {
    const key = keyOf(s.staffId, s.date);
    if (have.has(key)) continue;
    have.add(key);
    out.push({
      staffId: s.staffId,
      date: s.date,
      shift: s,
      events: [],
      worked: { workedMinutes: 0, breakMinutes: 0, firstIn: null, lastOut: null, missingClockOut: false, onBreak: false },
      overtimeMinutes: 0,
      edited: false,
      open: false,
    });
  }
  return out;
}

/**
 * Overtime per day for one week of (date, minutes): the daily excess over the daily limit, topped up with the
 * weekly excess when that is larger (assigned to the last worked day), so the days add up to
 * `overtime({dailyMinutes, ...})` and nothing is counted twice (D-5).
 */
export function allocateOvertime(week: readonly { date: string; minutes: number }[], dailyLimitH: number, weeklyLimitH: number): Map<string, number> {
  const out = new Map<string, number>();
  const dailyLimit = dailyLimitH * 60;
  let dailySum = 0;
  for (const d of week) {
    const ot = Math.max(0, d.minutes - dailyLimit);
    out.set(d.date, ot);
    dailySum += ot;
  }
  const total = overtime({ dailyMinutes: week.map((d) => d.minutes), dailyLimitH, weeklyLimitH });
  const extra = total - dailySum;
  if (extra > 0) {
    const last = [...week].filter((d) => d.minutes > 0).sort((a, b) => (a.date < b.date ? 1 : -1))[0];
    if (last) out.set(last.date, (out.get(last.date) ?? 0) + extra);
  }
  return out;
}

/** Fills `overtimeMinutes` of every record from per-(staff, Monday-week) allocation. Mutates and returns `days`. */
export function applyOvertime(days: DayRecord[], dailyLimitH: number, weeklyLimitH: number): DayRecord[] {
  const weeks = new Map<string, DayRecord[]>();
  for (const d of days) {
    const key = keyOf(d.staffId, mondayOf(d.date));
    const list = weeks.get(key);
    if (list) list.push(d);
    else weeks.set(key, [d]);
  }
  for (const list of weeks.values()) {
    // One minutes figure per date (a staff member has one record per date).
    const alloc = allocateOvertime(
      list.map((d) => ({ date: d.date, minutes: d.worked.workedMinutes })),
      dailyLimitH,
      weeklyLimitH,
    );
    for (const d of list) d.overtimeMinutes = alloc.get(d.date) ?? 0;
  }
  return days;
}

// ---------------------------------------------------------------------------------------------------------------
// Status
// ---------------------------------------------------------------------------------------------------------------

export interface DayStatus {
  status: AttendanceStatus;
  lateMinutes: number;
}

/** Roster-based status (`attendanceStatus`), or one derived from the events for a day without a roster shift. */
export function dayStatus(d: DayRecord, now: Date, cfg: { lateGraceMinutes: number; absentAfterMinutes: number }, onLeave: boolean): DayStatus {
  if (d.shift) {
    return attendanceStatus({
      shift: d.shift,
      events: d.events,
      now,
      lateGrace: cfg.lateGraceMinutes,
      absentAfter: cfg.absentAfterMinutes,
      onLeave,
    });
  }
  if (d.worked.missingClockOut) return { status: 'MISSING_CLOCK_OUT', lateMinutes: 0 };
  if (d.worked.onBreak) return { status: 'ON_BREAK', lateMinutes: 0 };
  if (d.open) return { status: 'ON_SHIFT', lateMinutes: 0 };
  return { status: onLeave && !d.worked.firstIn ? 'ON_LEAVE' : 'DONE', lateMinutes: 0 };
}
