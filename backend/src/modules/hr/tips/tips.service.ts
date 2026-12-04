import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { LedgerService } from '../../accounting/ledger.service';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { TipMethodKey } from '../../hr-config/hr-config.types';
import { AttendanceRepository } from '../attendance/attendance.repository';
import { AttendanceService } from '../attendance/attendance.service';
import { mondayOf, splitTips } from '../hr-math';
import { UpdateTipPoolDto } from './tips.dto';
import { poolFigures, PoolFigures, tipPayoutLines, weekWindow, money2 } from './tips-math';
import { PoolLineData, TipsRepository } from './tips.repository';

const D = (v: Prisma.Decimal | string | number) => new Prisma.Decimal(v);
const num = (v: Prisma.Decimal) => money2(v).toNumber();
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

interface Computed {
  weekStart: string;
  weekEnd: string;
  method: TipMethodKey;
  figures: PoolFigures;
  lines: (PoolLineData & { name: string; roleKey: string })[];
  allocated: Prisma.Decimal;
  missingClockOuts: { staffId: string; name: string; date: string }[];
}

/**
 * The weekly tips and service-charge pool (PLAN 2.5, D-6, D-7, D-14), Phase 8 H-C.
 * Hours are worked hours from attendance (breaks taken deducted), never the roster. A LOCKED pool is a snapshot;
 * a DRAFT is recomputed on every read from payments, orders and attendance, with the saved method and adjustments.
 */
@Injectable()
export class TipsService {
  constructor(
    private repo: TipsRepository,
    private attendance: AttendanceService,
    private attendanceRepo: AttendanceRepository,
    private config: HrConfigService,
    private ledger: LedgerService,
    private audit: AuditTrailService,
  ) {}

  private assertWeek(weekStart: string) {
    if (!DATE_RE.test(weekStart) || mondayOf(weekStart) !== weekStart) {
      throw apiError(400, 'WEEK_START_INVALID', 'weekStart must be a Monday (YYYY-MM-DD)');
    }
  }

  // ---- computation ------------------------------------------------------------------------------------------

  private async compute(
    auth: Pick<AuthUser, 'tenantId' | 'outletId'>,
    weekStart: string,
    now: Date,
    overrides: { method?: TipMethodKey; adjustments?: Map<string, { adjustment: Prisma.Decimal; note: string | null }> },
    saved: { method: TipMethodKey; adjustments: Map<string, { adjustment: Prisma.Decimal; note: string | null }> } | null,
    db?: Prisma.TransactionClient,
  ): Promise<Computed> {
    const outlet = await this.attendanceRepo.findOutlet(auth.outletId);
    if (!outlet) throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    const cfg = await this.config.get(auth.outletId);
    const win = weekWindow(weekStart, outlet.timezone);

    const [tips, service] = await Promise.all([
      this.repo.tipsSum(auth.outletId, win.from, win.to, cfg.tips.includeCashTips, db),
      this.repo.serviceChargeSum(auth.outletId, win.from, win.to, db),
    ]);
    const figures = poolFigures(tips, service, cfg.tips.houseSharePercentOfService);
    const method = overrides.method ?? saved?.method ?? cfg.tips.method;
    const adjustments = overrides.adjustments ?? saved?.adjustments ?? new Map();

    // Worked minutes per staff member from attendance (D-14: breaks deducted).
    const days = await this.attendance.outletDays(auth.outletId, outlet.timezone, weekStart, win.weekEnd, now, cfg);
    const minutes = new Map<string, number>();
    const missing: { staffId: string; date: string }[] = [];
    for (const d of days) {
      minutes.set(d.staffId, (minutes.get(d.staffId) ?? 0) + d.worked.workedMinutes);
      if (d.worked.missingClockOut) missing.push({ staffId: d.staffId, date: d.date });
    }
    const staffIds = new Set<string>([...[...minutes].filter(([, m]) => m > 0).map(([id]) => id), ...adjustments.keys()]);
    const staff = new Map((await this.attendanceRepo.profilesByIds([...new Set([...staffIds, ...missing.map((m) => m.staffId)])])).map((s) => [s.id, s]));
    const points = new Map(cfg.roles.map((r) => [r.key, r.points]));

    const inputs = [...staffIds]
      .filter((id) => staff.has(id))
      .map((id) => ({
        staffId: id,
        hours: D((minutes.get(id) ?? 0) / 60).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP),
        points: D(points.get(staff.get(id)!.roleKey) ?? 1),
      }));
    const split = splitTips({ pool: figures.pool, lines: inputs, method });
    const splitBy = new Map(split.map((s) => [s.staffId, s]));

    const lines = inputs
      .map((i) => {
        const s = splitBy.get(i.staffId)!;
        const adj = adjustments.get(i.staffId);
        const who = staff.get(i.staffId)!;
        return {
          staffId: i.staffId,
          name: who.name,
          roleKey: who.roleKey,
          points: i.points,
          hours: i.hours,
          share: s.share,
          amount: s.amount,
          adjustment: adj ? money2(adj.adjustment) : D(0),
          adjustNote: adj?.note ?? null,
        };
      })
      .sort((a, b) => b.amount.comparedTo(a.amount) || a.name.localeCompare(b.name));

    return {
      weekStart,
      weekEnd: win.weekEnd,
      method,
      figures,
      lines,
      allocated: lines.reduce((a, l) => a.plus(l.amount), D(0)),
      missingClockOuts: missing.filter((m) => staff.has(m.staffId)).map((m) => ({ ...m, name: staff.get(m.staffId)!.name })),
    };
  }

  private view(c: Computed, extra: { status: 'DRAFT' | 'LOCKED'; journalId: string | null; lockedAt: Date | null; lockedById: string | null; houseSharePercent: number; includeCashTips: boolean }) {
    const adjustmentsTotal = c.lines.reduce((a, l) => a.plus(l.adjustment), D(0));
    return {
      weekStart: c.weekStart,
      weekEnd: c.weekEnd,
      status: extra.status,
      method: c.method,
      tips: num(c.figures.tips),
      serviceCharge: num(c.figures.serviceCharge),
      houseShare: num(c.figures.houseShare),
      houseSharePercent: extra.houseSharePercent,
      includeCashTips: extra.includeCashTips,
      pool: num(c.figures.pool),
      adjustmentsTotal: num(adjustmentsTotal),
      payoutTotal: num(c.allocated.plus(adjustmentsTotal)),
      /** True when the pool cannot be split (nobody has worked hours): locking is refused. */
      unallocated: c.figures.pool.gt(0) && !c.allocated.eq(c.figures.pool),
      lines: c.lines.map((l) => ({
        staffId: l.staffId,
        name: l.name,
        roleKey: l.roleKey,
        points: l.points.toNumber(),
        hours: l.hours.toNumber(),
        share: l.share.toNumber(),
        amount: num(l.amount),
        adjustment: num(l.adjustment),
        adjustNote: l.adjustNote,
        payout: num(l.amount.plus(l.adjustment)),
      })),
      warnings: { missingClockOuts: c.missingClockOuts },
      journalId: extra.journalId,
      lockedAt: extra.lockedAt,
      lockedById: extra.lockedById,
    };
  }

  /** Rebuilds a Computed from a LOCKED pool row (a snapshot: nothing is recomputed). */
  private async lockedView(row: NonNullable<Awaited<ReturnType<TipsRepository['findPool']>>>, cfg: { tips: { houseSharePercentOfService: number; includeCashTips: boolean } }) {
    const staff = new Map((await this.attendanceRepo.profilesByIds(row.lines.map((l) => l.staffId))).map((s) => [s.id, s]));
    const weekStart = row.weekStart.toISOString().slice(0, 10);
    const lines = row.lines
      .map((l) => ({
        staffId: l.staffId,
        name: staff.get(l.staffId)?.name ?? 'Unknown',
        roleKey: staff.get(l.staffId)?.roleKey ?? '',
        points: l.points,
        hours: l.hours,
        share: l.share,
        amount: l.amount,
        adjustment: l.adjustment,
        adjustNote: l.adjustNote,
      }))
      .sort((a, b) => b.amount.comparedTo(a.amount) || a.name.localeCompare(b.name));
    const c: Computed = {
      weekStart,
      weekEnd: new Date(row.weekStart.getTime() + 6 * 86_400_000).toISOString().slice(0, 10),
      method: row.method,
      figures: { tips: row.tips, serviceCharge: row.serviceCharge, houseShare: row.houseShare, pool: row.pool },
      lines,
      allocated: lines.reduce((a, l) => a.plus(l.amount), D(0)),
      missingClockOuts: [],
    };
    return this.view(c, {
      status: 'LOCKED',
      journalId: row.journalId,
      lockedAt: row.lockedAt,
      lockedById: row.lockedById,
      houseSharePercent: cfg.tips.houseSharePercentOfService,
      includeCashTips: cfg.tips.includeCashTips,
    });
  }

  private savedFrom(row: { method: TipMethodKey; lines: { staffId: string; adjustment: Prisma.Decimal; adjustNote: string | null }[] }) {
    return {
      method: row.method,
      adjustments: new Map(row.lines.filter((l) => !l.adjustment.eq(0)).map((l) => [l.staffId, { adjustment: l.adjustment, note: l.adjustNote }] as const)),
    };
  }

  // ---- API --------------------------------------------------------------------------------------------------

  /** GET /hr/tips: the LOCKED pool as saved, or the computed DRAFT (nothing is written). */
  async get(auth: AuthUser, weekStart: string, now: Date = new Date()) {
    this.assertWeek(weekStart);
    const cfg = await this.config.get(auth.outletId);
    const row = await this.repo.findPool(auth.outletId, weekStart);
    if (row?.status === 'LOCKED') return this.lockedView(row, cfg);
    const c = await this.compute(auth, weekStart, now, {}, row ? this.savedFrom(row) : null);
    return this.view(c, { status: 'DRAFT', journalId: null, lockedAt: null, lockedById: null, houseSharePercent: cfg.tips.houseSharePercentOfService, includeCashTips: cfg.tips.includeCashTips });
  }

  /** PUT /hr/tips/:weekStart: saves the method and adjustments of a DRAFT pool. */
  async update(auth: AuthUser, weekStart: string, dto: UpdateTipPoolDto, now: Date = new Date()) {
    this.assertWeek(weekStart);
    const cfg = await this.config.get(auth.outletId);

    let adjustments: Map<string, { adjustment: Prisma.Decimal; note: string | null }> | undefined;
    if (dto.adjustments) {
      adjustments = new Map();
      for (const a of dto.adjustments) {
        const note = a.note?.trim() ?? '';
        const value = money2(a.adjustment);
        if (!value.eq(0) && note.length < 3) throw apiError(400, 'ADJUSTMENT_NOTE_REQUIRED', 'A reason is needed for every adjustment', { staffId: a.staffId });
        if (adjustments.has(a.staffId)) throw apiError(400, 'ADJUSTMENT_DUPLICATE', 'One adjustment per staff member', { staffId: a.staffId });
        if (!(await this.attendanceRepo.profileById(auth.outletId, a.staffId))) throw apiError(404, 'STAFF_NOT_FOUND', 'Staff member not found', { staffId: a.staffId });
        if (!value.eq(0)) adjustments.set(a.staffId, { adjustment: value, note });
      }
    }

    return this.repo.transaction(async (tx) => {
      await this.repo.lockWeek(tx, auth.outletId, weekStart);
      const row = await this.repo.findPool(auth.outletId, weekStart, tx);
      if (row?.status === 'LOCKED') throw apiError(409, 'TIP_POOL_LOCKED', 'This week is already locked');
      const c = await this.compute(auth, weekStart, now, { method: dto.method, adjustments }, row ? this.savedFrom(row) : null, tx);
      this.assertPayoutsNotNegative(c);
      await this.repo.saveDraft(tx, this.poolData(auth, c));
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'tips.update',
        entity: 'TipPool',
        entityId: null,
        metadata: { outletId: auth.outletId, weekStart, method: c.method, adjustments: c.lines.filter((l) => !l.adjustment.eq(0)).map((l) => ({ staffId: l.staffId, adjustment: num(l.adjustment), note: l.adjustNote })) },
      });
      return this.view(c, { status: 'DRAFT', journalId: null, lockedAt: null, lockedById: null, houseSharePercent: cfg.tips.houseSharePercentOfService, includeCashTips: cfg.tips.includeCashTips });
    });
  }

  /**
   * POST /hr/tips/:weekStart/lock: snapshots the pool, posts the TIP_PAYOUT journal (dated the week's last day,
   * lock-exempt) and marks it LOCKED. `TIP_POOL_LOCKED` when already locked; `TIP_POOL_UNALLOCATED` when the pool
   * could not be split (nobody has worked hours); `TIP_POOL_EMPTY` when there are no tips and no service charge.
   */
  async lock(auth: AuthUser, weekStart: string, now: Date = new Date()) {
    this.assertWeek(weekStart);
    const cfg = await this.config.get(auth.outletId);

    return this.repo.transaction(async (tx) => {
      await this.repo.lockWeek(tx, auth.outletId, weekStart);
      const row = await this.repo.findPool(auth.outletId, weekStart, tx);
      if (row?.status === 'LOCKED') throw apiError(409, 'TIP_POOL_LOCKED', 'This week is already locked');
      const c = await this.compute(auth, weekStart, now, {}, row ? this.savedFrom(row) : null, tx);

      if (c.figures.tips.plus(c.figures.serviceCharge).lte(0)) throw apiError(409, 'TIP_POOL_EMPTY', 'No tips or service charge in this week');
      if (!c.allocated.eq(c.figures.pool)) {
        throw apiError(409, 'TIP_POOL_UNALLOCATED', 'Nobody has worked hours in this week, so the pool cannot be split', { pool: num(c.figures.pool), allocated: num(c.allocated) });
      }
      this.assertPayoutsNotNegative(c);

      const poolId = await this.repo.saveDraft(tx, this.poolData(auth, c));
      const entry = await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date: new Date(`${c.weekEnd}T00:00:00.000Z`),
        source: 'TIP_PAYOUT',
        sourceId: poolId,
        narration: `Tips and service charge payout, week of ${weekStart}`,
        lines: tipPayoutLines({ figures: c.figures, adjustments: c.lines.map((l) => l.adjustment) }),
        createdById: auth.userId,
      });
      const locked = await this.repo.finalise(tx, poolId, { journalId: entry.id, lockedById: auth.userId, lockedAt: now });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'tips.lock',
        entity: 'TipPool',
        entityId: poolId,
        metadata: { outletId: auth.outletId, weekStart, pool: num(c.figures.pool), journalId: entry.id, method: c.method },
      });
      return this.lockedView(locked, cfg);
    });
  }

  private poolData(auth: Pick<AuthUser, 'tenantId' | 'outletId'>, c: Computed) {
    return {
      tenantId: auth.tenantId,
      outletId: auth.outletId,
      weekStart: c.weekStart,
      tips: c.figures.tips,
      serviceCharge: c.figures.serviceCharge,
      houseShare: c.figures.houseShare,
      pool: c.figures.pool,
      method: c.method,
      lines: c.lines.map((l) => ({
        staffId: l.staffId,
        points: l.points,
        hours: l.hours,
        share: l.share,
        amount: l.amount,
        adjustment: l.adjustment,
        adjustNote: l.adjustNote,
      })),
    };
  }

  private assertPayoutsNotNegative(c: Computed) {
    const bad = c.lines.find((l) => l.amount.plus(l.adjustment).lt(0));
    if (bad) throw apiError(400, 'ADJUSTMENT_TOO_LOW', `${bad.name}'s adjustment would make the payout negative`, { staffId: bad.staffId });
  }
}
