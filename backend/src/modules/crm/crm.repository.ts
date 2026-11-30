import { Injectable } from '@nestjs/common';
import { LoyaltyEntry, LoyaltyEntryType, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Orders that no longer accept a customer change. */
export const CLOSED_ORDER_STATUSES = ['PAID', 'CLOSED', 'VOID', 'REFUNDED'] as const;

/** Data access for customers and their points ledger. Only this class touches Prisma for the CRM. */
@Injectable()
export class CrmRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  // ---- customers -------------------------------------------------------------------------

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  findById(id: string, db: Db = this.prisma) {
    return db.customer.findUnique({ where: { id } });
  }

  findByPhoneHash(phoneHash: string, db: Db = this.prisma) {
    return db.customer.findFirst({ where: { phoneHash } });
  }

  list(where: Prisma.CustomerWhereInput, skip: number, take: number) {
    return this.prisma.$transaction([
      this.prisma.customer.findMany({
        where,
        skip,
        take,
        orderBy: [{ lastVisitAt: { sort: 'desc', nulls: 'last' } }, { createdAt: 'desc' }],
      }),
      this.prisma.customer.count({ where }),
    ]);
  }

  /** Customers with a birthday on file (id + date only), for the in-memory "birthday this week" filter. */
  birthdayCandidates() {
    return this.prisma.customer.findMany({
      where: { birthday: { not: null }, erasedAt: null },
      select: { id: true, birthday: true },
    });
  }

  createCustomer(data: Prisma.CustomerUncheckedCreateInput, db: Db = this.prisma) {
    return db.customer.create({ data });
  }

  /** Insert that never fails on a concurrent duplicate phone (the caller re-reads the row). */
  async insertIfAbsent(db: Db, data: Prisma.CustomerUncheckedCreateInput): Promise<boolean> {
    const r = await db.customer.createMany({ data: [data], skipDuplicates: true });
    return r.count === 1;
  }

  updateCustomer(id: string, data: Prisma.CustomerUncheckedUpdateInput, db: Db = this.prisma) {
    return db.customer.update({ where: { id }, data });
  }

  /**
   * Guarded balance change: a debit only applies while the balance covers it, so concurrent redeems can
   * never take it below zero. Returns the number of rows changed (1 or 0).
   */
  async changeBalance(db: Db, id: string, delta: number): Promise<number> {
    const r = await db.customer.updateMany({
      where: delta < 0 ? { id, pointsBalance: { gte: -delta } } : { id },
      data: { pointsBalance: delta < 0 ? { decrement: -delta } : { increment: delta } },
    });
    return r.count;
  }

  addLedger(db: Db, data: Prisma.LoyaltyEntryUncheckedCreateInput): Promise<LoyaltyEntry> {
    return db.loyaltyEntry.create({ data });
  }

  ledger(customerId: string, take = 200) {
    return this.prisma.loyaltyEntry.findMany({ where: { customerId }, orderBy: { createdAt: 'desc' }, take });
  }

  ledgerForOrder(db: Db, orderId: string) {
    return db.loyaltyEntry.findMany({ where: { orderId }, select: { type: true, points: true } });
  }

  ledgerForOrders(orderIds: string[], customerId: string) {
    return orderIds.length
      ? this.prisma.loyaltyEntry.findMany({
          where: { customerId, orderId: { in: orderIds }, type: { in: [LoyaltyEntryType.EARN, LoyaltyEntryType.REDEEM] } },
          select: { orderId: true, type: true, points: true },
        })
      : Promise.resolve([] as { orderId: string | null; type: LoyaltyEntryType; points: number }[]);
  }

  usersByIds(ids: string[]) {
    return ids.length
      ? this.prisma.user.findMany({ where: { id: { in: ids } }, select: { id: true, displayName: true, username: true } })
      : Promise.resolve([] as { id: string; displayName: string | null; username: string }[]);
  }

  recentVisits(customerId: string, take = 20) {
    return this.prisma.order.findMany({
      where: { customerId, status: { in: ['PAID', 'CLOSED', 'REFUNDED'] } },
      orderBy: { paidAt: 'desc' },
      take,
      select: { id: true, invoiceNumber: true, paidAt: true, grandTotal: true },
    });
  }

  /** Slim upcoming bookings (R-C owns the full ReservationView; see the R-B report). */
  upcomingReservations(customerId: string, from: Date) {
    return this.prisma.reservation.findMany({
      where: { customerId, startAt: { gte: from }, status: { in: ['UNCONFIRMED', 'CONFIRMED'] } },
      orderBy: { startAt: 'asc' },
      take: 10,
      select: { id: true, guestName: true, partySize: true, startAt: true, endAt: true, status: true, depositStatus: true, depositAmount: true },
    });
  }

  /** Erase: anonymise the profile and the bookings that name it. Orders, spend and the ledger stay. */
  async erase(db: Db, id: string, phoneHash: string | null, at: Date) {
    const customer = await db.customer.update({
      where: { id },
      data: {
        name: 'Erased customer',
        phoneE164: null,
        phoneHash: null,
        email: null,
        birthday: null,
        notes: null,
        consentWhatsapp: false,
        consentSms: false,
        consentEmail: false,
        consentUpdatedAt: at,
        erasedAt: at,
      },
    });
    // R-C owns the reservations module; the anonymisation is done here with a direct update (see report).
    await db.reservation.updateMany({
      where: phoneHash ? { OR: [{ customerId: id }, { phoneHash }] } : { customerId: id },
      data: { guestName: 'Erased customer', phoneE164: null, phoneHash: null },
    });
    return customer;
  }

  // ---- orders ----------------------------------------------------------------------------

  findOrder(orderId: string, db: Db = this.prisma) {
    return db.order.findUnique({
      where: { id: orderId },
      select: { id: true, tenantId: true, outletId: true, status: true, customerId: true, grandTotal: true },
    });
  }

  setOrderCustomer(orderId: string, customerId: string | null, db: Db = this.prisma) {
    return db.order.update({ where: { id: orderId }, data: { customerId } });
  }

  orderItems(db: Db, orderId: string) {
    return db.orderItem.findMany({
      where: { orderId, status: { not: 'VOIDED' } },
      select: { lineTotal: true, taxBreakdown: true },
    });
  }

  /** Sum of positive LOYALTY payment lines (the part of the bill paid with points). */
  async loyaltyPaid(db: Db, orderId: string): Promise<Prisma.Decimal> {
    const rows = await db.payment.findMany({
      where: { orderId, paymentMethod: 'LOYALTY', status: 'PAID', amount: { gt: 0 } },
      select: { amount: true },
    });
    return rows.reduce((sum, r) => sum.add(r.amount), new Prisma.Decimal(0));
  }

  paymentsOf(orderId: string) {
    return this.prisma.payment.findMany({ where: { orderId }, select: { amount: true, status: true } });
  }
}
