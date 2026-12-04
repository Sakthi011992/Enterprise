import { Injectable } from '@nestjs/common';
import { Prisma, Shift, ShiftTemplate } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { normalisePhone } from '../../queue/queue-math';
import { QueueMessagingService } from '../../queue-messaging/queue-messaging.service';
import { addDays, businessDayWindow } from '../../reservations/reservation-time';
import { canEdit, DATE_RE, diffDays, isoOf, localHHMM, minutesBetween, num, prettyDate, shortDate } from '../hr-common';
import { coverCandidates, CoverShift, forecastSales, labourCost, mondayOf, overlaps, shiftInstants, weekDates, weekHours } from '../hr-math';
import { HrSupportRepository } from '../hr-support.repository';
import { LeaveRepository } from '../leave/leave.repository';
import { StaffRepository } from '../staff/staff.repository';
import { StaffService } from '../staff/staff.service';
import { SwapsRepository } from '../swaps/swaps.repository';
import { CopyWeekDto, CreateShiftDto, PublishDto, RosterQueryDto, UpdateShiftDto } from './roster.dto';
import { RosterRepository } from './roster.repository';
import { overHours, toShiftView, weeklyMinutes, weeklyMinutesByStaff } from './roster-math';
import { RosterStaffRow, RosterWeek, ShiftView } from './roster.types';
import { ShiftViewService } from './shift-view.service';

const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;

interface Resolved {
  startAt: Date;
  endAt: Date;
  templateId: string | null;
  stationId: string | null;
  breakMinutes: number;
  note: string | null;
}

export interface CoverCandidate {
  id: string;
  userId: string;
  name: string;
  roleKey: string;
  designation: string | null;
  /** Scheduled minutes in the shift's week, breaks excluded, before this shift. */
  weeklyMinutes: number;
  maxWeeklyHours: number;
}

/**
 * Roster (PLAN 2.4): the week view with labour cost, shift create/edit/cancel with overlap, leave and weekly-hours
 * checks (the hours rule can be forced, audited), copy week, publish and cover candidates.
 */
@Injectable()
export class RosterService {
  constructor(
    private repo: RosterRepository,
    private staffRepo: StaffRepository,
    private staff: StaffService,
    private leave: LeaveRepository,
    private swaps: SwapsRepository,
    private support: HrSupportRepository,
    private config: HrConfigService,
    private messaging: QueueMessagingService,
    private views: ShiftViewService,
  ) {}

  // ===========================================================================
  // Week view
  // ===========================================================================

  /** GET /hr/roster */
  async roster(q: RosterQueryDto, auth: AuthUser): Promise<RosterWeek> {
    const tz = await this.views.timezone(auth.outletId);
    const anyDate = q.weekStart ?? businessDateFor(new Date(), tz, '05:00');
    if (!DATE_RE.test(anyDate)) throw apiError(400, 'DATE_INVALID', 'Enter the week as YYYY-MM-DD');
    const weekStart = mondayOf(anyDate);
    const dates = weekDates(weekStart);

    const histFrom = addDays(weekStart, -28);
    const histTo = addDays(weekStart, -1);
    const [records, shifts, stations, templates, orders] = await Promise.all([
      this.staff.profilesByOutlet(auth.outletId, { includeInactive: true }),
      this.repo.shiftsBetween(auth.outletId, weekStart, dates[6]),
      this.staffRepo.listStations(auth.outletId),
      this.staffRepo.listTemplates(auth.outletId),
      this.repo.paidOrdersBetween(auth.outletId, businessDayWindow(histFrom, tz).from, businessDayWindow(histTo, tz).to),
    ]);

    const ctx = {
      tz,
      staff: new Map(records.map((r) => [r.id, r] as const)),
      stations: new Map(stations.map((s) => [s.id, s] as const)),
      templates: new Map(templates.map((t) => [t.id, t] as const)),
    };
    const rows: RosterStaffRow[] = records
      .filter((r) => r.active || shifts.some((s) => s.staffId === r.id))
      .map((r) => {
        const mine = shifts.filter((s) => s.staffId === r.id);
        const minutes = weekHours(mine);
        return {
          id: r.id,
          userId: r.userId,
          name: r.name,
          roleKey: r.roleKey,
          designation: r.designation,
          active: r.active,
          maxWeeklyHours: r.maxWeeklyHours,
          shifts: mine.map((s) => toShiftView(s, ctx)),
          minutes,
          overHours: overHours(minutes, r.maxWeeklyHours),
        };
      });

    // Forecast: average net sales of the same weekday over the last four weeks (PAID orders, ex tax).
    const history = new Map<string, Prisma.Decimal>();
    for (const o of orders) {
      if (!o.paidAt) continue;
      const d = businessDateFor(o.paidAt, tz, '05:00');
      history.set(d, (history.get(d) ?? new Prisma.Decimal(0)).plus(o.subtotal).minus(o.discountTotal));
    }
    const forecast = forecastSales([...history].map(([date, net]) => ({ date, net })), dates);

    const costOf = new Map(records.map((r) => [r.id, r.hourlyCost] as const));
    const days = dates.map((date) => {
      const cost = shifts
        .filter((s) => isoOf(s.date) === date && costOf.get(s.staffId))
        .reduce((a, s) => a.plus(new Prisma.Decimal(costOf.get(s.staffId) as Prisma.Decimal).times(weekHours([s])).div(60)), new Prisma.Decimal(0));
      return { date, forecastSales: forecast[date] ?? null, scheduledCost: num(cost) };
    });

    // Labour %: cost and forecast over the days that have a forecast, so a day without history doesn't skew it.
    const forecastDays = new Set(days.filter((d) => d.forecastSales !== null).map((d) => d.date));
    const forecastTotal = days.reduce((a, d) => a + (d.forecastSales ?? 0), 0);
    const uncosted = labourCost({ scheduled: rows.map((r) => ({ minutes: r.minutes, hourlyCost: costOf.get(r.id) ?? null })), forecastSales: null }).uncostedStaff;
    const pct = labourCost({
      scheduled: rows.map((r) => ({
        minutes: weekHours(shifts.filter((s) => s.staffId === r.id && forecastDays.has(isoOf(s.date)))),
        hourlyCost: costOf.get(r.id) ?? null,
      })),
      forecastSales: forecastDays.size ? forecastTotal : null,
    }).percent;

    return {
      weekStart,
      staff: rows,
      days,
      labourCostPercent: pct,
      uncostedStaff: uncosted,
      published: shifts.some((s) => s.status === 'PUBLISHED'),
      hasDraftChanges: shifts.some((s) => s.status === 'DRAFT'),
    };
  }

  // ===========================================================================
  // Shifts
  // ===========================================================================

  /** POST /hr/shifts */
  async createShift(dto: CreateShiftDto, auth: AuthUser): Promise<ShiftView> {
    const tz = await this.views.timezone(auth.outletId);
    const profile = await this.staffRepo.findProfile(dto.staffId, auth.outletId);
    if (!profile) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff member not found');
    if (!profile.active) throw apiError(400, 'STAFF_INACTIVE', 'This staff member is inactive');
    if (!DATE_RE.test(dto.date)) throw apiError(400, 'DATE_INVALID', 'Enter the date as YYYY-MM-DD');
    const r = await this.resolve(
      { date: dto.date, templateId: dto.templateId, startTime: dto.startTime, endTime: dto.endTime, stationId: dto.stationId, breakMinutes: dto.breakMinutes, note: dto.note },
      undefined,
      tz,
      auth.outletId,
    );
    const rules = await this.checkRules(profile, dto.date, r, undefined, !!dto.force, auth);
    const row = await this.support.transaction(async (tx) => {
      const created = await this.repo.createShift(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        staffId: profile.id,
        date: toDateOnly(dto.date),
        startAt: r.startAt,
        endAt: r.endAt,
        templateId: r.templateId,
        stationId: r.stationId,
        breakMinutes: r.breakMinutes,
        note: r.note,
        status: 'DRAFT',
        createdById: auth.userId,
      });
      if (rules.forced) await this.auditForce(tx, created, rules.forced, auth);
      return created;
    });
    return this.views.view(row, auth.outletId);
  }

  /** PATCH /hr/shifts/:id */
  async updateShift(id: string, dto: UpdateShiftDto, auth: AuthUser): Promise<ShiftView> {
    const shift = await this.repo.findShift(id, auth.outletId);
    if (!shift) throw apiError(404, 'SHIFT_NOT_FOUND', 'Shift not found');
    if (shift.status === 'CANCELLED') throw apiError(409, 'SHIFT_CANCELLED', 'This shift was cancelled');
    const tz = await this.views.timezone(auth.outletId);

    const staffId = dto.staffId ?? shift.staffId;
    const profile = await this.staffRepo.findProfile(staffId, auth.outletId);
    if (!profile) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff member not found');
    if (staffId !== shift.staffId && !profile.active) throw apiError(400, 'STAFF_INACTIVE', 'This staff member is inactive');
    const date = dto.date ?? isoOf(shift.date);
    if (!DATE_RE.test(date)) throw apiError(400, 'DATE_INVALID', 'Enter the date as YYYY-MM-DD');

    const r = await this.resolve(
      {
        date,
        templateId: dto.templateId,
        startTime: dto.startTime,
        endTime: dto.endTime,
        stationId: dto.stationId,
        breakMinutes: dto.breakMinutes,
        note: dto.note,
      },
      shift,
      tz,
      auth.outletId,
    );

    const timingChanged =
      staffId !== shift.staffId || date !== isoOf(shift.date) || r.startAt.getTime() !== shift.startAt.getTime() || r.endAt.getTime() !== shift.endAt.getTime();
    const changed =
      timingChanged ||
      r.templateId !== shift.templateId ||
      r.stationId !== shift.stationId ||
      r.breakMinutes !== shift.breakMinutes ||
      r.note !== shift.note;
    if (!changed) return this.views.view(shift, auth.outletId);

    const rules = timingChanged || r.breakMinutes !== shift.breakMinutes ? await this.checkRules(profile, date, r, shift.id, !!dto.force, auth) : { forced: null };
    const wasPublished = shift.status === 'PUBLISHED';
    const row = await this.support.transaction(async (tx) => {
      const updated = await this.repo.updateShift(tx, shift.id, {
        staffId,
        date: toDateOnly(date),
        startAt: r.startAt,
        endAt: r.endAt,
        templateId: r.templateId,
        stationId: r.stationId,
        breakMinutes: r.breakMinutes,
        note: r.note,
        // A published shift that changes goes back to DRAFT; the staff member hears about it on the next publish.
        status: wasPublished ? 'DRAFT' : shift.status,
      });
      if (timingChanged) await this.swaps.cancelOpenForShifts(tx, [shift.id]);
      if (rules.forced) await this.auditForce(tx, updated, rules.forced, auth);
      if (wasPublished && staffId !== shift.staffId) {
        const old = (await this.staff.profilesByIds([shift.staffId]))[0];
        if (old) await this.notifyCancelled(tx, shift, old.userId, auth, tz, 'reassigned');
      }
      return updated;
    });
    return this.views.view(row, auth.outletId);
  }

  /** DELETE /hr/shifts/:id: the shift becomes CANCELLED. */
  async cancelShift(id: string, auth: AuthUser): Promise<ShiftView> {
    const shift = await this.repo.findShift(id, auth.outletId);
    if (!shift) throw apiError(404, 'SHIFT_NOT_FOUND', 'Shift not found');
    if (shift.status === 'CANCELLED') return this.views.view(shift, auth.outletId);
    const tz = await this.views.timezone(auth.outletId);
    const holder = (await this.staff.profilesByIds([shift.staffId]))[0];
    const row = await this.support.transaction(async (tx) => {
      const updated = await this.repo.updateShift(tx, shift.id, { status: 'CANCELLED' });
      await this.swaps.cancelOpenForShifts(tx, [shift.id]);
      if (shift.status === 'PUBLISHED' && holder) await this.notifyCancelled(tx, shift, holder.userId, auth, tz, 'cancelled');
      return updated;
    });
    return this.views.view(row, auth.outletId);
  }

  // ===========================================================================
  // Copy week and publish
  // ===========================================================================

  /** POST /hr/roster/copy-week */
  async copyWeek(dto: CopyWeekDto, auth: AuthUser): Promise<{ created: number; skipped: { staffId: string; date: string; reason: string }[] }> {
    const { fromWeekStart: from, toWeekStart: to } = dto;
    for (const d of [from, to]) {
      if (!DATE_RE.test(d) || mondayOf(d) !== d) throw apiError(400, 'WEEK_INVALID', 'Weeks start on a Monday (YYYY-MM-DD)');
    }
    if (from === to) throw apiError(400, 'WEEK_INVALID', 'Choose a different week to copy into');
    const tz = await this.views.timezone(auth.outletId);
    const toEnd = addDays(to, 6);
    const [source, records, leaves, existing] = await Promise.all([
      this.repo.shiftsBetween(auth.outletId, from, addDays(from, 6)),
      this.staff.profilesByOutlet(auth.outletId, { includeInactive: true }),
      this.leave.approvedBetween(auth.outletId, to, toEnd),
      this.repo.shiftsBetween(auth.outletId, addDays(to, -1), toEnd),
    ]);
    const byId = new Map(records.map((r) => [r.id, r] as const));
    const skipped: { staffId: string; date: string; reason: string }[] = [];
    const toCreate: Prisma.ShiftUncheckedCreateInput[] = [];
    const taken: { staffId: string; startAt: Date; endAt: Date }[] = existing.map((s) => ({ staffId: s.staffId, startAt: s.startAt, endAt: s.endAt }));

    for (const s of source) {
      const date = addDays(to, diffDays(from, isoOf(s.date)));
      const p = byId.get(s.staffId);
      if (!p || !p.active) {
        skipped.push({ staffId: s.staffId, date, reason: 'INACTIVE' });
        continue;
      }
      if (leaves.some((l) => l.staffId === s.staffId && isoOf(l.fromDate) <= date && date <= isoOf(l.toDate))) {
        skipped.push({ staffId: s.staffId, date, reason: 'ON_LEAVE' });
        continue;
      }
      const { startAt, endAt } = shiftInstants(date, localHHMM(s.startAt, tz), localHHMM(s.endAt, tz), tz);
      if (taken.some((t) => t.staffId === s.staffId && overlaps(t, { startAt, endAt }))) {
        skipped.push({ staffId: s.staffId, date, reason: 'OVERLAP' });
        continue;
      }
      taken.push({ staffId: s.staffId, startAt, endAt });
      toCreate.push({
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        staffId: s.staffId,
        date: toDateOnly(date),
        startAt,
        endAt,
        templateId: s.templateId,
        stationId: s.stationId,
        breakMinutes: s.breakMinutes,
        note: s.note,
        status: 'DRAFT',
        createdById: auth.userId,
      });
    }
    const created = await this.support.transaction((tx) => this.repo.createShifts(tx, toCreate));
    return { created, skipped };
  }

  /**
   * POST /hr/roster/publish: DRAFT shifts of the week become PUBLISHED; each affected staff member gets their
   * whole week as a Notification and, with consent, a phone and WhatsApp publishing on, a STAFF_ROSTER message.
   * `notified` = staff notified in the app. Extra keys: `whatsapp` (messages queued) and `skippedWhatsapp`.
   */
  async publish(dto: PublishDto, auth: AuthUser) {
    if (!DATE_RE.test(dto.weekStart)) throw apiError(400, 'DATE_INVALID', 'Enter the week as YYYY-MM-DD');
    const weekStart = mondayOf(dto.weekStart);
    const weekEnd = addDays(weekStart, 6);
    const drafts = await this.repo.draftsBetween(auth.outletId, weekStart, weekEnd);
    const skippedWhatsapp: { staffId: string; name: string; reason: 'NO_CONSENT' | 'NO_PHONE' | 'WHATSAPP_DISABLED' }[] = [];
    if (!drafts.length) return { published: 0, notified: 0, whatsapp: 0, skippedWhatsapp };

    const tz = await this.views.timezone(auth.outletId);
    const [cfg, outlet, weekShifts] = await Promise.all([
      this.config.get(auth.outletId),
      this.support.findOutlet(auth.outletId),
      this.repo.shiftsBetween(auth.outletId, weekStart, weekEnd),
    ]);
    const staffIds = [...new Set(drafts.map((s) => s.staffId))];
    const records = (await this.staff.profilesByIds(staffIds)).filter((r) => r.active);
    const shiftViews = await this.views.views(weekShifts, auth.outletId, tz);
    const now = new Date();

    let notified = 0;
    let whatsapp = 0;
    await this.support.transaction(async (tx) => {
      await this.repo.publishShifts(tx, drafts.map((s) => s.id), now);
      for (const rec of records) {
        await this.support.createNotification(tx, {
          tenantId: auth.tenantId,
          outletId: auth.outletId,
          userId: rec.userId,
          type: 'info',
          title: 'Your roster is published',
          body: `Your shifts for the week of ${shortDate(weekStart)} are ready.`,
          data: { kind: 'roster', weekStart },
        });
        notified += 1;
        if (!cfg.publishViaWhatsapp) continue;
        if (!rec.whatsappConsent) {
          skippedWhatsapp.push({ staffId: rec.id, name: rec.name, reason: 'NO_CONSENT' });
          continue;
        }
        const phone = rec.phone ? normalisePhone(rec.phone) : null;
        if (!phone) {
          skippedWhatsapp.push({ staffId: rec.id, name: rec.name, reason: 'NO_PHONE' });
          continue;
        }
        const lines = shiftViews
          .filter((v) => v.staff.id === rec.id)
          .sort((a, b) => a.startAt.localeCompare(b.startAt))
          .map((v) => `${prettyDate(v.date)} ${v.startTime}-${v.endTime}${v.station ? ` · ${v.station.name}` : ''}`);
        const sent = await this.messaging.enqueueStaff(tx, {
          tenantId: auth.tenantId,
          outletId: auth.outletId,
          toE164: phone,
          vars: { name: rec.name, outlet: outlet?.name ?? '', week: shortDate(weekStart), shifts: lines.join('\n') },
        });
        if (sent) whatsapp += 1;
        else skippedWhatsapp.push({ staffId: rec.id, name: rec.name, reason: 'WHATSAPP_DISABLED' });
      }
    });
    return { published: drafts.length, notified, whatsapp, skippedWhatsapp };
  }

  // ===========================================================================
  // Cover
  // ===========================================================================

  /** GET /hr/cover?shiftId= */
  async cover(shiftId: string, auth: AuthUser): Promise<{ data: CoverCandidate[] }> {
    const shift = await this.repo.findShift(shiftId, auth.outletId);
    if (!shift) throw apiError(404, 'SHIFT_NOT_FOUND', 'Shift not found');
    const date = isoOf(shift.date);
    const weekStart = mondayOf(date);
    const [records, nearby, leaves] = await Promise.all([
      this.staff.profilesByOutlet(auth.outletId, { includeInactive: true }),
      this.repo.shiftsBetween(auth.outletId, addDays(weekStart, -1), addDays(weekStart, 7)),
      this.leave.approvedBetween(auth.outletId, date, date),
    ]);
    const weekly = weeklyMinutesByStaff(nearby, weekStart, shift.id);
    const found = coverCandidates(toCoverShift(shift), records, nearby.map(toCoverShift), leaves.map(toCoverLeave), weekly);
    return {
      data: found.map((s) => ({
        id: s.id,
        userId: s.userId,
        name: s.name,
        roleKey: s.roleKey,
        designation: s.designation,
        weeklyMinutes: weekly[s.id] ?? 0,
        maxWeeklyHours: s.maxWeeklyHours,
      })),
    };
  }

  // ===========================================================================
  // Rules
  // ===========================================================================

  /** Turns the dto (or the existing shift plus the dto) into instants and the stored fields. */
  private async resolve(
    input: { date: string; templateId?: string | null; startTime?: string; endTime?: string; stationId?: string | null; breakMinutes?: number; note?: string | null },
    existing: Shift | undefined,
    tz: string,
    outletId: string,
  ): Promise<Resolved> {
    let template: ShiftTemplate | null = null;
    if (input.templateId) {
      template = await this.staffRepo.findTemplate(input.templateId, outletId);
      if (!template || !template.active) throw apiError(400, 'TEMPLATE_INVALID', 'Unknown or inactive shift template', { field: 'templateId' });
    }
    let start: string | undefined;
    let end: string | undefined;
    if (template) {
      start = template.startTime;
      end = template.endTime;
    } else if (input.startTime !== undefined || input.endTime !== undefined) {
      start = input.startTime ?? (existing ? localHHMM(existing.startAt, tz) : undefined);
      end = input.endTime ?? (existing ? localHHMM(existing.endAt, tz) : undefined);
    } else if (existing) {
      start = localHHMM(existing.startAt, tz);
      end = localHHMM(existing.endAt, tz);
    }
    if (!start || !end || !HHMM.test(start) || !HHMM.test(end) || start === end) {
      throw apiError(400, 'TIME_INVALID', 'Choose a template or enter a start and end time', { field: 'startTime' });
    }
    const { startAt, endAt } = shiftInstants(input.date, start, end, tz);
    const stationId = input.stationId === undefined ? (existing?.stationId ?? null) : input.stationId;
    if (stationId) {
      const st = await this.staffRepo.findStation(stationId, outletId);
      if (!st || (!st.active && stationId !== existing?.stationId)) throw apiError(400, 'STATION_INVALID', 'Unknown or inactive station', { field: 'stationId' });
    }
    const templateId = template ? template.id : input.templateId === null || input.startTime !== undefined || input.endTime !== undefined ? null : (existing?.templateId ?? null);
    const breakMinutes = input.breakMinutes ?? template?.breakMinutes ?? existing?.breakMinutes ?? 30;
    if (breakMinutes < 0 || breakMinutes >= minutesBetween(startAt, endAt)) throw apiError(400, 'BREAK_INVALID', 'The break must be shorter than the shift', { field: 'breakMinutes' });
    const noteRaw = input.note === undefined ? (existing?.note ?? null) : input.note;
    const note = noteRaw?.trim() ? noteRaw.trim().slice(0, 140) : null;
    return { startAt, endAt, templateId, stationId: stationId ?? null, breakMinutes, note };
  }

  /**
   * ON_LEAVE, SHIFT_OVERLAP and OVER_WEEKLY_HOURS (409). Only the hours rule can be forced (needs hr.roster EDIT);
   * `forced` then carries what was overridden, for the audit trail.
   */
  private async checkRules(
    profile: { id: string; maxWeeklyHours: number },
    date: string,
    r: Pick<Resolved, 'startAt' | 'endAt' | 'breakMinutes'>,
    excludeId: string | undefined,
    force: boolean,
    auth: AuthUser,
  ): Promise<{ forced: { rule: 'OVER_WEEKLY_HOURS'; scheduledMinutes: number; limitMinutes: number } | null }> {
    const onLeave = (await this.leave.activeForStaff(profile.id, date, date)).some((l) => l.status === 'APPROVED');
    if (onLeave) throw apiError(409, 'ON_LEAVE', 'This staff member is on approved leave that day', { staffId: profile.id, date });
    const clash = await this.repo.overlapping(profile.id, r.startAt, r.endAt, excludeId);
    if (clash) throw apiError(409, 'SHIFT_OVERLAP', 'This overlaps another shift of the same person', { shiftId: clash.id });
    const weekStart = mondayOf(date);
    const week = await this.repo.staffShiftsBetween(profile.id, weekStart, addDays(weekStart, 6));
    const scheduledMinutes = weeklyMinutes(week, profile.id, weekStart, excludeId) + weekHours([{ startAt: r.startAt, endAt: r.endAt, breakMinutes: r.breakMinutes }]);
    const limitMinutes = profile.maxWeeklyHours * 60;
    if (scheduledMinutes <= limitMinutes) return { forced: null };
    if (!force) throw apiError(409, 'OVER_WEEKLY_HOURS', 'This takes the week over the weekly hours limit', { scheduledMinutes, limitMinutes });
    if (!canEdit(auth, 'hr.roster')) throw apiError(403, 'FORCE_NOT_ALLOWED', 'You cannot override the weekly hours limit');
    return { forced: { rule: 'OVER_WEEKLY_HOURS', scheduledMinutes, limitMinutes } };
  }

  private auditForce(tx: Prisma.TransactionClient, shift: Shift, forced: { rule: string; scheduledMinutes: number; limitMinutes: number }, auth: AuthUser) {
    return this.support.createAudit(tx, {
      tenantId: auth.tenantId,
      actorId: auth.userId,
      action: 'hr.shift.force',
      entity: 'Shift',
      entityId: shift.id,
      metadata: { ...forced, staffId: shift.staffId, date: isoOf(shift.date), outletId: shift.outletId },
    });
  }

  private notifyCancelled(tx: Prisma.TransactionClient, shift: Shift, userId: string, auth: AuthUser, _tz: string, what: 'cancelled' | 'reassigned') {
    return this.support.createNotification(tx, {
      tenantId: auth.tenantId,
      outletId: auth.outletId,
      userId,
      type: 'alert',
      title: what === 'cancelled' ? 'A shift was cancelled' : 'A shift was reassigned',
      body: `Your shift on ${prettyDate(isoOf(shift.date))} was ${what}.`,
      data: { kind: 'roster', shiftId: shift.id, date: isoOf(shift.date) },
    });
  }
}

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
