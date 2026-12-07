import { Injectable } from '@nestjs/common';
import { JournalSource, OrderDiscount, OrderItem, Payment, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { TenantContext } from '../../common/tenancy/tenant-context'; // Phase 7 A-C
import { toDateOnly } from '../../common/pricing/business-date'; // Phase 7 A-C
import { DayFacts } from './day-totals';

/** Data access for the day-close reports: orders of a business window, their lines, and saved Z closes. */
@Injectable()
export class DayCloseRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  async outletTimezone(outletId: string): Promise<string> {
    const outlet = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return outlet?.timezone ?? 'Asia/Kolkata';
  }

  async outletCountry(outletId: string): Promise<string> {
    const s = await this.prisma.outletSettings.findUnique({ where: { outletId }, select: { countryCode: true } });
    return s?.countryCode ?? 'IN';
  }

  ordersInWindow(tx: Prisma.TransactionClient, outletId: string, start: Date, end: Date) {
    return tx.order.findMany({
      where: { outletId, createdAt: { gte: start, lt: end } },
      orderBy: { createdAt: 'asc' },
    });
  }

  /** Everything the totals need for a set of orders, loaded with scalar queries. */
  async factsFor(tx: Prisma.TransactionClient, orders: { outletId?: string | null; source?: string | null; channelId?: string | null; id: string; type: string; status: string; subtotal: Prisma.Decimal; discountTotal: Prisma.Decimal; serviceCharge: Prisma.Decimal; roundOff: Prisma.Decimal; grandTotal: Prisma.Decimal; taxBreakdown: Prisma.JsonValue | null }[], businessDate: string, outletIdArg?: string): Promise<DayFacts> {
    const orderIds = orders.map((o) => o.id);
    const payments: Payment[] = orderIds.length ? await tx.payment.findMany({ where: { orderId: { in: orderIds } } }) : [];
    const items: OrderItem[] = orderIds.length ? await tx.orderItem.findMany({ where: { orderId: { in: orderIds } } }) : [];
    const discounts: OrderDiscount[] = orderIds.length
      ? await tx.orderDiscount.findMany({ where: { orderId: { in: orderIds } } })
      : [];

    const productIds = [...new Set(items.map((i) => i.productId).filter((x): x is string => !!x))];
    const products = productIds.length
      ? await tx.product.findMany({ where: { id: { in: productIds } }, select: { id: true, categoryId: true } })
      : [];
    const categoryIds = [...new Set(products.map((p) => p.categoryId).filter((x): x is string => !!x))];
    const categories = categoryIds.length
      ? await tx.category.findMany({ where: { id: { in: categoryIds } }, select: { id: true, name: true } })
      : [];

    // Phase 10: the kind of each online channel, for the channel split of the totals.
    const channelIds = [...new Set(orders.map((o) => o.channelId).filter((x): x is string => !!x))];
    const channels = channelIds.length
      ? await tx.onlineChannel.findMany({ where: { id: { in: channelIds } }, select: { id: true, kind: true } })
      : [];

    const userIds = [...new Set(discounts.map((d) => d.createdById))];
    const users = userIds.length
      ? await tx.user.findMany({ where: { id: { in: userIds } }, select: { id: true, displayName: true, username: true } })
      : [];

    return {
      businessDate,
      orders: orders.map((o) => ({
        id: o.id,
        status: o.status,
        type: o.type,
        subtotal: o.subtotal,
        discountTotal: o.discountTotal,
        serviceCharge: o.serviceCharge,
        roundOff: o.roundOff,
        grandTotal: o.grandTotal,
        taxBreakdown: o.taxBreakdown,
        source: o.source ?? null,
        channelId: o.channelId ?? null,
      })),
      payments: payments.map((p) => ({
        orderId: p.orderId,
        paymentMethod: p.paymentMethod,
        amount: p.amount,
        tipAmount: p.tipAmount,
        status: p.status,
        reference: p.reference,
      })),
      items: items.map((i) => ({
        orderId: i.orderId,
        productId: i.productId,
        quantity: i.quantity,
        net: i.grossAmount.sub(i.discountAmount),
        status: i.status,
      })),
      discounts: discounts.map((d) => ({ orderId: d.orderId, amount: d.amount, createdById: d.createdById })),
      categoryOfProduct: new Map(products.map((p) => [p.id, p.categoryId])),
      categoryNames: new Map(categories.map((c) => [c.id, c.name])),
      userNames: new Map(users.map((u) => [u.id, u.displayName ?? u.username])),
      channelKinds: new Map(channels.map((c) => [c.id, c.kind as string])),
      ...(await this.drawerFacts(tx, outletIdArg ?? orders.find((o) => o.outletId)?.outletId ?? TenantContext.get()?.outletId, businessDate)),
    };
  }

  /**
   * Phase 7 A-C: paid-ins, paid-outs and cash-drawer expenses of the business date, for the expected cash.
   * The outlet is the explicit argument, else the orders' outlet, else the request's outlet (so existing call sites
   * do not change). No outlet known: no drawer facts (0).
   */
  private async drawerFacts(tx: Prisma.TransactionClient, outletId: string | undefined, businessDate: string) {
    if (!outletId) return {};
    const day = toDateOnly(businessDate);
    const moves = await tx.cashMovement.groupBy({
      by: ['type'],
      where: { outletId, businessDate: day },
      _sum: { amount: true },
    });
    const sumOf = (t: 'PAID_IN' | 'PAID_OUT') => moves.find((m) => m.type === t)?._sum.amount ?? new Prisma.Decimal(0);
    const expenses = await tx.expense.aggregate({
      where: { outletId, date: day, paidFrom: 'CASH_DRAWER', deletedAt: null },
      _sum: { amount: true },
    });
    return {
      paidIns: sumOf('PAID_IN'),
      paidOuts: sumOf('PAID_OUT'),
      drawerExpenses: expenses._sum.amount ?? new Prisma.Decimal(0),
    };
  }

  findZClose(tx: Prisma.TransactionClient, outletId: string, businessDate: Date) {
    return tx.dayClose.findFirst({ where: { outletId, kind: 'Z', businessDate } });
  }

  createDayClose(tx: Prisma.TransactionClient, data: Prisma.DayCloseUncheckedCreateInput) {
    return tx.dayClose.create({ data });
  }

  /** Links the given orders to a day close (the Z report). */
  linkOrders(tx: Prisma.TransactionClient, orderIds: string[], dayCloseId: string) {
    return tx.order.updateMany({ where: { id: { in: orderIds } }, data: { dayCloseId } });
  }

  listDayCloses(outletId: string, take: number) {
    return this.prisma.dayClose.findMany({ where: { outletId }, orderBy: { createdAt: 'desc' }, take });
  }

  // Phase 7: Z lock, unlock and the preview extras.

  findDayCloseById(tx: Prisma.TransactionClient, id: string) {
    return tx.dayClose.findFirst({ where: { id } });
  }

  updateDayClose(tx: Prisma.TransactionClient, id: string, data: Prisma.DayCloseUncheckedUpdateInput) {
    return tx.dayClose.update({ where: { id }, data });
  }

  /** The most recent locked Z before a business date: its `openingFloat` is the float the next day starts with. */
  previousLockedClose(tx: Prisma.TransactionClient, outletId: string, before: Date) {
    return tx.dayClose.findFirst({
      where: { outletId, kind: 'Z', lockedAt: { not: null }, businessDate: { lt: before } },
      orderBy: { businessDate: 'desc' },
    });
  }

  /** Users of an outlet with their persona, for the manager PIN match. Only active, non-deleted users. */
  outletStaff(outletId: string) {
    return this.prisma.userOutlet.findMany({
      where: { outletId, user: { isActive: true, deletedAt: null } },
      select: { userId: true, personaId: true },
    });
  }

  /** Paid-in and paid-out cash movements of the business date (CashMovement, Phase 7 A-C writes them). */
  async cashMovementSums(tx: Prisma.TransactionClient, outletId: string, businessDate: Date) {
    const one = async (type: 'PAID_IN' | 'PAID_OUT') => {
      const r = await tx.cashMovement.aggregate({
        where: { outletId, businessDate, type },
        _sum: { amount: true },
        _count: { _all: true },
      });
      return { amount: r._sum.amount ?? new Prisma.Decimal(0), count: r._count._all };
    };
    return { paidIns: await one('PAID_IN'), paidOuts: await one('PAID_OUT') };
  }

  /** Expenses paid from the cash drawer on the business date (not deleted). */
  async drawerExpenseSum(tx: Prisma.TransactionClient, outletId: string, businessDate: Date) {
    const r = await tx.expense.aggregate({
      where: { outletId, date: businessDate, paidFrom: 'CASH_DRAWER', deletedAt: null },
      _sum: { amount: true },
      _count: { _all: true },
    });
    return { amount: r._sum.amount ?? new Prisma.Decimal(0), count: r._count._all };
  }

  /** Journal entries posted for these source ids (the day close id) in these sources. */
  journalEntriesFor(tx: Prisma.TransactionClient, sourceIds: string[], sources: JournalSource[]) {
    return tx.journalEntry.findMany({
      where: { sourceId: { in: sourceIds }, source: { in: sources } },
      select: { id: true, source: true, sourceId: true, reversalOfId: true },
      orderBy: { createdAt: 'asc' },
    });
  }

  /**
   * Frees the (source, sourceId) idempotency key of an entry that was reversed by an unlock, so a re-lock can post a
   * fresh set. Only the source id tag changes; dates, amounts and lines stay as posted.
   */
  retagJournalSourceId(tx: Prisma.TransactionClient, entryId: string, sourceId: string) {
    return tx.journalEntry.update({ where: { id: entryId }, data: { sourceId } });
  }

  /** Id of the DAY_CLOSE journal of a day close, when posted. */
  async dayCloseJournalId(tx: Prisma.TransactionClient, dayCloseId: string): Promise<string | null> {
    const row = await tx.journalEntry.findFirst({ where: { source: 'DAY_CLOSE', sourceId: dayCloseId }, select: { id: true } });
    return row?.id ?? null;
  }
}
