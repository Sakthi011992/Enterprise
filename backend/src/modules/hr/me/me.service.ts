import { Injectable } from '@nestjs/common';
import { StaffProfile } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor } from '../../../common/pricing/business-date';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { addDays, businessDayWindow } from '../../reservations/reservation-time';
import { isoOf, MIN_MS, num } from '../hr-common';
import { attendanceStatus, AttendanceStatus, leaveYearOf, mondayOf, workedFromEvents } from '../hr-math';
import { LeaveService } from '../leave/leave.service';
import { BalanceLine, LeaveView } from '../leave/leave.types';
import { RosterRepository } from '../roster/roster.repository';
import { ShiftViewService } from '../roster/shift-view.service';
import { ShiftView } from '../roster/roster.types';
import { StaffRepository } from '../staff/staff.repository';
import { StaffService } from '../staff/staff.service';
import { OfferSwapDto } from '../swaps/swaps.dto';
import { SwapsService } from '../swaps/swaps.service';
import { SwapView } from '../swaps/swaps.types';
import { MeRepository } from './me.repository';
import { RequestLeaveDto } from './me.dto';

export interface MeView {
  staff: { id: string; userId: string; name: string; roleKey: string; designation: string | null; outletId: string; whatsappConsent: boolean };
  today: {
    shift: ShiftView | null;
    /** Attendance status of today's shift (or of the session without a shift); null when there is neither. */
    status: { status: AttendanceStatus; lateMinutes: number } | null;
    clockedInAt: string | null;
    onBreak: boolean;
  };
  /** Published shifts from tomorrow to 14 days ahead (today's is in `today.shift`). */
  upcoming: ShiftView[];
  /** The staff member's line (amount + adjustment) of this week's DRAFT or LOCKED tip pool; 0 when there is none. */
  tipsThisWeek: number;
  leaveBalances: BalanceLine[];
  pendingLeave: LeaveView[];
  /** Swaps the caller offered (outgoing) and was offered (incoming); cancelled ones are left out. */
  swaps: { outgoing: SwapView[]; incoming: SwapView[] };
}

const FOUR_HOURS = 240 * MIN_MS;

/**
 * Self-service for a signed-in staff member with a StaffProfile at the current outlet (PLAN 2.4). Everything here
 * is scoped to the caller's own profile.
 */
@Injectable()
export class MeService {
  constructor(
    private repo: MeRepository,
    private rosterRepo: RosterRepository,
    private staffRepo: StaffRepository,
    private staff: StaffService,
    private leave: LeaveService,
    private swaps: SwapsService,
    private views: ShiftViewService,
    private config: HrConfigService,
  ) {}

  /** The caller's active profile at the current outlet, or 404 NOT_STAFF. */
  async profileOf(auth: AuthUser): Promise<StaffProfile> {
    const p = await this.staffRepo.findProfileByUser(auth.userId, auth.outletId);
    if (!p || !p.active) throw apiError(404, 'NOT_STAFF', 'You do not have a staff profile at this outlet');
    return p;
  }

  /** GET /hr/me */
  async me(auth: AuthUser, now = new Date()): Promise<MeView> {
    const profile = await this.profileOf(auth);
    const [rec] = await this.staff.profilesByIds([profile.id]);
    const [cfg, tz] = await Promise.all([this.config.get(auth.outletId), this.views.timezone(auth.outletId)]);
    const today = businessDateFor(now, tz, '05:00');
    const weekStart = mondayOf(today);
    const year = leaveYearOf(today, cfg.leaveYearStartMonth);

    const [shifts, tip, lookup, pendingLeave, swaps] = await Promise.all([
      this.rosterRepo.staffShiftsBetween(profile.id, today, addDays(today, 14)),
      this.repo.tipLine(auth.outletId, weekStart, profile.id),
      this.leave.balanceLines([profile.id], year, cfg),
      this.leave.pendingFor(profile.id, auth.outletId),
      this.swaps.forStaff(profile),
    ]);
    const published = shifts.filter((s) => s.status === 'PUBLISHED');
    const todayShift = published.find((s) => isoOf(s.date) === today) ?? null;
    const upcoming = published.filter((s) => isoOf(s.date) > today);

    // Attendance: from the start of the business day (or 4 h before the shift) up to now.
    const dayFrom = businessDayWindow(today, tz).from;
    const from = todayShift && todayShift.startAt.getTime() - FOUR_HOURS < dayFrom.getTime() ? new Date(todayShift.startAt.getTime() - FOUR_HOURS) : dayFrom;
    const events = await this.repo.attendanceEvents(profile.id, from, now);
    const worked = workedFromEvents(events, todayShift ?? undefined, now);
    let status: { status: AttendanceStatus; lateMinutes: number } | null = null;
    if (todayShift) {
      const r = attendanceStatus({
        shift: todayShift,
        events,
        now,
        lateGrace: cfg.lateGraceMinutes,
        absentAfter: cfg.absentAfterMinutes,
      });
      status = { status: r.status, lateMinutes: r.lateMinutes };
    } else if (worked.firstIn) {
      const st: AttendanceStatus = worked.missingClockOut ? 'MISSING_CLOCK_OUT' : worked.onBreak ? 'ON_BREAK' : worked.lastOut && !isOpen(events) ? 'DONE' : 'ON_SHIFT';
      status = { status: st, lateMinutes: 0 };
    }

    const [todayView, upcomingViews] = await Promise.all([
      todayShift ? this.views.view(todayShift, auth.outletId) : Promise.resolve(null),
      this.views.views(upcoming, auth.outletId, tz),
    ]);

    return {
      staff: {
        id: profile.id,
        userId: profile.userId,
        name: rec?.name ?? '',
        roleKey: profile.roleKey,
        designation: profile.designation,
        outletId: profile.outletId,
        whatsappConsent: profile.whatsappConsent,
      },
      today: { shift: todayView, status, clockedInAt: worked.firstIn ? worked.firstIn.toISOString() : null, onBreak: worked.onBreak },
      upcoming: upcomingViews,
      tipsThisWeek: tip ? num(tip.amount.plus(tip.adjustment)) : 0,
      leaveBalances: cfg.leaveTypes.map((t) => lookup(profile.id, t.key)),
      pendingLeave,
      swaps: { outgoing: swaps.filter((x) => x.direction === 'OUT'), incoming: swaps.filter((x) => x.direction === 'IN') },
    };
  }

  /** POST /hr/me/leave */
  async requestLeave(dto: RequestLeaveDto, auth: AuthUser): Promise<LeaveView> {
    return this.leave.request(await this.profileOf(auth), dto);
  }

  /** POST /hr/me/leave/:id/cancel */
  async cancelLeave(id: string, auth: AuthUser): Promise<LeaveView> {
    return this.leave.cancelOwn(await this.profileOf(auth), id);
  }

  /** POST /hr/me/swaps */
  async offerSwap(dto: OfferSwapDto, auth: AuthUser): Promise<SwapView> {
    return this.swaps.offer(await this.profileOf(auth), dto);
  }

  /** POST /hr/me/swaps/:id/accept */
  async acceptSwap(id: string, auth: AuthUser): Promise<SwapView> {
    return this.swaps.accept(await this.profileOf(auth), id);
  }

  /** POST /hr/me/swaps/:id/decline */
  async declineSwap(id: string, auth: AuthUser): Promise<SwapView> {
    return this.swaps.declineOffer(await this.profileOf(auth), id);
  }

  /** POST /hr/me/swaps/:id/cancel */
  async cancelSwap(id: string, auth: AuthUser): Promise<SwapView> {
    return this.swaps.cancelOffer(await this.profileOf(auth), id);
  }

  /** GET /hr/me/colleagues: a plain array (H-E's shape) of active staff of the outlet except the caller. */
  async colleagues(auth: AuthUser) {
    const me = await this.profileOf(auth);
    const all = await this.staff.profilesByOutlet(auth.outletId);
    return all
      .filter((s) => s.id !== me.id)
      .map((s) => ({ id: s.id, userId: s.userId, name: s.name, roleKey: s.roleKey, designation: s.designation }));
  }
}

/** True while the last non-voided clock event is an IN / break (an open session). */
function isOpen(events: readonly { type: string; voidedAt?: Date | null }[]): boolean {
  const live = events.filter((e) => !e.voidedAt && (e.type === 'CLOCK_IN' || e.type === 'CLOCK_OUT'));
  return live.length > 0 && live[live.length - 1].type === 'CLOCK_IN';
}
