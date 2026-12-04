import { Shift } from '@prisma/client';
import { addDays } from '../../reservations/reservation-time';
import { CoverShift, weekDates, weekHours } from '../hr-math';
import { isoOf, localIso, localHHMM } from '../hr-common';
import { ShiftView } from './roster.types';

/** Pure roster helpers (no I/O): shift views, weekly minutes, the weekly-hours rule. */

export interface ShiftViewContext {
  tz: string;
  staff: Map<string, { id: string; userId: string; name: string; roleKey: string; designation: string | null }>;
  stations: Map<string, { id: string; name: string }>;
  templates: Map<string, { id: string; name: string }>;
}

export function toShiftView(s: Shift, c: ShiftViewContext): ShiftView {
  const st = c.staff.get(s.staffId);
  const date = isoOf(s.date);
  const station = s.stationId ? c.stations.get(s.stationId) : undefined;
  const template = s.templateId ? c.templates.get(s.templateId) : undefined;
  return {
    id: s.id,
    staff: {
      id: s.staffId,
      userId: st?.userId ?? '',
      name: st?.name ?? 'Unknown',
      roleKey: st?.roleKey ?? '',
      designation: st?.designation ?? null,
    },
    date,
    startAt: s.startAt.toISOString(),
    endAt: s.endAt.toISOString(),
    startTime: localHHMM(s.startAt, c.tz),
    endTime: localHHMM(s.endAt, c.tz),
    overnight: localIso(s.endAt, c.tz) > localIso(s.startAt, c.tz),
    template: template ? { id: template.id, name: template.name } : null,
    station: station ? { id: station.id, name: station.name } : null,
    breakMinutes: s.breakMinutes,
    note: s.note,
    status: s.status,
    minutes: weekHours([s]),
  };
}

/** Scheduled minutes (breaks excluded) of one staff member's non-cancelled shifts dated in the week of `weekStart`. */
export function weeklyMinutes(shifts: readonly Shift[], staffId: string, weekStart: string, excludeId?: string): number {
  const end = addDays(weekStart, 6);
  return weekHours(
    shifts.filter((s) => s.staffId === staffId && s.id !== excludeId && s.status !== 'CANCELLED' && isoOf(s.date) >= weekStart && isoOf(s.date) <= end),
  );
}

/** Scheduled minutes per staff id for the week (the optional shift excluded). */
export function weeklyMinutesByStaff(shifts: readonly Shift[], weekStart: string, excludeId?: string): Record<string, number> {
  const out: Record<string, number> = {};
  for (const id of new Set(shifts.map((s) => s.staffId))) out[id] = weeklyMinutes(shifts, id, weekStart, excludeId);
  return out;
}

/** Hours above `maxWeeklyHours` (1 dp; 0 when within the limit). */
export function overHours(minutes: number, maxWeeklyHours: number): number {
  return minutes > maxWeeklyHours * 60 ? Math.round(((minutes - maxWeeklyHours * 60) / 60) * 10) / 10 : 0;
}

export { weekDates };

export const toCoverShift = (s: Shift): CoverShift => ({
  id: s.id,
  staffId: s.staffId,
  date: isoOf(s.date),
  startAt: s.startAt,
  endAt: s.endAt,
  breakMinutes: s.breakMinutes,
  status: s.status,
});

export const toCoverLeave = (l: { staffId: string; fromDate: Date; toDate: Date; status: string }) => ({
  staffId: l.staffId,
  fromDate: isoOf(l.fromDate),
  toDate: isoOf(l.toDate),
  status: l.status,
});
