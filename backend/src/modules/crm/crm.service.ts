import { Injectable, OnModuleInit } from '@nestjs/common';
import { LoyaltyEntryType, Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { CrmConfigService } from '../crm-config/crm-config.service';
import { CrmConfigValue } from '../crm-config/crm-config.types';
import { D, money, readStoredTax } from '../orders/order-pricing';
import { paidAmount } from '../orders/order-view';
import { OrdersService } from '../orders/orders.service';
import { normalisePhone } from '../queue/queue-math';
import {
  CrmCustomerRef,
  CrmHookHandlers,
  CrmHooks,
  FindOrCreateByPhoneInput,
  RedeemInput,
} from './crm-hooks';
import { hashPhone } from './crm-phone';
import { CustomerView, toCustomerView } from './crm-view';
import { looksLikeEmail, parseBirthday } from './csv';
import { CreateCustomerDto, CustomerQueryDto, UpdateCustomerDto } from './dto/crm.dto';
import { CrmRepository, CLOSED_ORDER_STATUSES } from './crm.repository';
import { birthdayInWeek, earnPoints, eligibleAmount, maxRedeemable, reverseFor, tierFor } from './loyalty-math';

type Db = Prisma.TransactionClient;
const DAY_MS = 86_400_000;
const MAX_PAGE = 100;

/** The part of the bill points paid, and the cap, are compared to the rupee value with this tolerance. */
const AMOUNT_TOLERANCE = 0.01;

/**
 * Customers, the points ledger and the loyalty rules applied on payment (PLAN 2.4). Controllers call the
 * public methods; payments, queue, reservations and guest ordering reach the hook methods through CrmHooks.
 * `pointsBalance` always equals the sum of the customer's ledger: every change writes a `loyalty_entries` row
 * in the same transaction.
 */
@Injectable()
export class CrmService implements OnModuleInit, CrmHookHandlers {
  constructor(
    private repo: CrmRepository,
    private config: CrmConfigService,
    private orders: OrdersService,
    private hooks: CrmHooks,
  ) {}

  onModuleInit(): void {
    this.hooks.bind(this);
  }

  // ===========================================================================
  // Customers
  // ===========================================================================

  /** GET /crm/customers. */
  async list(q: CustomerQueryDto, auth: AuthUser): Promise<{ data: CustomerView[]; total: number }> {
    const cfg = await this.config.get(auth.tenantId);
    const page = q.page ?? 1;
    const size = Math.min(q.pageSize ?? 25, MAX_PAGE);
    const and: Prisma.CustomerWhereInput[] = [];

    const term = q.q?.trim();
    if (term) {
      const digits = term.replace(/\D/g, '');
      const or: Prisma.CustomerWhereInput[] = [{ name: { contains: term, mode: 'insensitive' } }];
      if (digits.length >= 4) or.push({ phoneE164: { endsWith: digits } });
      and.push({ OR: or });
    }
    if (q.tier) and.push({ tierKey: q.tier });
    if (q.segment === 'lapsed') {
      and.push({ erasedAt: null, lastVisitAt: { lte: new Date(Date.now() - cfg.segments.lapsedDays * DAY_MS) } });
    } else if (q.segment === 'birthday_week') {
      const tz = await this.repo.outletTimezone(auth.outletId);
      const now = new Date();
      const rows = await this.repo.birthdayCandidates();
      and.push({ id: { in: rows.filter((r) => birthdayInWeek(r.birthday, now, tz)).map((r) => r.id) } });
    }

    const [rows, total] = await this.repo.list(and.length ? { AND: and } : {}, (page - 1) * size, size);
    return { data: rows.map((c) => toCustomerView(c, cfg.loyalty.tiers)), total };
  }

  /** GET /crm/customers/lookup?phone=. */
  async lookup(phone: string, auth: AuthUser): Promise<CustomerView> {
    const e164 = this.requirePhone(phone);
    const c = await this.repo.findByPhoneHash(hashPhone(e164));
    if (!c) throw apiError(404, 'CUSTOMER_NOT_FOUND', 'No customer with this number');
    return toCustomerView(c, (await this.config.get(auth.tenantId)).loyalty.tiers);
  }

  /** GET /crm/customers/:id. */
  async detail(id: string, auth: AuthUser) {
    const cfg = await this.config.get(auth.tenantId);
    const c = await this.mustFind(id);
    const [orders, upcoming] = await Promise.all([
      this.repo.recentVisits(id),
      this.repo.upcomingReservations(id, new Date()),
    ]);
    const entries = await this.repo.ledgerForOrders(orders.map((o) => o.id), id);
    const sum = (orderId: string, type: LoyaltyEntryType) =>
      entries.filter((e) => e.orderId === orderId && e.type === type).reduce((s, e) => s + e.points, 0);
    return {
      ...toCustomerView(c, cfg.loyalty.tiers),
      visitsRecent: orders.map((o) => ({
        orderId: o.id,
        invoiceNumber: o.invoiceNumber,
        paidAt: o.paidAt ? o.paidAt.toISOString() : null,
        total: money(o.grandTotal),
        pointsEarned: sum(o.id, 'EARN'),
        pointsRedeemed: -sum(o.id, 'REDEEM'),
      })),
      // Slim shape: R-C owns the full ReservationView (see docs/phase-6/reports/R-B.md).
      reservationsUpcoming: upcoming.map((r) => ({
        id: r.id,
        guestName: r.guestName,
        partySize: r.partySize,
        startAt: r.startAt.toISOString(),
        endAt: r.endAt.toISOString(),
        status: r.status,
        deposit: { status: r.depositStatus, amount: r.depositAmount ? money(r.depositAmount) : null },
      })),
    };
  }

  /** POST /crm/customers. */
  async create(dto: CreateCustomerDto, auth: AuthUser): Promise<CustomerView> {
    const name = (dto.name ?? '').trim();
    if (!name) throw apiError(400, 'NAME_REQUIRED', 'Enter the customer name');
    const cfg = await this.config.get(auth.tenantId);
    const phoneE164 = dto.phone?.trim() ? this.requirePhone(dto.phone) : null;
    const phoneHash = phoneE164 ? hashPhone(phoneE164) : null;
    if (phoneHash) await this.assertPhoneFree(phoneHash, null);

    const data: Prisma.CustomerUncheckedCreateInput = {
      tenantId: auth.tenantId,
      name,
      phoneE164,
      phoneHash,
      email: this.cleanEmail(dto.email),
      birthday: this.cleanBirthday(dto.birthday),
      notes: dto.notes?.trim() || null,
      tierKey: cfg.loyalty.tiers[0].key,
      consentWhatsapp: dto.consent?.whatsapp ?? false,
      consentSms: dto.consent?.sms ?? false,
      consentEmail: dto.consent?.email ?? false,
      consentUpdatedAt: dto.consent ? new Date() : null,
      source: dto.source ?? 'STAFF',
      createdById: auth.userId,
    };
    try {
      const c = await this.repo.createCustomer(data);
      return toCustomerView(c, cfg.loyalty.tiers);
    } catch (e) {
      throw await this.mapClash(e, phoneHash);
    }
  }

  /** PATCH /crm/customers/:id. */
  async update(id: string, dto: UpdateCustomerDto, auth: AuthUser): Promise<CustomerView> {
    const cfg = await this.config.get(auth.tenantId);
    const c = await this.mustFind(id);
    if (c.erasedAt) throw apiError(409, 'CUSTOMER_ERASED', 'This customer was erased');

    const data: Prisma.CustomerUncheckedUpdateInput = {};
    if (dto.name !== undefined) {
      const name = dto.name.trim();
      if (!name) throw apiError(400, 'NAME_REQUIRED', 'Enter the customer name');
      data.name = name;
    }
    let newHash: string | null = null;
    if (dto.phone !== undefined) {
      if (dto.phone.trim() === '') {
        data.phoneE164 = null;
        data.phoneHash = null;
      } else {
        const e164 = this.requirePhone(dto.phone);
        newHash = hashPhone(e164);
        await this.assertPhoneFree(newHash, id);
        data.phoneE164 = e164;
        data.phoneHash = newHash;
      }
    }
    if (dto.email !== undefined) data.email = this.cleanEmail(dto.email);
    if (dto.birthday !== undefined) data.birthday = this.cleanBirthday(dto.birthday);
    if (dto.notes !== undefined) data.notes = dto.notes.trim() || null;
    if (dto.consent) {
      if (dto.consent.whatsapp !== undefined) data.consentWhatsapp = dto.consent.whatsapp;
      if (dto.consent.sms !== undefined) data.consentSms = dto.consent.sms;
      if (dto.consent.email !== undefined) data.consentEmail = dto.consent.email;
      data.consentUpdatedAt = new Date();
    }
    try {
      const updated = await this.repo.updateCustomer(id, data);
      return toCustomerView(updated, cfg.loyalty.tiers);
    } catch (e) {
      throw await this.mapClash(e, newHash);
    }
  }

  /** GET /crm/customers/:id/ledger. */
  async ledger(id: string) {
    await this.mustFind(id);
    const rows = await this.repo.ledger(id);
    const users = await this.repo.usersByIds([...new Set(rows.map((r) => r.createdById).filter((x): x is string => !!x))]);
    const names = new Map(users.map((u) => [u.id, u.displayName ?? u.username]));
    return {
      data: rows.map((r) => ({
        id: r.id,
        type: r.type,
        points: r.points,
        orderId: r.orderId,
        reason: r.reason,
        createdAt: r.createdAt.toISOString(),
        createdBy: r.createdById ? names.get(r.createdById) ?? null : null,
      })),
    };
  }

  /** POST /crm/customers/:id/points. A debit that would take the balance below zero is refused. */
  async adjustPoints(id: string, points: number, reason: string, auth: AuthUser): Promise<CustomerView> {
    const cfg = await this.config.get(auth.tenantId);
    const text = reason.trim();
    if (text.length < 3) throw apiError(400, 'REASON_REQUIRED', 'Give a reason of at least 3 characters');
    const c = await this.mustFind(id);
    if (c.erasedAt) throw apiError(409, 'CUSTOMER_ERASED', 'This customer was erased');

    const updated = await this.repo.transaction(async (tx) => {
      const changed = await this.repo.changeBalance(tx, id, points);
      if (changed !== 1) {
        throw apiError(409, 'POINTS_NEGATIVE_BALANCE', 'The balance cannot go below zero', { balance: c.pointsBalance });
      }
      await this.repo.addLedger(tx, {
        tenantId: auth.tenantId,
        customerId: id,
        type: 'ADJUST',
        points,
        reason: text,
        createdById: auth.userId,
      });
      return (await this.repo.findById(id, tx))!;
    });
    return toCustomerView(updated, cfg.loyalty.tiers);
  }

  /** POST /crm/customers/:id/erase: anonymise in place (D-7). Orders, spend and the ledger stay. */
  async erase(id: string, confirm: string | undefined, auth: AuthUser): Promise<CustomerView> {
    if (confirm !== 'ERASE') throw apiError(400, 'CONFIRM_REQUIRED', 'Type ERASE to confirm');
    const cfg = await this.config.get(auth.tenantId);
    const c = await this.mustFind(id);
    if (c.erasedAt) return toCustomerView(c, cfg.loyalty.tiers);
    const updated = await this.repo.transaction((tx) => this.repo.erase(tx, id, c.phoneHash, new Date()));
    return toCustomerView(updated, cfg.loyalty.tiers);
  }

  // ===========================================================================
  // Orders
  // ===========================================================================

  /** PUT /orders/:id/customer. */
  async setOrderCustomer(orderId: string, customerId: string | null, auth: AuthUser) {
    await this.repo.transaction(async (tx) => {
      const order = await this.repo.findOrder(orderId, tx);
      if (!order || (order.outletId && order.outletId !== auth.outletId)) {
        throw apiError(404, 'ORDER_NOT_FOUND', 'Order not found');
      }
      if ((CLOSED_ORDER_STATUSES as readonly string[]).includes(order.status)) {
        throw apiError(409, 'ORDER_CLOSED', 'This order is already paid or closed', { status: order.status });
      }
      if (customerId) {
        const c = await this.repo.findById(customerId, tx);
        if (!c) throw apiError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found');
        if (c.erasedAt) throw apiError(409, 'CUSTOMER_ERASED', 'This customer was erased');
      }
      await this.repo.setOrderCustomer(orderId, customerId, tx);
    });
    return this.orders.findOne(orderId, auth);
  }

  /** GET /orders/:id/loyalty: what the customer can pay with points on this bill. */
  async orderLoyalty(orderId: string, auth: AuthUser) {
    const order = await this.repo.findOrder(orderId);
    if (!order || (order.outletId && order.outletId !== auth.outletId)) {
      throw apiError(404, 'ORDER_NOT_FOUND', 'Order not found');
    }
    if (!order.customerId) return { customerId: null };
    const cfg = await this.config.get(auth.tenantId);
    const c = await this.repo.findById(order.customerId);
    if (!c || c.erasedAt) return { customerId: null };
    const payments = await this.repo.paymentsOf(orderId);
    const paid = paidAmount(payments);
    const due = D(order.grandTotal).sub(paid);
    const l = cfg.loyalty;
    const redeemable = l.enabled
      ? maxRedeemable({
          balance: c.pointsBalance,
          amountDue: due.toNumber(),
          pointValue: l.pointValue,
          maxRedeemPercent: l.maxRedeemPercent,
          minRedeemPoints: l.minRedeemPoints,
        })
      : { points: 0, value: 0 };
    return { customerId: c.id, balance: c.pointsBalance, redeemable, pointValue: l.pointValue };
  }

  // ===========================================================================
  // Hooks (CrmHookHandlers)
  // ===========================================================================

  /**
   * Redeem points as a payment (`method: LOYALTY`), inside the settle transaction. The balance is debited with a
   * guarded `updateMany` (balance >= points), so two tills cannot spend the same points.
   */
  async redeem(tx: Db, input: RedeemInput): Promise<void> {
    const order = await this.repo.findOrder(input.orderId, tx);
    if (!order?.customerId) throw apiError(400, 'LOYALTY_NO_CUSTOMER', 'Attach a customer to the order to pay with points');
    const customer = await this.repo.findById(order.customerId, tx);
    if (!customer || customer.erasedAt) throw apiError(400, 'LOYALTY_NO_CUSTOMER', 'Attach a customer to the order to pay with points');
    const l = (await this.config.get(order.tenantId)).loyalty;
    if (!l.enabled) throw apiError(400, 'LOYALTY_OVER_LIMIT', 'Loyalty points are switched off');

    const points = input.points;
    if (!Number.isInteger(points) || points <= 0) {
      throw apiError(400, 'LOYALTY_POINTS_MISMATCH', 'Points must be a whole number above zero');
    }
    if (Math.abs(input.amount - points * l.pointValue) > AMOUNT_TOLERANCE) {
      throw apiError(400, 'LOYALTY_POINTS_MISMATCH', 'The amount does not match the points', {
        expected: (points * l.pointValue).toFixed(2),
      });
    }
    // Cap by the bill (ignore the balance here: the guarded debit below is the authority on the balance).
    const cap = maxRedeemable({
      balance: Number.MAX_SAFE_INTEGER,
      amountDue: input.amountDue,
      pointValue: l.pointValue,
      maxRedeemPercent: l.maxRedeemPercent,
      minRedeemPoints: l.minRedeemPoints,
    });
    if (points < l.minRedeemPoints || points > cap.points) {
      throw apiError(400, 'LOYALTY_OVER_LIMIT', `You can redeem between ${l.minRedeemPoints} and ${cap.points} points on this bill`, {
        min: l.minRedeemPoints,
        max: cap.points,
      });
    }
    const changed = await this.repo.changeBalance(tx, customer.id, -points);
    if (changed !== 1) {
      throw apiError(409, 'LOYALTY_INSUFFICIENT', 'Not enough points', { balance: customer.pointsBalance });
    }
    await this.repo.addLedger(tx, {
      tenantId: order.tenantId,
      customerId: customer.id,
      type: 'REDEEM',
      points: -points,
      orderId: input.orderId,
      paymentId: input.paymentId,
      createdById: input.createdById,
    });
  }

  /** The paid transition: visit, spend, tier and points earned. No-op for an order without a customer. */
  async onOrderPaid(tx: Db, orderId: string): Promise<void> {
    const order = await this.repo.findOrder(orderId, tx);
    if (!order?.customerId) return;
    const customer = await this.repo.findById(order.customerId, tx);
    if (!customer || customer.erasedAt) return;
    const cfg = await this.config.get(order.tenantId);
    const l = cfg.loyalty;

    const grand = D(order.grandTotal);
    const paidByPoints = await this.repo.loyaltyPaid(tx, orderId);
    const spend = grand.sub(paidByPoints).isNegative() ? D(0) : grand.sub(paidByPoints);

    // Multiplier of the tier the customer had before this order.
    const tierBefore = l.tiers.find((t) => t.key === customer.tierKey) ?? tierFor(customer.lifetimeSpend.toNumber(), l.tiers);
    let earned = 0;
    if (l.enabled) {
      const items = await this.repo.orderItems(tx, orderId);
      const eligible = eligibleAmount({
        lines: items.map((i) => ({
          amount: i.lineTotal.toNumber(),
          isLiquor: readStoredTax(i.taxBreakdown).snapshot.isLiquor === true,
        })),
        earnOnLiquor: l.earnOnLiquor,
        paidByPoints: paidByPoints.toNumber(),
        total: grand.toNumber(),
      });
      earned = earnPoints({ eligibleAmount: eligible, earnPointsPer100: l.earnPointsPer100, multiplier: tierBefore.multiplier });
    }

    const paidAt = new Date();
    const newSpend = customer.lifetimeSpend.add(spend);
    // Tiers only move up on payment (D-3): never downgrade here.
    const byNewSpend = tierFor(newSpend.toNumber(), l.tiers);
    const nextTier = byNewSpend.minLifetimeSpend > tierBefore.minLifetimeSpend ? byNewSpend : tierBefore;
    await this.repo.updateCustomer(customer.id, {
      visits: { increment: 1 },
      lifetimeSpend: { increment: spend },
      lastVisitAt: paidAt,
      tierKey: nextTier.key,
    }, tx);
    if (earned > 0) {
      await this.repo.changeBalance(tx, customer.id, earned);
      await this.repo.addLedger(tx, {
        tenantId: order.tenantId,
        customerId: customer.id,
        type: 'EARN',
        points: earned,
        orderId,
      });
    }
  }

  /**
   * A refund: write REVERSE lines for the share of earned points to take back and redeemed points to give back,
   * and reduce lifetime spend. Ratios are cumulative (0..1) so repeated partial refunds add up exactly.
   * Visits and the tier are kept. A take-back is limited to the balance (it never goes below zero).
   */
  async onRefund(tx: Db, orderId: string, refundRatio: number, previousRatio: number): Promise<void> {
    const order = await this.repo.findOrder(orderId, tx);
    if (!order?.customerId) return;
    const customer = await this.repo.findById(order.customerId, tx);
    if (!customer) return;

    const entries = await this.repo.ledgerForOrder(tx, orderId);
    const sumOf = (pred: (e: { type: LoyaltyEntryType; points: number }) => boolean) =>
      entries.filter(pred).reduce((s, e) => s + e.points, 0);
    const earned = sumOf((e) => e.type === 'EARN');
    const redeemed = -sumOf((e) => e.type === 'REDEEM');
    const alreadyTaken = -sumOf((e) => e.type === 'REVERSE' && e.points < 0);
    const alreadyGiven = sumOf((e) => e.type === 'REVERSE' && e.points > 0);

    const target = reverseFor({ earned, redeemed, refundRatio });
    let take = Math.max(0, target.takeBack - alreadyTaken);
    const give = Math.max(0, target.giveBack - alreadyGiven);

    if (give > 0) {
      await this.repo.changeBalance(tx, customer.id, give);
      await this.repo.addLedger(tx, { tenantId: order.tenantId, customerId: customer.id, type: 'REVERSE', points: give, orderId });
    }
    if (take > 0) {
      take = Math.min(take, Math.max((await this.repo.findById(customer.id, tx))!.pointsBalance, 0));
      if (take > 0 && (await this.repo.changeBalance(tx, customer.id, -take)) === 1) {
        await this.repo.addLedger(tx, { tenantId: order.tenantId, customerId: customer.id, type: 'REVERSE', points: -take, orderId });
      }
    }

    const paidByPoints = await this.repo.loyaltyPaid(tx, orderId);
    const added = D(order.grandTotal).sub(paidByPoints);
    const reduce = added.isNegative() ? D(0) : added.mul(Math.max(0, refundRatio - previousRatio)).toDecimalPlaces(2);
    if (reduce.greaterThan(0)) {
      const fresh = (await this.repo.findById(customer.id, tx))!;
      const next = fresh.lifetimeSpend.sub(reduce);
      await this.repo.updateCustomer(customer.id, { lifetimeSpend: next.isNegative() ? D(0) : next }, tx);
    }
  }

  /**
   * Returns the profile with this phone or creates it (consent off; a service message is not marketing consent).
   * Never changes the name of an existing profile. Race-safe: a concurrent insert of the same phone is skipped
   * (`ON CONFLICT DO NOTHING`) and the winner's row is returned.
   */
  async findOrCreateByPhone(tx: Db, input: FindOrCreateByPhoneInput): Promise<CrmCustomerRef> {
    const phoneHash = hashPhone(input.phoneE164);
    const existing = await this.repo.findByPhoneHash(phoneHash, tx);
    if (existing) return { id: existing.id, created: false };
    const cfg = await this.config.get(input.tenantId);
    const created = await this.repo.insertIfAbsent(tx, {
      tenantId: input.tenantId,
      name: (input.name ?? '').trim().slice(0, 80) || 'Guest',
      phoneE164: input.phoneE164,
      phoneHash,
      tierKey: cfg.loyalty.tiers[0].key,
      source: input.source,
    });
    const row = await this.repo.findByPhoneHash(phoneHash, tx);
    if (!row) throw apiError(409, 'CUSTOMER_EXISTS', 'Could not create the customer, please try again');
    return { id: row.id, created };
  }

  /** Guest QR order: attach the existing customer with this phone; never creates one (D-2). */
  async attachGuestOrder(orderId: string, phone: string): Promise<void> {
    const e164 = normalisePhone(phone);
    if (!e164) return;
    const customer = await this.repo.findByPhoneHash(hashPhone(e164));
    if (!customer || customer.erasedAt) return;
    const order = await this.repo.findOrder(orderId);
    if (!order || order.customerId || (CLOSED_ORDER_STATUSES as readonly string[]).includes(order.status)) return;
    await this.repo.setOrderCustomer(orderId, customer.id);
  }

  // ===========================================================================
  // Helpers
  // ===========================================================================

  /** Exposed for the import service. */
  async configOf(tenantId: string): Promise<CrmConfigValue> {
    return this.config.get(tenantId);
  }

  private async mustFind(id: string) {
    const c = await this.repo.findById(id);
    if (!c) throw apiError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found');
    return c;
  }

  private requirePhone(raw: string): string {
    const e164 = normalisePhone(raw);
    if (!e164) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');
    return e164;
  }

  private async assertPhoneFree(phoneHash: string, exceptId: string | null) {
    const other = await this.repo.findByPhoneHash(phoneHash);
    if (other && other.id !== exceptId) {
      throw apiError(409, 'CUSTOMER_EXISTS', 'A customer with this number already exists', { id: other.id });
    }
  }

  private cleanEmail(v: string | undefined): string | null {
    const s = (v ?? '').trim();
    if (!s) return null;
    if (!looksLikeEmail(s)) throw apiError(400, 'EMAIL_INVALID', 'Enter a valid email address');
    return s;
  }

  private cleanBirthday(v: string | undefined): Date | null {
    const s = (v ?? '').trim();
    if (!s) return null;
    const iso = parseBirthday(s);
    if (!iso) throw apiError(400, 'BIRTHDAY_INVALID', 'Enter the birthday as YYYY-MM-DD');
    return new Date(`${iso}T00:00:00.000Z`);
  }

  /** A concurrent create with the same phone hits the unique index: report it as CUSTOMER_EXISTS. */
  private async mapClash(e: unknown, phoneHash: string | null): Promise<unknown> {
    if ((e as { code?: string })?.code === 'P2002' && phoneHash) {
      const other = await this.repo.findByPhoneHash(phoneHash);
      return apiError(409, 'CUSTOMER_EXISTS', 'A customer with this number already exists', other ? { id: other.id } : undefined);
    }
    return e;
  }
}

