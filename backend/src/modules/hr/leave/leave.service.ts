import { Injectable } from '@nestjs/common';
import { LeaveRequest, LeaveStatus, Prisma, Shift, StaffProfile } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { HrConfigValue } from '../../hr-config/hr-config.types';
import { addDays } from '../../reservations/reservation-time';
import { DATE_RE, isoOf, num, prettyDate } from '../hr-common';
import { clashFor, coverCandidates, leaveBalance, leaveDays, leaveYearOf, mondayOf } from '../hr-math';
import { HrSupportRepository } from '../hr-support.repository';
import { RosterRepository } from '../roster/roster.repository';
import { toCoverLeave, toCoverShift, weeklyMinutesByStaff } from '../roster/roster-math';
import { ShiftViewService } from '../roster/shift-view.service';
import { StaffRepository } from '../staff/staff.repository';
import { StaffService } from '../staff/staff.service';
import { StaffRecord } from '../staff/staff.types';
import { SwapsRepository } from '../swaps/swaps.repository';
import { AdjustBalanceDto, BalancesQueryDto, DeclineLeaveDto, ListLeaveQueryDto } from './leave.dto';
import { LeaveRepository } from './leave.repository';
import { BalanceLine, LeaveDecisionResult, LeaveView } from './leave.types';

const STATUSES: LeaveStatus[] = ['PENDING', 'APPROVED', 'DECLINED', 'CANCELLED'];

/** First and last date of a leave year (named after the calendar year it starts in). */
export function leaveYearRange(year: number, startMonth: number): { from: string; to: string } {
  const mm = String(startMonth).padStart(2, '0');
  return { from: `${year}-${mm}-01`, to: addDays(`${year + 1}-${mm}-01`, -1) };
}

/**
 * Leave (PLAN 2.4): requests with balance-after and clash, approve (cancels the shifts on those days) and decline,
 * balances and manual adjustments, and the request/cancel logic the self-service endpoints call.
 */
@Injectable()
export class LeaveService {
  constructor(
    private repo: LeaveRepository,
    private rosterRepo: RosterRepository,
    private staffRepo: StaffRepository,
    private staff: StaffService,
    private swaps: SwapsRepository,
    private support: HrSupportRepository,
    private config: HrConfigService,
    private views: ShiftViewService,
  ) {}

  // ===========================================================================
  // Reads
  // ===========================================================================

  /** GET /hr/leave */
  async list(q: ListLeaveQueryDto, auth: AuthUser): Promise<{ data: LeaveView[] }> {
    const statuses = (q.status ?? '')
      .split(',')
      .map((s) => s.trim().toUpperCase())
      .filter((s): s is LeaveStatus => (STATUSES as string[]).includes(s));
    if (q.from && !DATE_RE.test(q.from)) throw apiError(400, 'DATE_INVALID', 'Enter dates as YYYY-MM-DD');
    if (q.to && !DATE_RE.test(q.to)) throw apiError(400, 'DATE_INVALID', 'Enter dates as YYYY-MM-DD');
    const rows = await this.repo.list(auth.outletId, { statuses, from: q.from, to: q.to });
    return { data: await this.enrich(rows, auth.outletId) };
  }

  /** GET /hr/leave/balances */
  async balances(q: BalancesQueryDto, auth: AuthUser) {
    const [cfg, tz] = await Promise.all([this.config.get(auth.outletId), this.views.timezone(auth.outletId)]);
    const year = q.year ?? leaveYearOf(businessDateFor(new Date(), tz, '05:00'), cfg.leaveYearStartMonth);
    const records = await this.staff.profilesByOutlet(auth.outletId);
    const snap = await this.balanceLines(records.map((r) => r.id), year, cfg);
    return {
      year,
      types: cfg.leaveTypes.map((t) => ({ key: t.key, name: t.name, paid: t.paid, perYear: t.perYear })),
      data: records.map((r) => ({
        staff: { id: r.id, userId: r.userId, name: r.name, roleKey: r.roleKey },
        balances: cfg.leaveTypes.map((t) => snap(r.id, t.key)),
      })),
    };
  }

  /**
   * Balance lines of these staff for one leave year. Returns a lookup (staffId, typeKey) -> line. A person with no
   * stored balance row gets the configured yearly entitlement.
   */
  async balanceLines(staffIds: string[], year: number, cfg: HrConfigValue): Promise<(staffId: string, typeKey: string) => BalanceLine> {
    const range = leaveYearRange(year, cfg.leaveYearStartMonth);
    const [rows, taken] = await Promise.all([
      this.repo.balances(staffIds, year),
      this.repo.forStaffStartingBetween(staffIds, ['APPROVED', 'PENDING'], range.from, range.to),
    ]);
    return (staffId, typeKey) => {
      const type = cfg.leaveTypes.find((t) => t.key === typeKey);
      const row = rows.find((b) => b.staffId === staffId && b.typeKey === typeKey);
      const sum = (status: LeaveStatus) =>
        taken.filter((l) => l.staffId === staffId && l.typeKey === typeKey && l.status === status).reduce((a, l) => a.plus(l.days), new Prisma.Decimal(0));
      const entitled = row ? row.entitled : new Prisma.Decimal(type?.perYear ?? 0);
      const adjusted = row ? row.adjusted : new Prisma.Decimal(0);
      const approved = sum('APPROVED');
      const pending = sum('PENDING');
      const b = leaveBalance(entitled, adjusted, approved, pending);
      return {
        typeKey,
        typeName: type?.name ?? typeKey,
        paid: type?.paid ?? true,
        entitled: num(entitled),
        adjusted: num(adjusted),
        approved: num(approved),
        pending: num(pending),
        available: num(b.available),
        afterPending: num(b.afterPending),
      };
    };
  }

  // ===========================================================================
  // Decisions
  // ===========================================================================

  /** POST /hr/leave/:id/approve */
  async approve(id: string, auth: AuthUser): Promise<LeaveDecisionResult> {
    const req = await this.pending(id, auth.outletId);
    const days = Number(req.days.toString());
    const from = isoOf(req.fromDate);
    const to = isoOf(req.toDate);
    const { updated, cancelled } = await this.support.transaction(async (tx) => {
      const updated = await this.repo.update(tx, id, { status: 'APPROVED', decidedById: auth.userId, decidedAt: new Date() });
      // Full days cancel the rostered shifts on those dates; a half day leaves the shift for the manager to adjust.
      const cancelled = days >= 1 ? await this.rosterRepo.staffShiftsBetween(req.staffId, from, to, tx) : [];
      if (cancelled.length) {
        const ids = cancelled.map((s) => s.id);
        await this.rosterRepo.cancelShifts(tx, ids);
        await this.swaps.cancelOpenForShifts(tx, ids);
      }
      await this.notifyStaff(tx, req, auth, 'Leave approved', `Your ${from === to ? prettyDate(from) : `${prettyDate(from)} to ${prettyDate(to)}`} leave was approved.`);
      return { updated, cancelled };
    });
    const [request] = await this.enrich([updated], auth.outletId);
    const cancelledShifts = await this.views.views(cancelled.map((s) => ({ ...s, status: 'CANCELLED' as const })), auth.outletId);
    return { request, cancelledShifts };
  }

  /** POST /hr/leave/:id/decline */
  async decline(id: string, dto: DeclineLeaveDto, auth: AuthUser): Promise<LeaveView> {
    const req = await this.pending(id, auth.outletId);
    const updated = await this.support.transaction(async (tx) => {
      const row = await this.repo.update(tx, id, { status: 'DECLINED', decidedById: auth.userId, decidedAt: new Date() });
      const why = dto.reason?.trim();
      await this.notifyStaff(tx, req, auth, 'Leave declined', `Your leave from ${prettyDate(isoOf(req.fromDate))} was declined.${why ? ` ${why}` : ''}`);
      return row;
    });
    return (await this.enrich([updated], auth.outletId))[0];
  }

  /** PATCH /hr/leave/balances/:staffId */
  async adjust(staffId: string, dto: AdjustBalanceDto, auth: AuthUser): Promise<BalanceLine> {
    const profile = await this.staffRepo.findProfile(staffId, auth.outletId);
    if (!profile) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff member not found');
    const [cfg, tz] = await Promise.all([this.config.get(auth.outletId), this.views.timezone(auth.outletId)]);
    const type = cfg.leaveTypes.find((t) => t.key === dto.typeKey);
    if (!type) throw apiError(400, 'LEAVE_TYPE_INVALID', `Unknown leave type "${dto.typeKey}"`, { field: 'typeKey' });
    const reason = dto.reason?.trim();
    if (!reason) throw apiError(400, 'REASON_REQUIRED', 'Give a reason for the adjustment', { field: 'reason' });
    const year = dto.year ?? leaveYearOf(businessDateFor(new Date(), tz, '05:00'), cfg.leaveYearStartMonth);
    const before = await this.repo.findBalance(staffId, type.key, year);
    const after = new Prisma.Decimal(dto.adjusted);
    const beforeAdjusted = num(before?.adjusted ?? 0);
    await this.support.transaction(async (tx) => {
      await this.repo.upsertBalance(tx, {
        tenantId: auth.tenantId,
        staffId,
        typeKey: type.key,
        year,
        entitled: before ? before.entitled : new Prisma.Decimal(type.perYear),
        adjusted: after,
      });
      await this.support.createAudit(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'hr.leave.adjust',
        entity: 'LeaveBalance',
        entityId: staffId,
        metadata: { staffId, typeKey: type.key, year, before: beforeAdjusted, after: num(after), reason },
      });
    });
    return (await this.balanceLines([staffId], year, cfg))(staffId, type.key);
  }

  // ===========================================================================
  // Self-service (called by MeService)
  // ===========================================================================

  /** POST /hr/me/leave */
  async request(
    profile: StaffProfile,
    dto: { typeKey: string; fromDate: string; toDate: string; halfDay?: boolean; reason?: string | null },
  ): Promise<LeaveView> {
    const cfg = await this.config.get(profile.outletId);
    const type = cfg.leaveTypes.find((t) => t.key === dto.typeKey);
    if (!type) throw apiError(400, 'LEAVE_TYPE_INVALID', `Unknown leave type "${dto.typeKey}"`, { field: 'typeKey' });
    if (!DATE_RE.test(dto.fromDate) || !DATE_RE.test(dto.toDate) || dto.toDate < dto.fromDate) {
      throw apiError(400, 'DATE_INVALID', 'Enter valid dates; the end cannot be before the start');
    }
    if (dto.halfDay && dto.fromDate !== dto.toDate) throw apiError(400, 'HALF_DAY_RANGE', 'A half day needs a single date', { field: 'halfDay' });
    const days = leaveDays(dto.fromDate, dto.toDate, !!dto.halfDay);
    if ((await this.repo.activeForStaff(profile.id, dto.fromDate, dto.toDate)).length) {
      throw apiError(409, 'LEAVE_OVERLAP', 'You already have leave requested or approved on these dates');
    }
    if (type.paid) {
      const year = leaveYearOf(dto.fromDate, cfg.leaveYearStartMonth);
      const line = (await this.balanceLines([profile.id], year, cfg))(profile.id, type.key);
      if (days.gt(line.afterPending)) {
        throw apiError(409, 'INSUFFICIENT_BALANCE', `Only ${line.afterPending} ${type.name.toLowerCase()} leave day(s) left`, { available: line.afterPending, requested: num(days) });
      }
    }
    const [rec] = await this.staff.profilesByIds([profile.id]);
    const created = await this.support.transaction(async (tx) => {
      const row = await this.repo.create(tx, {
        tenantId: profile.tenantId,
        outletId: profile.outletId,
        staffId: profile.id,
        typeKey: type.key,
        fromDate: toDateOnly(dto.fromDate),
        toDate: toDateOnly(dto.toDate),
        days,
        reason: dto.reason?.trim() || null,
        status: 'PENDING',
      });
      await this.support.createNotification(tx, {
        tenantId: profile.tenantId,
        outletId: profile.outletId,
        userId: null,
        permissionKey: 'hr.leave',
        type: 'approval',
        title: 'Leave request',
        body: `${rec?.name ?? 'Staff'} · ${type.name} · ${prettyDate(dto.fromDate)}${dto.fromDate === dto.toDate ? '' : ` to ${prettyDate(dto.toDate)}`}`,
        data: { kind: 'leave', requestId: row.id },
      });
      return row;
    });
    return (await this.enrich([created], profile.outletId, false))[0];
  }

  /** POST /hr/me/leave/:id/cancel (PENDING only) */
  async cancelOwn(profile: StaffProfile, id: string): Promise<LeaveView> {
    const req = await this.repo.find(id, profile.outletId);
    if (!req || req.staffId !== profile.id) throw apiError(404, 'LEAVE_NOT_FOUND', 'Leave request not found');
    if (req.status !== 'PENDING') throw apiError(409, 'LEAVE_NOT_PENDING', 'Only a pending request can be cancelled');
    const updated = await this.support.transaction((tx) => this.repo.update(tx, id, { status: 'CANCELLED' }));
    return (await this.enrich([updated], profile.outletId, false))[0];
  }

  /** The staff member's own PENDING requests, as views (GET /hr/me). */
  async pendingFor(staffId: string, outletId: string): Promise<LeaveView[]> {
    const rows = await this.repo.list(outletId, { statuses: ['PENDING'], staffId });
    return this.enrich(rows, outletId, false);
  }

  // ===========================================================================
  // Internals
  // ===========================================================================

  private async pending(id: string, outletId: string): Promise<LeaveRequest> {
    const req = await this.repo.find(id, outletId);
    if (!req) throw apiError(404, 'LEAVE_NOT_FOUND', 'Leave request not found');
    if (req.status !== 'PENDING') throw apiError(409, 'LEAVE_NOT_PENDING', 'This request has already been decided');
    return req;
  }

  private async notifyStaff(tx: Prisma.TransactionClient, req: LeaveRequest, auth: AuthUser, title: string, body: string) {
    const [rec] = await this.staff.profilesByIds([req.staffId]);
    if (!rec) return;
    await this.support.createNotification(tx, {
      tenantId: auth.tenantId,
      outletId: req.outletId,
      userId: rec.userId,
      type: 'info',
      title,
      body,
      data: { kind: 'leave', requestId: req.id },
    });
  }

  /** Views with balance-after, clash and cover (the last two for PENDING requests only). */
  private async enrich(rows: LeaveRequest[], outletId: string, withRoster = true): Promise<LeaveView[]> {
    if (!rows.length) return [];
    const cfg = await this.config.get(outletId);
    const records = await this.staff.profilesByOutlet(outletId, { includeInactive: true });
    const byId = new Map<string, StaffRecord>(records.map((r) => [r.id, r] as const));

    // Balances, one lookup per leave year in play.
    const years = [...new Set(rows.map((r) => leaveYearOf(isoOf(r.fromDate), cfg.leaveYearStartMonth)))];
    const staffIds = [...new Set(rows.map((r) => r.staffId))];
    const lookups = new Map<number, (staffId: string, typeKey: string) => BalanceLine>();
    for (const y of years) lookups.set(y, await this.balanceLines(staffIds, y, cfg));

    // Roster context for the pending ones.
    // Self-service passes withRoster = false: clash and cover name colleagues, which staff must not see.
    const pendingRows = withRoster ? rows.filter((r) => r.status === 'PENDING') : [];
    let shifts: Shift[] = [];
    let leaves: { staffId: string; fromDate: string; toDate: string; status: string }[] = [];
    if (pendingRows.length) {
      const lo = addDays(mondayOf(pendingRows.map((r) => isoOf(r.fromDate)).sort()[0]), -1);
      const hi = addDays(mondayOf(pendingRows.map((r) => isoOf(r.toDate)).sort().reverse()[0]), 7);
      shifts = await this.rosterRepo.shiftsBetween(outletId, lo, hi);
      leaves = (await this.repo.approvedBetween(outletId, lo, hi)).map(toCoverLeave);
    }
    const coverShifts = shifts.map(toCoverShift);

    return rows.map((r) => {
      const from = isoOf(r.fromDate);
      const to = isoOf(r.toDate);
      const st = byId.get(r.staffId);
      const days = Number(r.days.toString());
      const year = leaveYearOf(from, cfg.leaveYearStartMonth);
      const line = lookups.get(year)?.(r.staffId, r.typeKey);
      let balanceAfter: number | null = null;
      if (line) {
        if (r.status === 'PENDING') balanceAfter = num(new Prisma.Decimal(line.available).minus(days));
        else if (r.status === 'APPROVED') balanceAfter = line.available;
      }
      let clash: LeaveView['clash'] = null;
      let cover: LeaveView['cover'] = null;
      if (r.status === 'PENDING' && st && withRoster) {
        clash = clashFor({ staffId: r.staffId, fromDate: from, toDate: to }, coverShifts, leaves, records, cfg.roles);
        const first = shifts.filter((s) => s.staffId === r.staffId && isoOf(s.date) >= from && isoOf(s.date) <= to)[0];
        if (first) {
          const weekly = weeklyMinutesByStaff(shifts, mondayOf(isoOf(first.date)), first.id);
          const found = coverCandidates(toCoverShift(first), records, coverShifts, leaves, weekly);
          cover = { shiftId: first.id, date: isoOf(first.date), candidates: found.map((c) => ({ id: c.id, name: c.name })) };
        }
      }
      const type = cfg.leaveTypes.find((t) => t.key === r.typeKey);
      return {
        id: r.id,
        staff: { id: r.staffId, userId: st?.userId ?? '', name: st?.name ?? 'Unknown', roleKey: st?.roleKey ?? '' },
        typeKey: r.typeKey,
        typeName: type?.name ?? r.typeKey,
        fromDate: from,
        toDate: to,
        days,
        halfDay: days === 0.5,
        reason: r.reason,
        status: r.status,
        decidedAt: r.decidedAt ? r.decidedAt.toISOString() : null,
        createdAt: r.createdAt.toISOString(),
        balanceAfter,
        clash,
        cover,
      };
    });
  }
}
