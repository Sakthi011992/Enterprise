import { Injectable } from '@nestjs/common';
import { Prisma, ShiftSwap, StaffProfile, SwapStatus } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { isoOf, prettyDate } from '../hr-common';
import { HrSupportRepository } from '../hr-support.repository';
import { RosterRepository } from '../roster/roster.repository';
import { RosterService } from '../roster/roster.service';
import { ShiftViewService } from '../roster/shift-view.service';
import { StaffRepository } from '../staff/staff.repository';
import { StaffService } from '../staff/staff.service';
import { ApproveSwapDto, ListSwapsQueryDto, OfferSwapDto } from './swaps.dto';
import { OPEN_SWAP_STATUSES, SwapsRepository } from './swaps.repository';
import { SwapView } from './swaps.types';

const ALL: SwapStatus[] = ['OFFERED', 'ACCEPTED', 'APPROVED', 'DECLINED', 'CANCELLED'];

/**
 * Shift swaps (PLAN 2.4, D-9): offered by a staff member, accepted by the colleague, approved by a manager, who
 * re-checks leave, overlap and weekly hours before the shift moves.
 */
@Injectable()
export class SwapsService {
  constructor(
    private repo: SwapsRepository,
    private rosterRepo: RosterRepository,
    private roster: RosterService,
    private staffRepo: StaffRepository,
    private staff: StaffService,
    private support: HrSupportRepository,
    private views: ShiftViewService,
  ) {}

  // ---- manager ---------------------------------------------------------------------------------------------

  /** GET /hr/swaps */
  async list(q: ListSwapsQueryDto, auth: AuthUser): Promise<{ data: SwapView[] }> {
    const parsed = (q.status ?? '')
      .split(',')
      .map((s) => s.trim().toUpperCase())
      .filter((s): s is SwapStatus => (ALL as string[]).includes(s));
    const rows = await this.repo.list(auth.outletId, parsed.length ? parsed : OPEN_SWAP_STATUSES);
    return { data: await this.toViews(rows, auth.outletId) };
  }

  /** POST /hr/swaps/:id/approve */
  async approve(id: string, dto: ApproveSwapDto, auth: AuthUser): Promise<SwapView> {
    const swap = await this.mustFind(id, auth.outletId);
    if (swap.status !== 'ACCEPTED') throw apiError(409, 'SWAP_NOT_ACCEPTED', 'The colleague has not accepted this swap yet');
    const shift = await this.rosterRepo.findShift(swap.shiftId, auth.outletId);
    if (!shift || shift.status === 'CANCELLED' || shift.staffId !== swap.fromStaffId) {
      throw apiError(409, 'SWAP_STALE', 'The shift has changed since it was offered');
    }
    if (shift.startAt.getTime() <= Date.now()) throw apiError(409, 'SHIFT_PAST', 'This shift has already started');
    const to = await this.staffRepo.findProfile(swap.toStaffId, auth.outletId);
    if (!to || !to.active) throw apiError(409, 'SWAP_STALE', 'The colleague is no longer active');
    const rules = await this.roster.checkRules(to, isoOf(shift.date), shift, shift.id, !!dto.force, auth);

    const updated = await this.support.transaction(async (tx) => {
      await this.rosterRepo.updateShift(tx, shift.id, { staffId: to.id });
      const row = await this.repo.update(tx, swap.id, { status: 'APPROVED', decidedById: auth.userId });
      await this.repo.cancelOpenForShifts(tx, [shift.id], swap.id);
      if (rules.forced) {
        await this.support.createAudit(tx, {
          tenantId: auth.tenantId,
          actorId: auth.userId,
          action: 'hr.shift.force',
          entity: 'ShiftSwap',
          entityId: swap.id,
          metadata: { ...rules.forced, staffId: to.id, shiftId: shift.id, date: isoOf(shift.date) },
        });
      }
      await this.notifyBoth(tx, swap, auth, 'Shift swap approved', `The swap of ${prettyDate(isoOf(shift.date))} was approved.`);
      return row;
    });
    return (await this.toViews([updated], auth.outletId))[0];
  }

  /** POST /hr/swaps/:id/decline */
  async decline(id: string, auth: AuthUser): Promise<SwapView> {
    const swap = await this.mustFind(id, auth.outletId);
    if (!OPEN_SWAP_STATUSES.includes(swap.status)) throw apiError(409, 'SWAP_NOT_OPEN', 'This swap has already been decided');
    const updated = await this.support.transaction(async (tx) => {
      const row = await this.repo.update(tx, swap.id, { status: 'DECLINED', decidedById: auth.userId });
      await this.notifyBoth(tx, swap, auth, 'Shift swap declined', 'The manager declined the shift swap.');
      return row;
    });
    return (await this.toViews([updated], auth.outletId))[0];
  }

  // ---- self-service (MeService) ----------------------------------------------------------------------------

  /** POST /hr/me/swaps */
  async offer(profile: StaffProfile, dto: OfferSwapDto): Promise<SwapView> {
    const shift = await this.rosterRepo.findShift(dto.shiftId, profile.outletId);
    if (!shift || shift.staffId !== profile.id || shift.status === 'CANCELLED') throw apiError(404, 'SHIFT_NOT_FOUND', 'Shift not found');
    if (shift.status !== 'PUBLISHED') throw apiError(409, 'SHIFT_NOT_PUBLISHED', 'Only published shifts can be swapped');
    if (shift.startAt.getTime() <= Date.now()) throw apiError(409, 'SHIFT_PAST', 'This shift has already started');
    const to = await this.staffRepo.findProfile(dto.toStaffId, profile.outletId);
    if (!to || !to.active || to.id === profile.id) throw apiError(404, 'COLLEAGUE_NOT_FOUND', 'Colleague not found');
    if (await this.repo.openForShift(shift.id)) throw apiError(409, 'SWAP_EXISTS', 'This shift already has an open swap');
    const [me, colleague] = await this.staff.profilesByIds([profile.id, to.id]).then((r) => [r.find((x) => x.id === profile.id), r.find((x) => x.id === to.id)]);
    const row = await this.support.transaction(async (tx) => {
      const created = await this.repo.create(tx, {
        tenantId: profile.tenantId,
        outletId: profile.outletId,
        shiftId: shift.id,
        fromStaffId: profile.id,
        toStaffId: to.id,
        note: dto.note?.trim() || null,
        status: 'OFFERED',
      });
      if (colleague) {
        await this.support.createNotification(tx, {
          tenantId: profile.tenantId,
          outletId: profile.outletId,
          userId: colleague.userId,
          type: 'approval',
          title: 'Shift swap offer',
          body: `${me?.name ?? 'A colleague'} offered you their shift on ${prettyDate(isoOf(shift.date))}.`,
          data: { kind: 'swap', swapId: created.id },
        });
      }
      return created;
    });
    return (await this.toViews([row], profile.outletId, profile.id))[0];
  }

  /** POST /hr/me/swaps/:id/accept (by the colleague) */
  async accept(profile: StaffProfile, id: string): Promise<SwapView> {
    const swap = await this.mine(profile, id, 'to');
    if (swap.status !== 'OFFERED') throw apiError(409, 'SWAP_NOT_OFFERED', 'This offer is no longer open');
    await this.assertShiftStillHeld(swap, profile.outletId);
    const [rec] = await this.staff.profilesByIds([profile.id]);
    const from = (await this.staff.profilesByIds([swap.fromStaffId]))[0];
    const row = await this.support.transaction(async (tx) => {
      const updated = await this.repo.update(tx, swap.id, { status: 'ACCEPTED' });
      await this.support.createNotification(tx, {
        tenantId: profile.tenantId,
        outletId: profile.outletId,
        userId: null,
        permissionKey: 'hr.roster',
        type: 'approval',
        title: 'Shift swap to approve',
        body: `${from?.name ?? 'Staff'} and ${rec?.name ?? 'a colleague'} agreed a shift swap.`,
        data: { kind: 'swap', swapId: swap.id },
      });
      if (from) {
        await this.support.createNotification(tx, {
          tenantId: profile.tenantId,
          outletId: profile.outletId,
          userId: from.userId,
          type: 'info',
          title: 'Swap accepted',
          body: `${rec?.name ?? 'Your colleague'} accepted your swap. A manager will approve it.`,
          data: { kind: 'swap', swapId: swap.id },
        });
      }
      return updated;
    });
    return (await this.toViews([row], profile.outletId, profile.id))[0];
  }

  /** POST /hr/me/swaps/:id/decline (by the colleague) */
  async declineOffer(profile: StaffProfile, id: string): Promise<SwapView> {
    const swap = await this.mine(profile, id, 'to');
    if (swap.status !== 'OFFERED') throw apiError(409, 'SWAP_NOT_OFFERED', 'This offer is no longer open');
    const [rec] = await this.staff.profilesByIds([profile.id]);
    const from = (await this.staff.profilesByIds([swap.fromStaffId]))[0];
    const row = await this.support.transaction(async (tx) => {
      const updated = await this.repo.update(tx, swap.id, { status: 'DECLINED' });
      if (from) {
        await this.support.createNotification(tx, {
          tenantId: profile.tenantId,
          outletId: profile.outletId,
          userId: from.userId,
          type: 'info',
          title: 'Swap declined',
          body: `${rec?.name ?? 'Your colleague'} declined your swap offer.`,
          data: { kind: 'swap', swapId: swap.id },
        });
      }
      return updated;
    });
    return (await this.toViews([row], profile.outletId, profile.id))[0];
  }

  /** POST /hr/me/swaps/:id/cancel (by the offerer, while open) */
  async cancelOffer(profile: StaffProfile, id: string): Promise<SwapView> {
    const swap = await this.mine(profile, id, 'from');
    if (!OPEN_SWAP_STATUSES.includes(swap.status)) throw apiError(409, 'SWAP_NOT_OPEN', 'This swap is no longer open');
    const row = await this.support.transaction((tx) => this.repo.update(tx, swap.id, { status: 'CANCELLED' }));
    return (await this.toViews([row], profile.outletId, profile.id))[0];
  }

  /** Swaps the staff member is part of, newest first, without cancelled ones (GET /hr/me). */
  async forStaff(profile: StaffProfile): Promise<SwapView[]> {
    const rows = await this.repo.forStaff(profile.id, ['OFFERED', 'ACCEPTED', 'APPROVED', 'DECLINED']);
    return this.toViews(rows, profile.outletId, profile.id);
  }

  // ---- internals -------------------------------------------------------------------------------------------

  private async mustFind(id: string, outletId: string): Promise<ShiftSwap> {
    const swap = await this.repo.find(id, outletId);
    if (!swap) throw apiError(404, 'SWAP_NOT_FOUND', 'Swap not found');
    return swap;
  }

  private async mine(profile: StaffProfile, id: string, side: 'from' | 'to'): Promise<ShiftSwap> {
    const swap = await this.mustFind(id, profile.outletId);
    if ((side === 'to' ? swap.toStaffId : swap.fromStaffId) !== profile.id) throw apiError(404, 'SWAP_NOT_FOUND', 'Swap not found');
    return swap;
  }

  private async assertShiftStillHeld(swap: ShiftSwap, outletId: string): Promise<void> {
    const shift = await this.rosterRepo.findShift(swap.shiftId, outletId);
    if (!shift || shift.status === 'CANCELLED' || shift.staffId !== swap.fromStaffId || shift.startAt.getTime() <= Date.now()) {
      throw apiError(409, 'SWAP_STALE', 'The shift has changed since it was offered');
    }
  }

  private async notifyBoth(tx: Prisma.TransactionClient, swap: ShiftSwap, auth: AuthUser, title: string, body: string) {
    const recs = await this.staff.profilesByIds([swap.fromStaffId, swap.toStaffId]);
    for (const r of recs) {
      await this.support.createNotification(tx, {
        tenantId: auth.tenantId,
        outletId: swap.outletId,
        userId: r.userId,
        type: 'info',
        title,
        body,
        data: { kind: 'swap', swapId: swap.id },
      });
    }
  }

  private async toViews(rows: ShiftSwap[], outletId: string, viewerStaffId?: string): Promise<SwapView[]> {
    if (!rows.length) return [];
    const [recs, shifts] = await Promise.all([
      this.staff.profilesByIds([...new Set(rows.flatMap((r) => [r.fromStaffId, r.toStaffId]))]),
      this.rosterRepo.shiftsByIds([...new Set(rows.map((r) => r.shiftId))]),
    ]);
    const shiftViews = new Map((await this.views.views(shifts, outletId)).map((v) => [v.id, v] as const));
    const person = (id: string) => {
      const r = recs.find((x) => x.id === id);
      return { id, userId: r?.userId ?? '', name: r?.name ?? 'Unknown' };
    };
    return rows.map((r) => ({
      id: r.id,
      status: r.status,
      note: r.note,
      shift: shiftViews.get(r.shiftId) ?? null,
      from: person(r.fromStaffId),
      to: person(r.toStaffId),
      ...(viewerStaffId ? { direction: (r.fromStaffId === viewerStaffId ? 'OUT' : 'IN') as 'OUT' | 'IN' } : {}),
      createdAt: r.createdAt.toISOString(),
      updatedAt: r.updatedAt.toISOString(),
    }));
  }
}
