/**
 * Shared fakes for the Phase 8 H-C specs: an in-memory AttendanceRepository. Not a spec file; it uses no jest API so
 * the production build can compile it.
 */
import { Prisma } from '@prisma/client';
import { HrConfigValue, hrWithDefaults } from '../../hr-config/hr-config.types';
import { CalcEvent, CalcShift } from './attendance-calc';
import { LeaveRow, StaffView } from './attendance.repository';

export const TZ = 'Asia/Kolkata';
export const D = (v: number | string) => new Prisma.Decimal(v);
/** Outlet-local (IST) instant. */
export const at = (hhmm: string, date = '2026-11-20'): Date => new Date(`${date}T${hhmm}:00+05:30`);
export const dateOnly = (iso: string) => new Date(`${iso}T00:00:00.000Z`);

export const auth: any = {
  userId: 'u-mgr', username: 'priya', tenantId: 't1', outletId: 'o1', personaId: 'p1', personaKey: 'manager', role: 'USER',
  permissions: { 'hr.attendance': { level: 'EDIT', limit: null }, 'hr.tips': { level: 'EDIT', limit: null }, 'hr.payroll': { level: 'EDIT', limit: null } },
};

export const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details, raw: e };
  }
  throw new Error('expected the call to fail');
};

export const cfg = (over: Partial<HrConfigValue> = {}): HrConfigValue => ({ ...hrWithDefaults(undefined), ...over });
export const configSvc = (c: HrConfigValue = cfg()): any => ({ get: async () => c });

export const staff = (id: string, name: string, roleKey: string, over: Partial<StaffView> = {}): StaffView => ({
  id, userId: `u-${id}`, name, roleKey, designation: null, outletId: 'o1', active: true, ...over,
});

export const STAFF = {
  meera: staff('s-meera', 'Meera', 'bartender'),
  arun: staff('s-arun', 'Arun', 'captain'),
  ravi: staff('s-ravi', 'Ravi', 'cashier'),
  lena: staff('s-lena', 'Lena', 'cashier'),
};

export const shift = (id: string, staffId: string, date: string, start: string, end: string, over: Partial<CalcShift> = {}): CalcShift => {
  const startAt = at(start, date);
  let endAt = at(end, date);
  if (endAt <= startAt) endAt = new Date(endAt.getTime() + 86_400_000);
  return { id, staffId, date, startAt, endAt, breakMinutes: 30, status: 'PUBLISHED', ...over };
};

let evSeq = 0;
export const ev = (staffId: string, type: CalcEvent['type'], when: Date, over: Partial<CalcEvent> = {}): CalcEvent => {
  evSeq += 1;
  return { id: `ev${evSeq}`, staffId, shiftId: null, type, at: when, voidedAt: null, source: 'PIN', editedById: null, editReason: null, ...over };
};

export interface FakeLeave extends LeaveRow {
  status: string;
}

/** In-memory AttendanceRepository (the methods the services call). */
export class FakeAttendanceRepo {
  staff: StaffView[] = Object.values(STAFF);
  events: CalcEvent[] = [];
  shifts: CalcShift[] = [];
  leaves: FakeLeave[] = [];
  balances: { staffId: string; typeKey: string; year: number; entitled: Prisma.Decimal; adjusted: Prisma.Decimal }[] = [];
  stationOf = new Map<string, string>();
  stations = new Map<string, string>();
  notifications: any[] = [];
  outlets = [{ id: 'o1', tenantId: 't1', name: 'Main', timezone: TZ }];
  private seq = 0;

  transaction = async <T>(fn: (tx: any) => Promise<T>): Promise<T> => fn({});
  lockStaff = async () => undefined;

  findOutlet = async (id: string) => this.outlets.find((o) => o.id === id) ?? null;
  outletsByIds = async (ids: string[]) => this.outlets.filter((o) => ids.includes(o.id));

  profileByUser = async (_o: string, userId: string) => this.staff.find((s) => s.userId === userId && s.active) ?? null;
  profileById = async (_o: string, id: string) => this.staff.find((s) => s.id === id) ?? null;
  profilesByIds = async (ids: string[]) => this.staff.filter((s) => ids.includes(s.id));
  profilesByOutlets = async (_o: string[], activeOnly = false) => this.staff.filter((s) => !activeOnly || s.active);

  eventsForStaff = async (staffId: string, from: Date, to: Date) =>
    this.events.filter((e) => e.staffId === staffId && e.at >= from && e.at < to).sort((a, b) => a.at.getTime() - b.at.getTime());
  eventsBetween = async (_o: string[], from: Date, to: Date, staffId?: string) =>
    this.events.filter((e) => e.at >= from && e.at < to && (!staffId || e.staffId === staffId)).sort((a, b) => a.at.getTime() - b.at.getTime());
  eventsForDay = async (_o: string, from: Date, to: Date, shiftIds: string[]) =>
    this.events.filter((e) => (e.at >= from && e.at < to) || (e.shiftId && shiftIds.includes(e.shiftId)));
  findEvent = async (id: string) => this.events.find((e) => e.id === id) ?? null;
  latestLiveClockIn = async (staffId: string, before: Date, since: Date) =>
    [...this.events]
      .filter((e) => e.staffId === staffId && e.type === 'CLOCK_IN' && !e.voidedAt && e.at >= since && e.at <= before)
      .sort((a, b) => b.at.getTime() - a.at.getTime())[0] ?? null;
  createEvent = async (_db: unknown, d: any) => {
    this.seq += 1;
    const e: CalcEvent = {
      id: `fe${this.seq}`, staffId: d.staffId, shiftId: d.shiftId, type: d.type, at: d.at, voidedAt: null, source: d.source,
      editedById: d.editedById ?? null, editReason: d.editReason ?? null,
    };
    this.events.push(e);
    return e;
  };
  voidEvent = async (_db: unknown, id: string, when: Date) => {
    const e = this.events.find((x) => x.id === id)!;
    e.voidedAt = when;
    return e;
  };

  shiftsStartingBetween = async (staffId: string, from: Date, to: Date) =>
    this.shifts.filter((s) => s.staffId === staffId && s.status !== 'CANCELLED' && s.startAt >= from && s.startAt <= to);
  shiftsByDate = async (_o: string[], from: string, to: string, staffId?: string) =>
    this.shifts.filter((s) => s.status !== 'CANCELLED' && s.date >= from && s.date <= to && (!staffId || s.staffId === staffId));
  shiftsByIds = async (ids: string[]) => this.shifts.filter((s) => ids.includes(s.id));
  shiftStations = async (ids: string[]) => new Map(ids.map((id) => [id, this.stationOf.get(id) ?? null] as const));
  stationNames = async (ids: string[]) => new Map(ids.map((id) => [id, this.stations.get(id) ?? ''] as const));
  cancelShiftsOn = async (_db: unknown, staffId: string, date: string) => {
    let count = 0;
    for (const s of this.shifts) if (s.staffId === staffId && s.date === date && s.status !== 'CANCELLED') { s.status = 'CANCELLED'; count += 1; }
    return { count };
  };

  approvedLeave = async (_o: string[], from: string, to: string, staffId?: string) =>
    this.leaves.filter((l) => l.status === 'APPROVED' && l.fromDate <= to && l.toDate >= from && (!staffId || l.staffId === staffId));
  leaveBalanceRow = async (staffId: string, typeKey: string, year: number) =>
    this.balances.find((b) => b.staffId === staffId && b.typeKey === typeKey && b.year === year) ?? null;
  leaveDaysSum = async (staffId: string, typeKey: string, status: string, from: string, to: string) =>
    this.leaves
      .filter((l) => l.staffId === staffId && l.typeKey === typeKey && l.status === status && l.fromDate >= from && l.fromDate <= to)
      .reduce((a, l) => a.plus(l.days), D(0));
  createApprovedLeave = async (_db: unknown, d: any) => {
    this.seq += 1;
    const l: FakeLeave = { id: `fl${this.seq}`, staffId: d.staffId, typeKey: d.typeKey, fromDate: d.date, toDate: d.date, days: D(1), status: 'APPROVED' };
    this.leaves.push(l);
    return l;
  };

  jobShifts = async (from: Date, to: Date) =>
    this.shifts.filter((s) => s.status !== 'CANCELLED' && s.startAt >= from && s.startAt <= to).map((s) => ({ ...s, tenantId: 't1', outletId: 'o1' }));
  hasClockInAround = async (staffId: string, from: Date, to: Date) =>
    this.events.some((e) => e.staffId === staffId && e.type === 'CLOCK_IN' && !e.voidedAt && e.at >= from && e.at <= to);
  absentAlertExists = async (_t: string, shiftId: string) => this.notifications.some((n) => n.data?.shiftId === shiftId);
}
