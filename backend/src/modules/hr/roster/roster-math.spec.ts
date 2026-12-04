import { overHours, weeklyMinutes, weeklyMinutesByStaff } from './roster-math';
import { leaveYearRange } from '../leave/leave.service';

const sh = (staffId: string, date: string, h0: number, h1: number, over: any = {}) => ({
  id: `${staffId}-${date}`,
  staffId,
  date: new Date(`${date}T00:00:00Z`),
  startAt: new Date(Date.parse(`${date}T00:00:00Z`) + h0 * 3_600_000),
  endAt: new Date(Date.parse(`${date}T00:00:00Z`) + h1 * 3_600_000),
  breakMinutes: 30,
  status: 'PUBLISHED',
  ...over,
}) as any;

describe('weeklyMinutes', () => {
  const shifts = [sh('a', '2026-11-16', 10, 18), sh('a', '2026-11-22', 10, 14), sh('a', '2026-11-23', 10, 18), sh('b', '2026-11-17', 10, 12), sh('a', '2026-11-17', 10, 12, { status: 'CANCELLED' })];
  it('sums scheduled minutes minus breaks inside the week, ignoring cancelled shifts', () => {
    expect(weeklyMinutes(shifts, 'a', '2026-11-16')).toBe(450 + 210);
  });
  it('can exclude one shift and groups by staff', () => {
    expect(weeklyMinutes(shifts, 'a', '2026-11-16', 'a-2026-11-22')).toBe(450);
    expect(weeklyMinutesByStaff(shifts, '2026-11-16')).toEqual({ a: 660, b: 90 });
  });
});

describe('overHours', () => {
  it('is 0 within the limit and hours above it otherwise', () => {
    expect(overHours(48 * 60, 48)).toBe(0);
    expect(overHours(50 * 60 + 30, 48)).toBe(2.5);
  });
});

describe('leaveYearRange', () => {
  it('spans a calendar year or a year starting in April', () => {
    expect(leaveYearRange(2026, 1)).toEqual({ from: '2026-01-01', to: '2026-12-31' });
    expect(leaveYearRange(2025, 4)).toEqual({ from: '2025-04-01', to: '2026-03-31' });
  });
});
