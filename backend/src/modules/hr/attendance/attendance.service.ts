import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor } from '../../../common/pricing/business-date';
import { dayWindow } from '../../orders/business-day-window';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { AuthService } from '../../auth/auth.service';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { addDays } from '../../reservations/reservation-time';
import { datesBetween, leaveBalance, leaveYearOf, mondayOf, workedFromEvents } from '../hr-math';
import {
  applyOvertime,
  buildDays,
  CalcEvent,
  CalcShift,
  clockState,
  ClockAction,
  DayRecord,
  dayStatus,
  EVENT_TYPE_OF,
  isValidClockAction,
  matchShift,
  withRosterOnlyDays,
} from './attendance-calc';
import { AddEventDto, AttendanceRangeDto, ClockDto, EditEventDto, MarkLeaveDto } from './attendance.dto';
import { AttendanceRepository, LeaveRow, StaffView, toCalcEvent } from './attendance.repository';

const HOUR_MS = 3_600_000;
const SESSION_LOOKBACK_MS = 20 * HOUR_MS;
const MAX_RANGE_DAYS = 62;
const FUTURE_SLACK_MS = 5 * 60_000;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

const staffBrief = (s: StaffView) => ({ id: s.id, userId: s.userId, name: s.name, roleKey: s.roleKey, designation: s.designation });

const shiftBrief = (s: CalcShift | null) => (s ? { id: s.id, date: s.date, startAt: s.startAt, endAt: s.endAt, breakMinutes: s.breakMinutes } : null);

const eventView = (e: CalcEvent) => ({
  id: e.id,
  type: e.type,
  at: e.at,
  source: e.source ?? null,
  editedById: e.editedById ?? null,
  editReason: e.editReason ?? null,
  voidedAt: e.voidedAt,
});

/** Expands approved leave into the set of `staffId|date` keys inside [from, to]. */
function leaveKeys(rows: readonly LeaveRow[], from: string, to: string): Set<string> {
  const out = new Set<string>();
  for (const r of rows) {
    for (const d of datesBetween(r.fromDate < from ? from : r.fromDate, r.toDate > to ? to : r.toDate)) out.add(`${r.staffId}|${d}`);
  }
  return out;
}

/**
 * Clock in/out, today's board, the attendance range and manager edits (PLAN 2.5, Phase 8 H-C).
 * Attendance is append-only: edits void the old event and insert a new one with who and why.
 */
@Injectable()
export class AttendanceService {
  constructor(
    private repo: AttendanceRepository,
    private config: HrConfigService,
    private authService: AuthService,
    private audit: AuditTrailService,
  ) {}

  private async outletOrThrow(outletId: string) {
    const outlet = await this.repo.findOutlet(outletId);
    if (!outlet) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    return outlet;
  }

  // ---- clock ------------------------------------------------------------------------------------------------

  /**
   * IN / OUT / BREAK_START / BREAK_END for the signed-in staff member, or (with `pin`) for the owner of that PIN.
   * The PIN is matched among the active staff of the outlet with the same lockout as the PIN login; wrong tries
   * count against the signed-in POS user. Order is IN, (BREAK_START, BREAK_END)*, OUT (`CLOCK_SEQUENCE` 409).
   */
  async clock(auth: AuthUser, dto: ClockDto, now: Date = new Date()) {
    const outlet = await this.outletOrThrow(auth.outletId);
    const cfg = await this.config.get(auth.outletId);

    let staff: StaffView | null;
    if (dto.pin) {
      const all = await this.repo.profilesByOutlets([auth.outletId], true);
      // After PIN_AMBIGUOUS the person picks their name: then only their PIN is checked.
      const roster = dto.staffId ? all.filter((s) => s.id === dto.staffId) : all;
      if (dto.staffId && !roster.length) throw apiError(404, 'STAFF_PROFILE_NOT_FOUND', 'No staff profile for this user at this outlet');
      let ownerId: string;
      try {
        ownerId = await this.authService.verifyPinAmong(auth.userId, dto.pin, roster.map((s) => s.userId));
      } catch (e) {
        const err = e as { getStatus?: () => number; getResponse?: () => unknown };
        const body = err.getResponse?.() as { code?: string; details?: { candidateUserIds?: string[] } } | undefined;
        if (body?.code === 'PIN_AMBIGUOUS') {
          const ids = new Set(body.details?.candidateUserIds ?? []);
          throw apiError(409, 'PIN_AMBIGUOUS', 'This PIN belongs to more than one person. Pick your name.', {
            candidates: all.filter((s) => ids.has(s.userId)).map((s) => ({ id: s.id, name: s.name })),
          });
        }
        throw e;
      }
      staff = roster.find((s) => s.userId === ownerId) ?? null;
    } else {
      staff = await this.repo.profileByUser(auth.outletId, auth.userId);
    }
    if (!staff) throw apiError(404, 'STAFF_PROFILE_NOT_FOUND', 'No staff profile for this user at this outlet');
    const who = staff;
    const action = dto.action as ClockAction;

    return this.repo.transaction(async (tx) => {
      await this.repo.lockStaff(tx, who.id);
      const events = await this.repo.eventsForStaff(who.id, new Date(now.getTime() - SESSION_LOOKBACK_MS), new Date(now.getTime() + HOUR_MS), tx);
      const liveIn = [...events].reverse().find((e) => !e.voidedAt && e.type === 'CLOCK_IN');
      let state = clockState(events);
      if (state !== 'OUT' && action === 'IN') {
        // An unclosed session that is already "missing" (shift end + 4 h gone) does not block a new clock-in.
        const openShift = liveIn?.shiftId ? (await this.repo.shiftsByIds([liveIn.shiftId], tx))[0] ?? null : null;
        if (workedFromEvents(events, openShift, now, { deductBreaks: true }).missingClockOut) state = 'OUT';
      }
      if (!isValidClockAction(state, action)) {
        throw apiError(409, 'CLOCK_SEQUENCE', `Cannot ${action.toLowerCase().replace('_', ' ')} while ${state === 'OUT' ? 'clocked out' : state === 'BREAK' ? 'on a break' : 'clocked in'}`, {
          state,
          action,
        });
      }

      let shift: CalcShift | null;
      if (action === 'IN') {
        const near = await this.repo.shiftsStartingBetween(who.id, new Date(now.getTime() - 4 * HOUR_MS), new Date(now.getTime() + 4 * HOUR_MS), tx);
        shift = matchShift(near, now);
      } else {
        shift = liveIn?.shiftId ? (await this.repo.shiftsByIds([liveIn.shiftId], tx))[0] ?? null : null;
      }

      const created = await this.repo.createEvent(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        staffId: who.id,
        shiftId: shift?.id ?? null,
        type: EVENT_TYPE_OF[action],
        at: now,
        source: dto.pin ? 'PIN' : 'APP',
      });

      const all = [...events, toCalcEvent(created)];
      const days = buildDays({ events: all, shifts: shift ? [shift] : [], tz: outlet.timezone, now });
      const date = shift?.date ?? businessDateFor(now, outlet.timezone);
      const day = days.find((d) => d.staffId === who.id && d.date === date) ?? days[days.length - 1];
      const st = dayStatus(day, now, cfg, false);
      return {
        staff: staffBrief(who),
        action,
        at: created.at,
        status: st.status,
        lateMinutes: st.lateMinutes,
        workedMinutes: day.worked.workedMinutes,
      };
    });
  }

  // ---- today and range --------------------------------------------------------------------------------------

  async today(auth: AuthUser, now: Date = new Date()) {
    const outlet = await this.outletOrThrow(auth.outletId);
    const cfg = await this.config.get(auth.outletId);
    const date = businessDateFor(now, outlet.timezone);
    const win = dayWindow(date, outlet.timezone);

    const shifts = await this.repo.shiftsByDate([auth.outletId], date, date);
    const events = await this.repo.eventsForDay(auth.outletId, win.start, win.end, shifts.map((s) => s.id));
    const days = withRosterOnlyDays(buildDays({ events, shifts, tz: outlet.timezone, now }), shifts).filter((d) => d.date === date);
    applyOvertime(days, cfg.dailyOvertimeAfterHours, cfg.weeklyOvertimeAfterHours);
    const leave = leaveKeys(await this.repo.approvedLeave([auth.outletId], date, date), date, date);

    const staff = new Map((await this.repo.profilesByIds([...new Set(days.map((d) => d.staffId))])).map((s) => [s.id, s]));
    const shiftIds = days.map((d) => d.shift?.id).filter((x): x is string => !!x);
    const stationOf = await this.repo.shiftStations(shiftIds);
    const stations = await this.repo.stationNames([...new Set([...stationOf.values()].filter((x): x is string => !!x))]);

    const rows = days
      .filter((d) => staff.has(d.staffId))
      .map((d) => {
        const st = dayStatus(d, now, cfg, leave.has(`${d.staffId}|${d.date}`));
        const stationId = d.shift ? stationOf.get(d.shift.id) ?? null : null;
        return {
          staff: staffBrief(staff.get(d.staffId)!),
          shift: d.shift ? { ...shiftBrief(d.shift)!, station: stationId ? { id: stationId, name: stations.get(stationId) ?? '' } : null } : null,
          firstIn: d.worked.firstIn,
          lastOut: d.worked.lastOut,
          breakMinutes: d.worked.breakMinutes,
          workedMinutes: d.worked.workedMinutes,
          status: st.status,
          lateMinutes: st.lateMinutes,
          missingClockOut: d.worked.missingClockOut,
          onBreak: d.worked.onBreak,
        };
      })
      .sort((a, b) => (a.shift?.startAt.getTime() ?? Infinity) - (b.shift?.startAt.getTime() ?? Infinity) || a.staff.name.localeCompare(b.staff.name));
    return { date, rows };
  }

  async range(auth: AuthUser, q: AttendanceRangeDto, now: Date = new Date()) {
    this.assertRange(q.from, q.to);
    const outlet = await this.outletOrThrow(auth.outletId);
    const cfg = await this.config.get(auth.outletId);
    const days = await this.daysFor([auth.outletId], new Map([[auth.outletId, outlet.timezone]]), q.from, q.to, now, q.staffId);
    const leave = leaveKeys(await this.repo.approvedLeave([auth.outletId], q.from, q.to, q.staffId), q.from, q.to);
    const staff = new Map((await this.repo.profilesByIds([...new Set(days.map((d) => d.staffId))])).map((s) => [s.id, s]));

    const out = days
      .filter((d) => staff.has(d.staffId))
      .map((d) => {
        const st = dayStatus(d, now, cfg, leave.has(`${d.staffId}|${d.date}`));
        return {
          date: d.date,
          staff: staffBrief(staff.get(d.staffId)!),
          shift: shiftBrief(d.shift),
          events: d.events.map(eventView),
          status: st.status,
          lateMinutes: st.lateMinutes,
          firstIn: d.worked.firstIn,
          lastOut: d.worked.lastOut,
          workedMinutes: d.worked.workedMinutes,
          breakMinutes: d.worked.breakMinutes,
          overtimeMinutes: d.overtimeMinutes,
          flags: {
            missingClockOut: d.worked.missingClockOut,
            late: st.lateMinutes > 0,
            absent: st.status === 'ABSENT',
            edited: d.edited,
          },
        };
      })
      .sort((a, b) => (a.date < b.date ? 1 : a.date > b.date ? -1 : a.staff.name.localeCompare(b.staff.name)));
    return { from: q.from, to: q.to, days: out };
  }

  /**
   * Day records (events + roster-only days, overtime applied on whole Monday-Sunday weeks) for the outlets, kept to
   * [from, to]. Shared by the range view, the tips pool and the payroll export.
   */
  async daysFor(outletIds: string[], tzByOutlet: Map<string, string>, from: string, to: string, now: Date, staffId?: string): Promise<DayRecord[]> {
    const out: DayRecord[] = [];
    for (const outletId of outletIds) {
      const tz = tzByOutlet.get(outletId) ?? 'Asia/Kolkata';
      const cfg = await this.config.get(outletId);
      out.push(...(await this.outletDays(outletId, tz, from, to, now, cfg, staffId)));
    }
    return out;
  }

  /** One outlet's day records in [from, to]. */
  async outletDays(
    outletId: string,
    tz: string,
    from: string,
    to: string,
    now: Date,
    cfg: { dailyOvertimeAfterHours: number; weeklyOvertimeAfterHours: number },
    staffId?: string,
  ): Promise<DayRecord[]> {
    const weekFrom = mondayOf(from);
    const weekTo = addDays(mondayOf(to), 6);
    const evFrom = new Date(dayWindow(weekFrom, tz).start.getTime() - 12 * HOUR_MS);
    const evTo = new Date(dayWindow(weekTo, tz).end.getTime() + 12 * HOUR_MS);
    const [events, shifts] = await Promise.all([
      this.repo.eventsBetween([outletId], evFrom, evTo, staffId),
      this.repo.shiftsByDate([outletId], weekFrom, weekTo, staffId),
    ]);
    const days = withRosterOnlyDays(buildDays({ events, shifts, tz, now }), shifts);
    applyOvertime(days, cfg.dailyOvertimeAfterHours, cfg.weeklyOvertimeAfterHours);
    return days.filter((d) => d.date >= from && d.date <= to);
  }

  private assertRange(from: string, to: string) {
    if (!DATE_RE.test(from) || !DATE_RE.test(to) || from > to) throw apiError(400, 'RANGE_INVALID', 'from must be on or before to (YYYY-MM-DD)');
    if (datesBetween(from, to).length > MAX_RANGE_DAYS) throw apiError(400, 'RANGE_TOO_LARGE', `At most ${MAX_RANGE_DAYS} days`);
  }

  // ---- manager edits ----------------------------------------------------------------------------------------

  /** The shift an event at `at` belongs to: IN = nearest roster shift (+-4 h); the rest inherit the session's IN. */
  private async shiftFor(tx: Prisma.TransactionClient, staffId: string, type: CalcEvent['type'], at: Date): Promise<string | null> {
    if (type === 'CLOCK_IN') {
      const near = await this.repo.shiftsStartingBetween(staffId, new Date(at.getTime() - 4 * HOUR_MS), new Date(at.getTime() + 4 * HOUR_MS), tx);
      return matchShift(near, at)?.id ?? null;
    }
    const lastIn = await this.repo.latestLiveClockIn(staffId, at, new Date(at.getTime() - SESSION_LOOKBACK_MS), tx);
    return lastIn?.shiftId ?? null;
  }

  private assertNotFuture(at: Date, now: Date) {
    if (Number.isNaN(at.getTime())) throw apiError(400, 'EVENT_TIME_INVALID', 'Invalid time');
    if (at.getTime() > now.getTime() + FUTURE_SLACK_MS) throw apiError(400, 'EVENT_IN_FUTURE', 'The time is in the future');
  }

  /** A manager adds an event (e.g. a missing clock-out). Source MANAGER, with who and why; audited. */
  async addEvent(auth: AuthUser, dto: AddEventDto, now: Date = new Date()) {
    const at = new Date(dto.at);
    this.assertNotFuture(at, now);
    const reason = dto.reason.trim();
    if (reason.length < 3) throw apiError(400, 'REASON_REQUIRED', 'A reason is required');
    const staff = await this.repo.profileById(auth.outletId, dto.staffId);
    if (!staff) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff member not found');

    return this.repo.transaction(async (tx) => {
      await this.repo.lockStaff(tx, staff.id);
      const shiftId = await this.shiftFor(tx, staff.id, dto.type, at);
      const created = await this.repo.createEvent(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        staffId: staff.id,
        shiftId,
        type: dto.type,
        at,
        source: 'MANAGER',
        editedById: auth.userId,
        editReason: reason,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'attendance.event.add',
        entity: 'AttendanceEvent',
        entityId: created.id,
        metadata: { staffId: staff.id, type: dto.type, at: at.toISOString(), reason },
      });
      return { staff: staffBrief(staff), event: eventView(toCalcEvent(created)) };
    });
  }

  /** Voids the event and inserts a corrected one (source MANAGER). The old row stays with `voidedAt`. */
  async editEvent(auth: AuthUser, id: string, dto: EditEventDto, now: Date = new Date()) {
    const at = new Date(dto.at);
    this.assertNotFuture(at, now);
    const reason = dto.reason.trim();
    if (reason.length < 3) throw apiError(400, 'REASON_REQUIRED', 'A reason is required');

    return this.repo.transaction(async (tx) => {
      const old = await this.repo.findEvent(id, auth.outletId, tx);
      if (!old) throw apiError(404, 'EVENT_NOT_FOUND', 'Attendance event not found');
      if (old.voidedAt) throw apiError(409, 'EVENT_VOIDED', 'This event was already replaced');
      await this.repo.lockStaff(tx, old.staffId);
      await this.repo.voidEvent(tx, old.id, now);
      const shiftId = await this.shiftFor(tx, old.staffId, old.type, at);
      const created = await this.repo.createEvent(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        staffId: old.staffId,
        shiftId,
        type: old.type,
        at,
        source: 'MANAGER',
        editedById: auth.userId,
        editReason: reason,
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'attendance.event.edit',
        entity: 'AttendanceEvent',
        entityId: created.id,
        metadata: { voidedId: old.id, staffId: old.staffId, type: old.type, from: old.at.toISOString(), to: at.toISOString(), reason },
      });
      return { voidedId: old.id, event: eventView(toCalcEvent(created)) };
    });
  }

  // ---- mark leave -------------------------------------------------------------------------------------------

  /**
   * An approved one-day leave request for the staff member, and that day's shifts cancelled. The balance is checked
   * (`INSUFFICIENT_BALANCE`) except for unpaid leave types; `LEAVE_OVERLAP` when approved leave already covers it.
   */
  async markLeave(auth: AuthUser, dto: MarkLeaveDto, now: Date = new Date()) {
    const cfg = await this.config.get(auth.outletId);
    const type = cfg.leaveTypes.find((t) => t.key === dto.typeKey);
    if (!type) throw apiError(400, 'LEAVE_TYPE_UNKNOWN', `Unknown leave type "${dto.typeKey}"`);
    const staff = await this.repo.profileById(auth.outletId, dto.staffId);
    if (!staff) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff member not found');

    return this.repo.transaction(async (tx) => {
      await this.repo.lockStaff(tx, staff.id);
      const existing = await this.repo.approvedLeave([auth.outletId], dto.date, dto.date, staff.id, tx);
      if (existing.length) throw apiError(409, 'LEAVE_OVERLAP', 'This staff member already has approved leave that day', { leaveId: existing[0].id });

      if (type.paid) {
        const year = leaveYearOf(dto.date, cfg.leaveYearStartMonth);
        const m = String(cfg.leaveYearStartMonth).padStart(2, '0');
        const yearStart = `${year}-${m}-01`;
        const yearEnd = addDays(`${year + 1}-${m}-01`, -1);
        const row = await this.repo.leaveBalanceRow(staff.id, type.key, year, tx);
        const approved = await this.repo.leaveDaysSum(staff.id, type.key, 'APPROVED', yearStart, yearEnd, tx);
        const bal = leaveBalance(row?.entitled ?? type.perYear, row?.adjusted ?? 0, approved, 0);
        if (bal.available.lt(1)) {
          throw apiError(409, 'INSUFFICIENT_BALANCE', `Not enough ${type.name} leave left`, { typeKey: type.key, available: bal.available.toNumber() });
        }
      }

      const leave = await this.repo.createApprovedLeave(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        staffId: staff.id,
        typeKey: type.key,
        date: dto.date,
        reason: 'Marked by manager from attendance',
        decidedById: auth.userId,
        at: now,
      });
      const cancelled = await this.repo.cancelShiftsOn(tx, staff.id, dto.date);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'attendance.mark_leave',
        entity: 'LeaveRequest',
        entityId: leave.id,
        metadata: { staffId: staff.id, date: dto.date, typeKey: type.key, cancelledShifts: cancelled.count },
      });
      return { leave: { id: leave.id, staffId: staff.id, typeKey: type.key, date: dto.date, days: 1, status: 'APPROVED' as const }, cancelledShifts: cancelled.count };
    });
  }
}
