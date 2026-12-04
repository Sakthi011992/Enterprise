import { Injectable } from '@nestjs/common';
import { AttendanceEventType, Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';
import { CalcEvent, CalcShift } from './attendance-calc';

type Db = Prisma.TransactionClient | PrismaService;

export interface StaffView {
  id: string;
  userId: string;
  name: string;
  roleKey: string;
  designation: string | null;
  outletId: string;
  active: boolean;
}

export interface LeaveRow {
  id: string;
  staffId: string;
  typeKey: string;
  fromDate: string;
  toDate: string;
  days: Prisma.Decimal;
}

const iso = (d: Date) => d.toISOString().slice(0, 10);

export function toCalcShift(r: { id: string; staffId: string; date: Date; startAt: Date; endAt: Date; breakMinutes: number; status: string }): CalcShift {
  return { id: r.id, staffId: r.staffId, date: iso(r.date), startAt: r.startAt, endAt: r.endAt, breakMinutes: r.breakMinutes, status: r.status };
}

export function toCalcEvent(r: {
  id: string;
  staffId: string;
  shiftId: string | null;
  type: AttendanceEventType;
  at: Date;
  voidedAt: Date | null;
  source: string;
  editedById: string | null;
  editReason: string | null;
}): CalcEvent {
  return {
    id: r.id,
    staffId: r.staffId,
    shiftId: r.shiftId,
    type: r.type,
    at: r.at,
    voidedAt: r.voidedAt,
    source: r.source,
    editedById: r.editedById,
    editReason: r.editReason,
  };
}

/**
 * Data access for attendance (Phase 8 H-C). Staff profiles, shifts and approved leave are read straight from Prisma
 * (simple queries) so this workstream does not depend on H-B's repositories; where H-B's `StaffService` /
 * `RosterRepository.shiftsBetween` / `LeaveRepository.approvedBetween` are exported they could replace
 * `profileByUser`, `profilesByOutlet`, `shiftsByDate` and `approvedLeave` here.
 */
@Injectable()
export class AttendanceRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  /** Serialises the writes of one staff member (double taps on the kiosk) for the rest of the transaction. */
  async lockStaff(tx: Prisma.TransactionClient, staffId: string): Promise<void> {
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${`hr-clock:${staffId}`}))`;
  }

  // ---- outlet and staff ------------------------------------------------------------------------------------

  findOutlet(outletId: string) {
    return this.prisma.outlet.findFirst({ where: { id: outletId }, select: { id: true, tenantId: true, name: true, timezone: true } });
  }

  async toStaffViews(profiles: { id: string; userId: string; roleKey: string; designation: string | null; outletId: string; active: boolean }[], db: Db = this.prisma): Promise<StaffView[]> {
    if (!profiles.length) return [];
    const users = await db.user.findMany({
      where: { id: { in: [...new Set(profiles.map((p) => p.userId))] } },
      select: { id: true, displayName: true, username: true },
    });
    const byId = new Map(users.map((u) => [u.id, u]));
    return profiles.map((p) => ({
      id: p.id,
      userId: p.userId,
      name: byId.get(p.userId)?.displayName ?? byId.get(p.userId)?.username ?? 'Unknown',
      roleKey: p.roleKey,
      designation: p.designation,
      outletId: p.outletId,
      active: p.active,
    }));
  }

  async profileByUser(outletId: string, userId: string, db: Db = this.prisma): Promise<StaffView | null> {
    const p = await db.staffProfile.findFirst({ where: { outletId, userId, active: true } });
    return p ? (await this.toStaffViews([p], db))[0] : null;
  }

  async profileById(outletId: string, staffId: string, db: Db = this.prisma): Promise<StaffView | null> {
    const p = await db.staffProfile.findFirst({ where: { id: staffId, outletId } });
    return p ? (await this.toStaffViews([p], db))[0] : null;
  }

  /** Profiles (any status) by id, any outlet of the tenant. */
  async profilesByIds(ids: string[], db: Db = this.prisma): Promise<StaffView[]> {
    if (!ids.length) return [];
    return this.toStaffViews(await db.staffProfile.findMany({ where: { id: { in: ids } } }), db);
  }

  async profilesByOutlets(outletIds: string[], activeOnly = false, db: Db = this.prisma): Promise<StaffView[]> {
    const rows = await db.staffProfile.findMany({
      where: { outletId: { in: outletIds }, ...(activeOnly ? { active: true } : {}) },
      orderBy: { createdAt: 'asc' },
    });
    return this.toStaffViews(rows, db);
  }

  // ---- events ----------------------------------------------------------------------------------------------

  /** Events of one staff member from `from` (inclusive) to `to` (exclusive), voided ones included. */
  async eventsForStaff(staffId: string, from: Date, to: Date, db: Db = this.prisma): Promise<CalcEvent[]> {
    const rows = await db.attendanceEvent.findMany({ where: { staffId, at: { gte: from, lt: to } }, orderBy: { at: 'asc' } });
    return rows.map(toCalcEvent);
  }

  /** Events of the outlets in [from, to), voided ones included (callers ignore them via `voidedAt`). */
  async eventsBetween(outletIds: string[], from: Date, to: Date, staffId?: string, db: Db = this.prisma): Promise<CalcEvent[]> {
    const rows = await db.attendanceEvent.findMany({
      where: { outletId: { in: outletIds }, at: { gte: from, lt: to }, ...(staffId ? { staffId } : {}) },
      orderBy: { at: 'asc' },
    });
    return rows.map(toCalcEvent);
  }

  /** Today's view: events inside the business-day window, or matched to one of the day's shifts. */
  async eventsForDay(outletId: string, from: Date, to: Date, shiftIds: string[], db: Db = this.prisma): Promise<CalcEvent[]> {
    const rows = await db.attendanceEvent.findMany({
      where: { outletId, OR: [{ at: { gte: from, lt: to } }, ...(shiftIds.length ? [{ shiftId: { in: shiftIds } }] : [])] },
      orderBy: { at: 'asc' },
    });
    return rows.map(toCalcEvent);
  }

  async findEvent(id: string, outletId: string, db: Db = this.prisma) {
    return db.attendanceEvent.findFirst({ where: { id, outletId } });
  }

  async latestLiveClockIn(staffId: string, before: Date, since: Date, db: Db = this.prisma) {
    return db.attendanceEvent.findFirst({
      where: { staffId, type: 'CLOCK_IN', voidedAt: null, at: { gte: since, lte: before } },
      orderBy: { at: 'desc' },
    });
  }

  createEvent(
    db: Db,
    data: { tenantId: string; outletId: string; staffId: string; shiftId: string | null; type: AttendanceEventType; at: Date; source: string; deviceId?: string | null; editedById?: string | null; editReason?: string | null },
  ) {
    return db.attendanceEvent.create({
      data: {
        tenantId: data.tenantId,
        outletId: data.outletId,
        staffId: data.staffId,
        shiftId: data.shiftId,
        type: data.type,
        at: data.at,
        source: data.source,
        deviceId: data.deviceId ?? null,
        editedById: data.editedById ?? null,
        editReason: data.editReason ?? null,
      },
    });
  }

  voidEvent(db: Db, id: string, at: Date) {
    return db.attendanceEvent.update({ where: { id }, data: { voidedAt: at } });
  }

  // ---- shifts ----------------------------------------------------------------------------------------------

  /** Non-cancelled shifts of a staff member starting in [from, to]. */
  async shiftsStartingBetween(staffId: string, from: Date, to: Date, db: Db = this.prisma): Promise<CalcShift[]> {
    const rows = await db.shift.findMany({ where: { staffId, status: { not: 'CANCELLED' }, startAt: { gte: from, lte: to } }, orderBy: { startAt: 'asc' } });
    return rows.map(toCalcShift);
  }

  /** Non-cancelled shifts of the outlets whose date is in [fromDate, toDate] (YYYY-MM-DD, inclusive). */
  async shiftsByDate(outletIds: string[], fromDate: string, toDate: string, staffId?: string, db: Db = this.prisma): Promise<CalcShift[]> {
    const rows = await db.shift.findMany({
      where: {
        outletId: { in: outletIds },
        status: { not: 'CANCELLED' },
        date: { gte: new Date(`${fromDate}T00:00:00.000Z`), lte: new Date(`${toDate}T00:00:00.000Z`) },
        ...(staffId ? { staffId } : {}),
      },
      orderBy: [{ date: 'asc' }, { startAt: 'asc' }],
    });
    return rows.map(toCalcShift);
  }

  async shiftsByIds(ids: string[], db: Db = this.prisma): Promise<CalcShift[]> {
    if (!ids.length) return [];
    const rows = await db.shift.findMany({ where: { id: { in: ids } } });
    return rows.map(toCalcShift);
  }

  /** Station names for shift ids (the today view shows the station). */
  async stationNames(ids: string[], db: Db = this.prisma): Promise<Map<string, string>> {
    if (!ids.length) return new Map();
    const rows = await db.station.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
    return new Map(rows.map((r) => [r.id, r.name]));
  }

  async shiftStations(shiftIds: string[], db: Db = this.prisma): Promise<Map<string, string | null>> {
    if (!shiftIds.length) return new Map();
    const rows = await db.shift.findMany({ where: { id: { in: shiftIds } }, select: { id: true, stationId: true } });
    return new Map(rows.map((r) => [r.id, r.stationId]));
  }

  cancelShiftsOn(db: Db, staffId: string, date: string) {
    return db.shift.updateMany({
      where: { staffId, date: new Date(`${date}T00:00:00.000Z`), status: { not: 'CANCELLED' } },
      data: { status: 'CANCELLED' },
    });
  }

  // ---- leave -----------------------------------------------------------------------------------------------

  /** Approved leave of the outlets overlapping [fromDate, toDate]. */
  async approvedLeave(outletIds: string[], fromDate: string, toDate: string, staffId?: string, db: Db = this.prisma): Promise<LeaveRow[]> {
    const rows = await db.leaveRequest.findMany({
      where: {
        outletId: { in: outletIds },
        status: 'APPROVED',
        fromDate: { lte: new Date(`${toDate}T00:00:00.000Z`) },
        toDate: { gte: new Date(`${fromDate}T00:00:00.000Z`) },
        ...(staffId ? { staffId } : {}),
      },
    });
    return rows.map((r) => ({ id: r.id, staffId: r.staffId, typeKey: r.typeKey, fromDate: iso(r.fromDate), toDate: iso(r.toDate), days: r.days }));
  }

  async leaveBalanceRow(staffId: string, typeKey: string, year: number, db: Db = this.prisma) {
    return db.leaveBalance.findFirst({ where: { staffId, typeKey, year } });
  }

  /** Sum of leave days of the staff member and type, starting in [fromDate, toDate], with the status. */
  async leaveDaysSum(staffId: string, typeKey: string, status: 'APPROVED' | 'PENDING', fromDate: string, toDate: string, db: Db = this.prisma): Promise<Prisma.Decimal> {
    const agg = await db.leaveRequest.aggregate({
      where: {
        staffId,
        typeKey,
        status,
        fromDate: { gte: new Date(`${fromDate}T00:00:00.000Z`), lte: new Date(`${toDate}T00:00:00.000Z`) },
      },
      _sum: { days: true },
    });
    return agg._sum.days ?? new Prisma.Decimal(0);
  }

  createApprovedLeave(db: Db, data: { tenantId: string; outletId: string; staffId: string; typeKey: string; date: string; reason: string; decidedById: string; at: Date }) {
    const day = new Date(`${data.date}T00:00:00.000Z`);
    return db.leaveRequest.create({
      data: {
        tenantId: data.tenantId,
        outletId: data.outletId,
        staffId: data.staffId,
        typeKey: data.typeKey,
        fromDate: day,
        toDate: day,
        days: new Prisma.Decimal(1),
        reason: data.reason,
        status: 'APPROVED',
        decidedById: data.decidedById,
        decidedAt: data.at,
      },
    });
  }

  // ---- absent job ------------------------------------------------------------------------------------------

  /** Non-cancelled shifts that started in [from, to], any outlet (run as system). */
  jobShifts(from: Date, to: Date) {
    return this.prisma.shift.findMany({ where: { status: { not: 'CANCELLED' }, startAt: { gte: from, lte: to } }, orderBy: { startAt: 'asc' } });
  }

  async hasClockInAround(staffId: string, from: Date, to: Date): Promise<boolean> {
    const n = await this.prisma.attendanceEvent.count({ where: { staffId, type: 'CLOCK_IN', voidedAt: null, at: { gte: from, lte: to } } });
    return n > 0;
  }

  async outletsByIds(ids: string[]) {
    if (!ids.length) return [];
    return this.prisma.outlet.findMany({ where: { id: { in: ids } }, select: { id: true, tenantId: true, name: true, timezone: true } });
  }

  async absentAlertExists(tenantId: string, shiftId: string): Promise<boolean> {
    const n = await this.prisma.notification.count({
      where: { tenantId, type: 'alert', AND: [{ data: { path: ['kind'], equals: 'HR_ABSENT' } }, { data: { path: ['shiftId'], equals: shiftId } }] },
    });
    return n > 0;
  }
}
