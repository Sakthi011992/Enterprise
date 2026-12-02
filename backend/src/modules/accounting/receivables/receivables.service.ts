import { Injectable, OnModuleInit, Optional } from '@nestjs/common';
import { Customer, HouseAccountEntry, Prisma } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { businessDateFor, toDateOnly } from '../../../common/pricing/business-date';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { AccountingSetupService } from '../../accounting-config/accounting-setup.service';
import { AccountingHooks, HouseAccountPoster, HouseChargeArgs } from '../accounting-hooks';
import { isoDate, money } from '../accounting-math';
import { LedgerService } from '../ledger.service';
import { HouseAccountDto, SettlementDto, StatementQueryDto } from './dto/receivables.dto';
import { arAgeing, withRunningBalance } from './receivables-math';
import { ReceivablesRepository } from './receivables.repository';

/** Settlement mode to the account that is debited. */
const DEBIT_KEY_BY_MODE: Record<string, string> = { CASH: 'CASH', BANK: 'BANK', UPI: 'UPI_CLEARING', CARD: 'CARD_CLEARING' };

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);

export interface HouseAccountView {
  customerId: string;
  name: string;
  phone: string | null;
  enabled: boolean;
  creditLimit: string | null;
  balance: string;
  /** limit - balance, never below zero; null without a limit. */
  available: string | null;
}

const houseView = (c: Customer): HouseAccountView => ({
  customerId: c.id,
  name: c.name,
  phone: c.phoneE164,
  enabled: c.houseAccountEnabled,
  creditLimit: c.creditLimit ? c.creditLimit.toFixed(2) : null,
  balance: c.houseBalance.toFixed(2),
  available: c.creditLimit ? (c.creditLimit.minus(c.houseBalance).isNegative() ? D(0) : c.creditLimit.minus(c.houseBalance)).toFixed(2) : null,
});

/**
 * House accounts (accounts receivable on the customer, PLAN 2.6 / D-8).
 * - `onHouseCharge` is the `HouseAccountPoster` method `AccountingHooks.onHouseCharge` delegates to (bound in `onModuleInit`) from the HOUSE_ACCOUNT payment:
 *   it takes the credit limit with one compare-and-set `updateMany` (concurrent charges cannot both pass) and writes
 *   the CHARGE entry. It posts no journal: the day close journal debits AR_HOUSE (A-B).
 * - `settle` takes a payment against the balance: SETTLEMENT entry + HOUSE_SETTLEMENT journal
 *   (Dr BANK / CASH / UPI_CLEARING / CARD_CLEARING, Cr AR_HOUSE, party CUSTOMER).
 */
@Injectable()
export class ReceivablesService implements HouseAccountPoster, OnModuleInit {
  constructor(
    private repo: ReceivablesRepository,
    private ledger: LedgerService,
    private setup: AccountingSetupService,
    private audit: AuditTrailService,
    @Optional() private hooks?: AccountingHooks,
  ) {}

  /** Nest providers are not visible across modules, so register with the global AccountingHooks (A-B). */
  onModuleInit(): void {
    this.hooks?.bindHouseAccountPoster(this);
  }

  // ===========================================================================
  // HouseAccountPoster
  // ===========================================================================

  async onHouseCharge(tx: Prisma.TransactionClient, args: HouseChargeArgs): Promise<void> {
    const amount = money(args.amount);
    const c = await this.repo.findCustomer(args.customerId, tx);
    if (!c || c.erasedAt) throw apiError(400, 'HOUSE_NO_CUSTOMER', 'Attach a customer with a house account to this order first');
    if (!c.houseAccountEnabled) throw apiError(409, 'HOUSE_ACCOUNT_DISABLED', `${c.name} has no house account`);

    const limit = c.creditLimit ?? D(0);
    const changed = limit.gt(0) ? await this.repo.chargeGuarded(tx, c.id, limit, amount) : 0;
    if (changed === 0) {
      const fresh = (await this.repo.findCustomer(c.id, tx)) ?? c;
      if (!fresh.houseAccountEnabled) throw apiError(409, 'HOUSE_ACCOUNT_DISABLED', `${fresh.name} has no house account`);
      const freshLimit = fresh.creditLimit ?? D(0);
      const room = freshLimit.minus(fresh.houseBalance);
      throw apiError(409, 'HOUSE_LIMIT_EXCEEDED', 'This charge is above the house account credit limit', {
        creditLimit: freshLimit.toFixed(2),
        balance: fresh.houseBalance.toFixed(2),
        available: (room.isNegative() ? D(0) : room).toFixed(2),
      });
    }

    const order = await this.repo.findOrder(args.orderId, tx);
    const tz = await this.repo.outletTimezone(order?.outletId ?? '', tx);
    await this.repo.createEntry(tx, {
      tenantId: c.tenantId,
      customerId: c.id,
      date: toDateOnly(businessDateFor(new Date(), tz, '05:00')),
      kind: 'CHARGE',
      amount,
      orderId: args.orderId,
      paymentId: args.paymentId,
      createdById: TenantContext.get()?.userId ?? null,
    });
  }

  // ===========================================================================
  // Reads
  // ===========================================================================

  /** GET /accounting/house-accounts: limit, balance, oldest unpaid charge and ageing per customer. */
  async list(auth: AuthUser) {
    const customers = await this.repo.houseCustomers();
    const entries = await this.repo.entriesForCustomers(customers.map((c) => c.id));
    const byCustomer = new Map<string, HouseAccountEntry[]>();
    for (const e of entries) byCustomer.set(e.customerId, [...(byCustomer.get(e.customerId) ?? []), e]);
    const asOf = await this.today(auth.outletId);

    const totals = { balance: D(0), current: D(0), d1_30: D(0), d31_60: D(0), d61_90: D(0), d90p: D(0) };
    const data = customers.map((c) => {
      const ageing = arAgeing(byCustomer.get(c.id) ?? [], asOf);
      totals.balance = totals.balance.plus(c.houseBalance);
      for (const k of ['current', 'd1_30', 'd31_60', 'd61_90', 'd90p'] as const) totals[k] = totals[k].plus(ageing.buckets[k]);
      return {
        ...houseView(c),
        oldestUnpaid: ageing.oldestUnpaid ? isoDate(ageing.oldestUnpaid) : null,
        ageing: {
          current: ageing.buckets.current.toFixed(2),
          d1_30: ageing.buckets.d1_30.toFixed(2),
          d31_60: ageing.buckets.d31_60.toFixed(2),
          d61_90: ageing.buckets.d61_90.toFixed(2),
          d90p: ageing.buckets.d90p.toFixed(2),
        },
      };
    });
    return {
      asOf,
      data,
      totals: Object.fromEntries(Object.entries(totals).map(([k, v]) => [k, v.toFixed(2)])) as Record<keyof typeof totals, string>,
    };
  }

  /** GET /accounting/house-accounts/:customerId/statement: only this customer's entries, with a running balance. */
  async statement(customerId: string, q: StatementQueryDto, auth: AuthUser) {
    const c = await this.mustFindCustomer(customerId);
    const from = q.from ? toDateOnly(q.from) : undefined;
    const to = q.to ? toDateOnly(q.to) : undefined;
    if (from && to && to.getTime() < from.getTime()) throw apiError(400, 'DATE_INVALID', 'The end date is before the start date');
    const opening = from ? await this.repo.balanceBefore(c.id, from) : D(0);
    const rows = await this.repo.entriesBetween(c.id, from, to);
    const numbers = await this.repo.orderNumbers([...new Set(rows.map((r) => r.orderId).filter((x): x is string => !!x))]);
    const withBalance = withRunningBalance(rows, opening);
    const charges = rows.filter((r) => r.amount.gt(0)).reduce((s, r) => s.plus(r.amount), D(0));
    const credits = rows.filter((r) => r.amount.lt(0)).reduce((s, r) => s.plus(r.amount.abs()), D(0));
    return {
      customer: houseView(c),
      from: q.from ?? null,
      to: q.to ?? (await this.today(auth.outletId)),
      openingBalance: money(opening).toFixed(2),
      entries: withBalance.map((r) => ({
        id: r.id,
        date: isoDate(r.date),
        kind: r.kind,
        amount: r.amount.toFixed(2),
        orderId: r.orderId,
        orderNumber: r.orderId ? numbers.get(r.orderId) ?? null : null,
        paymentId: r.paymentId,
        mode: r.mode,
        reference: r.reference,
        balance: r.balance.toFixed(2),
      })),
      totals: { charges: charges.toFixed(2), settlements: credits.toFixed(2) },
      closingBalance: (withBalance.length ? withBalance[withBalance.length - 1].balance : money(opening)).toFixed(2),
    };
  }

  // ===========================================================================
  // Writes
  // ===========================================================================

  /**
   * POST /accounting/house-accounts/:customerId/settlements. The balance is lowered by a guarded decrement (a
   * settlement above the balance is refused, `SETTLEMENT_EXCEEDS_BALANCE`). A CASH settlement also enters the
   * drawer: a PAID_IN movement without a journal of its own (the settlement journal already debits CASH).
   */
  async settle(customerId: string, dto: SettlementDto, auth: AuthUser) {
    await this.setup.ensureChart(auth.tenantId);
    const c = await this.mustFindCustomer(customerId);
    const amount = money(dto.amount);
    const date = toDateOnly(dto.date);
    if (dto.date > (await this.today(auth.outletId))) throw apiError(400, 'DATE_IN_FUTURE', 'A settlement cannot be dated in the future', { field: 'date' });
    await this.hooks?.assertOpen(auth.outletId, date);

    const entry = await this.repo.transaction(async (tx) => {
      if ((await this.repo.settleGuarded(tx, c.id, amount)) === 0) {
        const fresh = (await this.repo.findCustomer(c.id, tx)) ?? c;
        throw apiError(400, 'SETTLEMENT_EXCEEDS_BALANCE', 'The settlement is more than the amount owed', { balance: fresh.houseBalance.toFixed(2) });
      }
      const e = await this.repo.createEntry(tx, {
        tenantId: auth.tenantId,
        customerId: c.id,
        date,
        kind: 'SETTLEMENT',
        amount: amount.neg(),
        mode: dto.mode,
        reference: dto.reference?.trim() || null,
        createdById: auth.userId,
      });
      await this.ledger.post(tx, {
        tenantId: auth.tenantId,
        outletId: auth.outletId,
        date,
        source: 'HOUSE_SETTLEMENT',
        sourceId: e.id,
        createdById: auth.userId,
        narration: `House account settlement · ${c.name} · ${dto.mode}${dto.reference ? ` ${dto.reference}` : ''}`,
        lines: [
          { accountKey: DEBIT_KEY_BY_MODE[dto.mode], debit: amount },
          { accountKey: 'AR_HOUSE', credit: amount, partyType: 'CUSTOMER', partyId: c.id, memo: c.name },
        ],
      });
      if (dto.mode === 'CASH') {
        await this.repo.createDrawerMovement(tx, {
          tenantId: auth.tenantId,
          outletId: auth.outletId,
          businessDate: date,
          type: 'PAID_IN',
          amount,
          reason: `House account settlement · ${c.name}`,
          counterKey: 'AR_HOUSE',
          refType: 'HOUSE_SETTLEMENT',
          refId: e.id,
          createdById: auth.userId,
        });
      }
      return e;
    });
    const fresh = await this.mustFindCustomer(c.id);
    return {
      id: entry.id,
      date: isoDate(entry.date),
      kind: entry.kind,
      amount: entry.amount.toFixed(2),
      mode: entry.mode,
      reference: entry.reference,
      balance: fresh.houseBalance.toFixed(2),
    };
  }

  /** PUT /crm/customers/:id/house-account: switch the account on or off and set the credit limit. */
  async setHouseAccount(customerId: string, dto: HouseAccountDto, auth: AuthUser): Promise<HouseAccountView> {
    const c = await this.mustFindCustomer(customerId);
    if (c.erasedAt) throw apiError(409, 'CUSTOMER_ERASED', 'This customer has been erased');
    if (dto.enabled && !(dto.creditLimit !== undefined && dto.creditLimit > 0)) {
      throw apiError(400, 'CREDIT_LIMIT_REQUIRED', 'Enter a credit limit above zero to enable a house account', { field: 'creditLimit' });
    }
    const next = await this.repo.transaction(async (tx) => {
      const updated = await this.repo.updateCustomer(tx, c.id, {
        houseAccountEnabled: dto.enabled,
        ...(dto.creditLimit !== undefined ? { creditLimit: money(dto.creditLimit) } : {}),
      });
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'house_account.update',
        entity: 'Customer',
        entityId: c.id,
        metadata: {
          enabled: dto.enabled,
          creditLimit: updated.creditLimit ? updated.creditLimit.toFixed(2) : null,
          previousEnabled: c.houseAccountEnabled,
          previousCreditLimit: c.creditLimit ? c.creditLimit.toFixed(2) : null,
        },
      });
      return updated;
    });
    return houseView(next);
  }

  // ===========================================================================

  private async mustFindCustomer(id: string): Promise<Customer> {
    const c = await this.repo.findCustomer(id);
    if (!c) throw apiError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found');
    return c;
  }

  private async today(outletId: string): Promise<string> {
    return businessDateFor(new Date(), await this.repo.outletTimezone(outletId), '05:00');
  }
}
