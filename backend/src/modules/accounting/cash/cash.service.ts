import { HttpException, Injectable, Optional } from '@nestjs/common';
import { CashMovement, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { AccountingSetupService } from '../../accounting-config/accounting-setup.service';
import { PermissionsService } from '../../personas/permissions.service';
import { AccountingHooks } from '../accounting-hooks';
import { isoDate, money } from '../accounting-math';
import { LedgerService } from '../ledger.service';
import { CashMovementQueryDto, CreateCashMovementDto } from './dto/cash.dto';
import { CashRepository } from './cash.repository';
import { ReservationCashHooks, ReservationDepositEvent } from './reservation-cash-hooks';

/** A cashier (LIMITED) may only use these counter accounts. */
const LIMITED_COUNTER_KEYS = ['SUSPENSE', 'CUSTOMER_DEPOSITS'];
const CLEARING_BY_METHOD: Record<string, string> = { UPI: 'UPI_CLEARING', CARD: 'CARD_CLEARING' };

export interface CashMovementView {
  id: string;
  businessDate: string;
  type: 'PAID_IN' | 'PAID_OUT';
  amount: string;
  reason: string;
  counterKey: string | null;
  refType: string | null;
  refId: string | null;
  createdById: string | null;
  createdAt: string;
}

const toView = (m: CashMovement): CashMovementView => ({
  id: m.id,
  businessDate: isoDate(m.businessDate),
  type: m.type,
  amount: m.amount.toFixed(2),
  reason: m.reason,
  counterKey: m.counterKey,
  refType: m.refType,
  refId: m.refId,
  createdById: m.createdById,
  createdAt: m.createdAt.toISOString(),
});

/**
 * Drawer paid-in / paid-out (PLAN 2.6) and the reservation deposit accounting (`ReservationCashHooks`).
 * Journal (source CASH_MOVEMENT, sourceId = the movement id): PAID_IN Dr CASH / Cr counter; PAID_OUT Dr counter / Cr
 * CASH. Movements are immutable; a mistake is corrected with the opposite movement. Expected cash at day close
 * includes them (day-totals.ts). Locked days refuse new movements (`assertOpen`, then the ledger itself).
 */
@Injectable()
export class CashService implements ReservationCashHooks {
  constructor(
    private repo: CashRepository,
    private ledger: LedgerService,
    private setup: AccountingSetupService,
    private permissions: PermissionsService,
    @Optional() private hooks?: AccountingHooks,
  ) {}

  // ===========================================================================
  // API
  // ===========================================================================

  /** POST /accounting/cash-movements: today's business date at the caller's outlet. */
  async create(dto: CreateCashMovementDto, auth: AuthUser): Promise<CashMovementView> {
    await this.setup.ensureChart(auth.tenantId);
    const limited = !this.permissions.check(auth, 'accounting.expenses', 'APPROVE');
    const counterKey = dto.counterKey ?? 'SUSPENSE';
    if (limited && (!LIMITED_COUNTER_KEYS.includes(counterKey) || (dto.refType && dto.refType !== 'RESERVATION'))) {
      throw apiError(403, 'PERMISSION_DENIED', 'You can only record cash in or out against suspense or customer deposits', {
        permission: 'accounting.expenses',
        required: 'EDIT',
      });
    }
    if (dto.refType && !dto.refId) throw apiError(400, 'VALIDATION_FAILED', 'refId is required with refType', { field: 'refId' });
    const reason = dto.reason.trim();
    if (!reason) throw apiError(400, 'VALIDATION_FAILED', 'Enter a reason', { field: 'reason' });
    if (counterKey === 'CASH') throw apiError(400, 'COUNTER_ACCOUNT_INVALID', 'The other side cannot be the cash drawer', { field: 'counterKey' });
    const counter = await this.repo.findAccountByKey(counterKey);
    if (!counter || counter.isGroup || !counter.active) {
      throw apiError(400, 'COUNTER_ACCOUNT_INVALID', 'Unknown or inactive account for the other side', { field: 'counterKey' });
    }

    const date = await this.businessDate(auth.outletId);
    await this.hooks?.assertOpen(auth.outletId, date);
    const amount = money(dto.amount);
    const saved = await this.repo.transaction(async (tx) => {
      const m = await this.repo.createMovement(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        businessDate: date,
        type: dto.type,
        amount,
        reason,
        counterKey,
        refType: dto.refType ?? null,
        refId: dto.refId ?? null,
        createdById: auth.userId,
      });
      await this.postMovement(tx, m, auth.tenantId);
      return m;
    });
    return toView(saved);
  }

  /** GET /accounting/cash-movements?date= (a cashier only sees today). */
  async list(q: CashMovementQueryDto, auth: AuthUser) {
    const today = businessDateFor(new Date(), await this.repo.outletTimezone(auth.outletId), '05:00');
    const limited = !this.permissions.check(auth, 'accounting.expenses', 'APPROVE');
    const day = limited ? today : q.date ?? today;
    const rows = await this.repo.listForDate(auth.outletId, toDateOnly(day));
    const sum = (type: string) => rows.filter((r) => r.type === type).reduce((s, r) => s.plus(r.amount), new Prisma.Decimal(0));
    return {
      date: day,
      data: rows.map(toView),
      totals: { paidIn: sum('PAID_IN').toFixed(2), paidOut: sum('PAID_OUT').toFixed(2) },
    };
  }

  // ===========================================================================
  // ReservationCashHooks
  // ===========================================================================

  async depositReceived(tx: Prisma.TransactionClient, e: ReservationDepositEvent): Promise<void> {
    await this.setup.ensureChart(e.tenantId);
    const amount = money(e.amount);
    const date = await this.businessDate(e.outletId, new Date(), tx);
    if (e.method === 'CASH') {
      // Real cash in the drawer: the day must be open.
      await this.hooks?.assertOpen(e.outletId, date);
      const m = await this.repo.createMovement(tx, {
        tenantId: e.tenantId,
        outletId: e.outletId,
        businessDate: date,
        type: 'PAID_IN',
        amount,
        reason: `Reservation deposit · ${e.guestName}`,
        counterKey: 'CUSTOMER_DEPOSITS',
        refType: 'RESERVATION',
        refId: e.reservationId,
        createdById: e.userId,
      });
      await this.postMovement(tx, m, e.tenantId);
      return;
    }
    const clearing = CLEARING_BY_METHOD[e.method];
    if (!clearing) return;
    await this.ledger.post(tx, {
      tenantId: e.tenantId,
      outletId: e.outletId,
      date,
      source: 'CASH_MOVEMENT',
      sourceId: `RESDEP:${e.reservationId}:IN`,
      narration: `Reservation deposit · ${e.guestName} (${e.method})`,
      lines: [
        { accountKey: clearing, debit: amount },
        { accountKey: 'CUSTOMER_DEPOSITS', credit: amount },
      ],
    });
  }

  async depositReleased(tx: Prisma.TransactionClient, e: ReservationDepositEvent & { outcome: 'FORFEITED' | 'REFUNDED' }): Promise<void> {
    await this.setup.ensureChart(e.tenantId);
    const amount = money(e.amount);
    const today = await this.businessDate(e.outletId, new Date(), tx);

    if (e.outcome === 'FORFEITED') {
      // A reclassification only (the money stays where it is): post on the first open day from today.
      await this.ledger.post(tx, {
        tenantId: e.tenantId,
        outletId: e.outletId,
        date: await this.firstOpenDate(e.outletId, today),
        source: 'CASH_MOVEMENT',
        sourceId: `RESDEP:${e.reservationId}:FORFEIT`,
        narration: `Forfeited reservation deposit · ${e.guestName}`,
        lines: [
          { accountKey: 'CUSTOMER_DEPOSITS', debit: amount },
          { accountKey: 'SALES_OTHER', credit: amount },
        ],
      });
      return;
    }

    if (e.method === 'CASH') {
      await this.hooks?.assertOpen(e.outletId, today);
      const m = await this.repo.createMovement(tx, {
        tenantId: e.tenantId,
        outletId: e.outletId,
        businessDate: today,
        type: 'PAID_OUT',
        amount,
        reason: `Reservation deposit refunded · ${e.guestName}`,
        counterKey: 'CUSTOMER_DEPOSITS',
        refType: 'RESERVATION',
        refId: e.reservationId,
        createdById: e.userId,
      });
      await this.postMovement(tx, m, e.tenantId);
      return;
    }
    const clearing = CLEARING_BY_METHOD[e.method];
    if (!clearing) return;
    await this.ledger.post(tx, {
      tenantId: e.tenantId,
      outletId: e.outletId,
      date: await this.firstOpenDate(e.outletId, today),
      source: 'CASH_MOVEMENT',
      sourceId: `RESDEP:${e.reservationId}:REFUND`,
      narration: `Reservation deposit refunded · ${e.guestName} (${e.method})`,
      lines: [
        { accountKey: 'CUSTOMER_DEPOSITS', debit: amount },
        { accountKey: clearing, credit: amount },
      ],
    });
  }

  // ===========================================================================

  private postMovement(tx: Prisma.TransactionClient, m: CashMovement, tenantId: string) {
    const counter = m.counterKey ?? 'SUSPENSE';
    return this.ledger.post(tx, {
      tenantId,
      outletId: m.outletId,
      date: m.businessDate,
      source: 'CASH_MOVEMENT',
      sourceId: m.id,
      narration: `${m.type === 'PAID_IN' ? 'Paid in' : 'Paid out'} · ${m.reason}`,
      lines:
        m.type === 'PAID_IN'
          ? [
              { accountKey: 'CASH', debit: m.amount },
              { accountKey: counter, credit: m.amount },
            ]
          : [
              { accountKey: counter, debit: m.amount },
              { accountKey: 'CASH', credit: m.amount },
            ],
    });
  }

  /** The first day from `from` (up to a week) that is not locked; `from` itself when no hooks. */
  private async firstOpenDate(outletId: string, from: Date): Promise<Date> {
    if (!this.hooks) return from;
    let day = from;
    for (let i = 0; i < 7; i++) {
      try {
        await this.hooks.assertOpen(outletId, day);
        return day;
      } catch (e) {
        const code = e instanceof HttpException ? (e.getResponse() as { code?: string })?.code : (e as { getResponse?: () => { code?: string } })?.getResponse?.()?.code;
        if (code !== 'DAY_LOCKED') throw e;
        day = new Date(day.getTime() + 86_400_000);
      }
    }
    return day;
  }

  private async businessDate(outletId: string, at = new Date(), tx?: Prisma.TransactionClient): Promise<Date> {
    return toDateOnly(businessDateFor(at, await this.repo.outletTimezone(outletId, tx), '05:00'));
  }
}
