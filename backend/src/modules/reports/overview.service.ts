// GET /reports/overview: the redesigned owner dashboard (Dec 2026, Designer
// audit PR #30, Dashboard option B). Scoped to the signed-in outlet and its
// business day (05:00 cut-off, outlet timezone).
import { Injectable } from '@nestjs/common';
import { OrderStatus, OrderType } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor } from '../../common/pricing/business-date';
import { addDays, dayWindow } from '../orders/business-day-window';
import { avgTicketSeconds } from '../kds/kds-math';
import { OverviewOrderFact, OverviewPeriod, bucketLabels, buildKpis, bucketSums, paymentMix, topItems } from './overview';

const COUNTED: OrderStatus[] = [OrderStatus.PAID, OrderStatus.PARTIALLY_PAID, OrderStatus.CLOSED];
const OPEN: OrderStatus[] = [OrderStatus.OPEN, OrderStatus.SENT, OrderStatus.BILLED, OrderStatus.PENDING];
const HOUR = 3_600_000;
const DAY = 24 * HOUR;
/** A dine-in bill open longer than this counts as a long stay. */
const LONG_STAY_MS = 90 * 60_000;

@Injectable()
export class OverviewService {
  constructor(private prisma: PrismaService) {}

  async get(auth: AuthUser, period: string = 'today') {
    if (!['today', 'week', 'month'].includes(period)) {
      throw apiError(400, 'PERIOD_INVALID', 'Period must be today, week or month', { period });
    }
    const p = period as OverviewPeriod;
    const outletId = auth.outletId;
    const now = new Date();
    const outlet = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    const today = businessDateFor(now, tz, '05:00');

    // Current window [start, now) and comparison window of the same length.
    let start: Date;
    let prevStart: Date;
    let buckets: number;
    let compareLabel: string;
    if (p === 'today') {
      start = dayWindow(today, tz).start;
      prevStart = new Date(start.getTime() - 7 * DAY);
      buckets = 24;
      compareLabel = 'same day last week';
    } else if (p === 'week') {
      start = dayWindow(addDays(today, -6), tz).start;
      prevStart = new Date(start.getTime() - 7 * DAY);
      buckets = 7;
      compareLabel = 'previous 7 days';
    } else {
      const first = `${today.slice(0, 8)}01`;
      start = dayWindow(first, tz).start;
      const [y, m] = today.split('-').map(Number);
      const prevFirst = new Date(Date.UTC(y, m - 2, 1)).toISOString().slice(0, 10);
      prevStart = dayWindow(prevFirst, tz).start;
      buckets = Math.max(1, Math.ceil((now.getTime() - start.getTime()) / DAY));
      compareLabel = 'same days last month';
    }
    const elapsed = now.getTime() - start.getTime();
    const prevEnd = new Date(prevStart.getTime() + elapsed);
    const bucketMs = p === 'today' ? HOUR : DAY;
    const bucketOf = (from: Date) => (f: OverviewOrderFact) => Math.floor((f.createdAt.getTime() - from.getTime()) / bucketMs);

    const [current, previous, prevFullDay, items, prevItems, payments, tables, openOrders, kds] = await Promise.all([
      this.orders(outletId, start, now),
      this.orders(outletId, prevStart, prevEnd),
      // Today's chart compares with the whole of last week's same day.
      p === 'today' ? this.orders(outletId, prevStart, new Date(prevStart.getTime() + DAY)) : Promise.resolve([]),
      this.items(outletId, start, now),
      this.items(outletId, prevStart, prevEnd),
      this.prisma.payment.findMany({
        where: { order: { outletId }, createdAt: { gte: start, lt: now }, status: 'PAID' },
        select: { paymentMethod: true, amount: true },
      }),
      this.prisma.diningTable.findMany({ where: { outletId, isActive: true, mergedIntoId: null }, select: { status: true } }),
      this.prisma.order.findMany({
        where: { outletId, status: { in: OPEN } },
        select: { grandTotal: true, createdAt: true, type: true },
      }),
      this.prisma.ticket.findMany({
        where: { outletId, createdAt: { gte: dayWindow(today, tz).start }, readyAt: { not: null } },
        select: { createdAt: true, readyAt: true },
      }),
    ]);

    const kpis = buildKpis(current, previous, buckets, bucketOf(start));
    const chartPrev = p === 'today' ? prevFullDay : previous;
    const sales = {
      bucket: p === 'today' ? 'hour' : 'day',
      // Bucket 0 starts at the window start (05:00 local for today).
      startsAt: start.toISOString(),
      // Labels in the outlet's time zone, so a phone in another zone still reads "7 pm".
      labels: bucketLabels(start, buckets, bucketMs, tz, p === 'today' ? 'hour' : 'day'),
      current: bucketSums(current, buckets, bucketOf(start), (f) => f.net),
      previous: bucketSums(chartPrev, buckets, bucketOf(prevStart), (f) => f.net),
    };

    return {
      period: p,
      compareLabel,
      updatedAt: now.toISOString(),
      kpis,
      sales,
      topItems: topItems(items, prevItems),
      payments: paymentMix(payments.map((x) => ({ method: x.paymentMethod, amount: Number(x.amount) }))),
      rightNow: {
        openTables: tables.filter((t) => t.status !== 'FREE').length,
        totalTables: tables.length,
        openBills: openOrders.length,
        openBillsAmount: Math.round(openOrders.reduce((s, o) => s + Number(o.grandTotal), 0) * 100) / 100,
        kitchenAvgSeconds: avgTicketSeconds(kds),
        longStays: openOrders.filter((o) => o.type === OrderType.DINE_IN && now.getTime() - o.createdAt.getTime() > LONG_STAY_MS).length,
      },
    };
  }

  private async orders(outletId: string, from: Date, to: Date): Promise<OverviewOrderFact[]> {
    const rows = await this.prisma.order.findMany({
      where: { outletId, createdAt: { gte: from, lt: to }, status: { in: COUNTED } },
      select: { createdAt: true, subtotal: true, discountTotal: true, grandTotal: true, covers: true },
    });
    return rows.map((o) => ({
      createdAt: o.createdAt,
      net: Number(o.subtotal) - Number(o.discountTotal),
      grand: Number(o.grandTotal),
      covers: o.covers,
    }));
  }

  private async items(outletId: string, from: Date, to: Date) {
    const rows = await this.prisma.orderItem.groupBy({
      by: ['productName'],
      where: {
        productId: { not: null },
        voidedAt: null,
        order: { outletId, createdAt: { gte: from, lt: to }, status: { in: COUNTED } },
      },
      _sum: { quantity: true, lineTotal: true },
    });
    return rows.map((r) => ({ name: r.productName, quantity: r._sum.quantity ?? 0, revenue: Number(r._sum.lineTotal ?? 0) }));
  }
}
