import { Injectable, Logger, Optional } from '@nestjs/common';
import { JournalSource, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../common/pricing/business-date';
import { AccountingConfigService } from '../accounting-config/accounting-config.service';
import { AccountingHooks } from '../accounting/accounting-hooks';
import { denominationTotal } from '../accounting/accounting-math';
import { LedgerService } from '../accounting/ledger.service';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { dayWindow } from '../orders/business-day-window';
import { OPEN_STATUSES } from '../orders/order-pricing';
import { PrintService } from '../printing/print.service';
import { DayCloseRepository } from './day-close.repository';
import { computeDayTotals, DayTotals } from './day-totals';
import { UnlockDayDto, ZLockDto } from './dto/z-lock.dto';
import { ManagerPinService } from './manager-pin.service';

/** Statuses an order can have when the Z report links it (money taken or voided). Same as the legacy Z. */
const LINKABLE = ['PAID', 'CLOSED', 'VOID', 'REFUNDED'];
/** Journals a day lock posts; an unlock reverses these. */
export const DAY_LOCK_SOURCES: JournalSource[] = ['DAY_CLOSE', 'COGS', 'WASTAGE'];

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal) => v.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP).toFixed(2);
const json = (v: unknown) => v as Prisma.InputJsonValue;
const isoDay = (d: Date) => d.toISOString().slice(0, 10);

export interface ZPreviewRow {
  method: string;
  expected: string;
  /** null while the day is open and the cash is not counted yet. Non-cash methods count what the system expects. */
  counted: string | null;
  difference: string | null;
}

/** Z preview, Z lock and unlock (PLAN 2.7). The legacy `POST /reports/z` stays in DayCloseService. */
@Injectable()
export class ZLockService {
  private readonly logger = new Logger(ZLockService.name);

  constructor(
    private repo: DayCloseRepository,
    private audit: AuditTrailService,
    private print: PrintService,
    private pins: ManagerPinService,
    private config: AccountingConfigService,
    @Optional() private hooks?: AccountingHooks,
    @Optional() private ledger?: LedgerService,
  ) {}

  private async todayOf(auth: AuthUser): Promise<{ timezone: string; today: string }> {
    const timezone = await this.repo.outletTimezone(auth.outletId);
    return { timezone, today: businessDateFor(new Date(), timezone, '05:00') };
  }

  /** The Z table for a business date: live while open, the saved figures once locked. */
  async preview(auth: AuthUser, date?: string) {
    const { timezone, today } = await this.todayOf(auth);
    const day = date ?? today;
    const dayDate = toDateOnly(day);
    const { start, end } = dayWindow(day, timezone);
    const cfg = await this.config.get(auth.tenantId);

    return this.repo.transaction(async (tx) => {
      const close = await this.repo.findZClose(tx, auth.outletId, dayDate);
      const locked = !!close?.lockedAt;
      const orders = await this.repo.ordersInWindow(tx, auth.outletId, start, end);
      const facts = await this.repo.factsFor(tx, orders, day);
      const totals: DayTotals = locked ? (close!.totals as unknown as DayTotals) : computeDayTotals(facts);

      const moves = await this.repo.cashMovementSums(tx, auth.outletId, dayDate);
      const drawer = await this.repo.drawerExpenseSum(tx, auth.outletId, dayDate);
      const prev = await this.repo.previousLockedClose(tx, auth.outletId, dayDate);

      const cashExpected = D(totals.cashExpected);
      const cashCounted = locked && close!.cashCounted !== null ? close!.cashCounted : null;
      const rows: ZPreviewRow[] = [
        {
          method: 'CASH',
          expected: money(cashExpected),
          counted: cashCounted ? money(cashCounted) : null,
          difference: cashCounted ? money(cashCounted.sub(cashExpected)) : null,
        },
      ];
      for (const p of totals.byPayment) {
        if (p.method === 'CASH') continue;
        rows.push({ method: p.method, expected: money(D(p.amount)), counted: money(D(p.amount)), difference: '0.00' });
      }

      return {
        date: day,
        status: locked ? ('LOCKED' as const) : ('OPEN' as const),
        dayCloseId: close?.id ?? null,
        rows,
        voids: { amount: totals.voids.amount, count: totals.voids.count },
        discounts: { amount: totals.discounts, count: facts.discounts.length },
        // Comps are not modelled yet: a comp is a 100 % discount and is inside `discounts`.
        comps: { amount: '0.00', count: 0 },
        refunds: { amount: totals.refunds.amount, count: totals.refunds.count },
        /** The float the day started with: the previous locked Z's `nextOpeningFloat`. */
        openingFloat: prev?.openingFloat ? money(prev.openingFloat) : null,
        nextOpeningFloat: locked && close!.openingFloat !== null ? money(close!.openingFloat) : null,
        paidIns: { amount: money(moves.paidIns.amount), count: moves.paidIns.count },
        paidOuts: { amount: money(moves.paidOuts.amount), count: moves.paidOuts.count },
        drawerExpenses: { amount: money(drawer.amount), count: drawer.count },
        openOrders: totals.orders.open,
        cashDifferenceTolerance: cfg.cashDifferenceTolerance,
        lockRequiresPin: cfg.lockRequiresPin,
        denominations: locked ? close!.denominations : null,
        differenceReason: locked ? close!.differenceReason : null,
        lockedAt: close?.lockedAt ? close.lockedAt.toISOString() : null,
      };
    });
  }

  /** Locks the day: counted cash from the denominations, reason and manager PIN rules, ledger posting, Z print. */
  async lock(auth: AuthUser, dto: ZLockDto) {
    const { timezone, today } = await this.todayOf(auth);
    if (dto.date > today) throw apiError(400, 'DATE_IN_FUTURE', 'A day cannot be closed before it has happened', { date: dto.date });

    const counted = denominationTotal(dto.denominations);
    const cfg = await this.config.get(auth.tenantId);
    const dayDate = toDateOnly(dto.date);
    const { start, end } = dayWindow(dto.date, timezone);
    const nextFloat = D(dto.nextOpeningFloat);
    let ledgerWarnings: { code: string; message: string }[] = [];

    const saved = await this.repo.transaction(async (tx) => {
      const existing = await this.repo.findZClose(tx, auth.outletId, dayDate);
      if (existing?.lockedAt) throw apiError(409, 'DAY_LOCKED', `${dto.date} is already locked`, { dayCloseId: existing.id });

      const orders = await this.repo.ordersInWindow(tx, auth.outletId, start, end);
      const openCount = orders.filter((o) => OPEN_STATUSES.includes(o.status)).length;
      if (openCount > 0 && !dto.force) {
        throw apiError(409, 'OPEN_ORDERS_EXIST', `${openCount} order(s) are still open`, { count: openCount });
      }

      const totals = computeDayTotals(await this.repo.factsFor(tx, orders, dto.date));
      const expected = D(totals.cashExpected);
      const difference = counted.sub(expected);
      const reason = dto.differenceReason?.trim() || null;
      if (difference.abs().gt(D(cfg.cashDifferenceTolerance)) && !reason) {
        throw apiError(400, 'REASON_REQUIRED', 'Give a reason for the cash difference', {
          difference: money(difference),
          tolerance: cfg.cashDifferenceTolerance,
        });
      }

      // PIN last among the checks: a failed attempt is counted on the PIN record (outside this transaction).
      const approverId = cfg.lockRequiresPin ? await this.pins.verifyManager(auth, dto.managerPin, 'reports.view', 'EDIT') : auth.userId;

      const fields = {
        totals: json(totals),
        cashCounted: counted,
        cashExpected: expected,
        denominations: json(dto.denominations),
        openingFloat: nextFloat,
        differenceReason: reason,
      };
      // A legacy Z (POST /reports/z) for the date is upgraded in place: same row, now with the lock data.
      const dayClose = existing
        ? await this.repo.updateDayClose(tx, existing.id, fields)
        : await this.repo.createDayClose(tx, {
            tenantId: auth.tenantId,
            outletId: auth.outletId,
            kind: 'Z',
            businessDate: dayDate,
            createdById: auth.userId,
            ...fields,
          });

      const linkIds = orders.filter((o) => LINKABLE.includes(o.status)).map((o) => o.id);
      if (linkIds.length) await this.repo.linkOrders(tx, linkIds, dayClose.id);

      // Post while the row is still unlocked: the ledger refuses non-DAY_CLOSE postings on a locked date.
      const posting = this.hooks ? await this.hooks.onDayLocked(tx, dayClose.id) : null;
      // e.g. UNBALANCED_TO_SUSPENSE: the day still locks; the accountant clears suspense later.
      ledgerWarnings = posting?.warnings ?? [];
      const journalId = this.hooks ? await this.repo.dayCloseJournalId(tx, dayClose.id) : null;

      const locked = await this.repo.updateDayClose(tx, dayClose.id, { lockedAt: new Date(), lockedById: approverId, journalId });

      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'day_close.lock',
        entity: 'DayClose',
        entityId: dayClose.id,
        metadata: {
          businessDate: dto.date,
          cashCounted: money(counted),
          cashExpected: money(expected),
          difference: money(difference),
          differenceReason: reason,
          nextOpeningFloat: money(nextFloat),
          approvedById: approverId,
          forced: !!dto.force && openCount > 0,
          openCount,
          journalId,
        },
      });
      return { locked, totals, expected, difference, journalId };
    });

    try {
      await this.print.queueReport(saved.locked.id);
    } catch (e) {
      this.logger.warn(`Z report ${saved.locked.id} locked but not queued for print: ${(e as Error).message}`);
    }

    return {
      id: saved.locked.id,
      kind: 'Z' as const,
      status: 'LOCKED' as const,
      businessDate: dto.date,
      cashCounted: money(counted),
      cashExpected: money(saved.expected),
      variance: money(saved.difference),
      nextOpeningFloat: money(nextFloat),
      journalId: saved.journalId,
      totals: saved.totals,
      warnings: ledgerWarnings.map((w) => `${w.code}: ${w.message}`),
    };
  }

  /**
   * Admin unlock. Reverses the day's DAY_CLOSE, COGS and WASTAGE journals, clears the lock fields and writes an
   * audit row. The Z stays saved; locking again posts a fresh set of journals.
   */
  async unlock(auth: AuthUser, dayCloseId: string, dto: UnlockDayDto) {
    const reason = dto.reason.trim();
    if (!reason) throw apiError(400, 'REASON_REQUIRED', 'Give a reason for unlocking the day');
    const approverId = await this.pins.verifySelf(auth, dto.managerPin);

    return this.repo.transaction(async (tx) => {
      const close = await this.repo.findDayCloseById(tx, dayCloseId);
      if (!close || close.kind !== 'Z') throw apiError(404, 'DAY_CLOSE_NOT_FOUND', 'Day close not found');
      if (!close.lockedAt) throw apiError(409, 'DAY_NOT_LOCKED', 'This day is not locked');

      // Unlock first: the ledger refuses reversals dated on a locked day.
      await this.repo.updateDayClose(tx, close.id, { lockedAt: null, lockedById: null, journalId: null });

      const entries = await this.repo.journalEntriesFor(tx, [close.id], DAY_LOCK_SOURCES);
      const reversed: string[] = [];
      if (this.ledger) {
        for (const e of entries) {
          // LedgerService.reverse retags the original's sourceId, so a re-lock posts fresh journals.
          await this.ledger.reverse(tx, e.id, `Day unlocked: ${reason}`);
          reversed.push(e.id);
        }
      }

      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'day_close.unlock',
        entity: 'DayClose',
        entityId: close.id,
        metadata: { businessDate: isoDay(close.businessDate), reason, approvedById: approverId, reversedJournalIds: reversed },
      });
      return { id: close.id, status: 'OPEN' as const, businessDate: isoDay(close.businessDate), reversedJournalIds: reversed };
    });
  }
}
