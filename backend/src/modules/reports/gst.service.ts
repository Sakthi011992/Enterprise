import { Injectable } from '@nestjs/common';
import { OrderStatus } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { businessDateFor } from '../../common/pricing/business-date';
import { dayWindow } from '../orders/business-day-window';
import { gstSummary, monthBounds } from './gst';

const COUNTED: OrderStatus[] = [OrderStatus.PAID, OrderStatus.PARTIALLY_PAID, OrderStatus.CLOSED];

/** Output GST for one month at the current outlet, from the bills' tax snapshots. */
@Injectable()
export class GstService {
  constructor(private prisma: PrismaService) {}

  async summary(auth: AuthUser, month?: string) {
    const outlet = await this.prisma.outlet.findFirst({ where: { id: auth.outletId }, select: { timezone: true } });
    const tz = outlet?.timezone ?? 'Asia/Kolkata';
    const wanted = month ?? businessDateFor(new Date(), tz, '05:00').slice(0, 7);
    const bounds = monthBounds(wanted);
    if (!bounds) throw apiError(400, 'MONTH_INVALID', 'Month must look like 2026-11', { month: wanted });
    const from = dayWindow(bounds.first, tz).start;
    const to = dayWindow(bounds.next, tz).start;

    const where = { outletId: auth.outletId, createdAt: { gte: from, lt: to }, status: { in: COUNTED } };
    const [items, bills] = await Promise.all([
      this.prisma.orderItem.findMany({
        where: { voidedAt: null, order: where },
        select: { lineTotal: true, taxAmount: true, taxBreakdown: true },
      }),
      this.prisma.order.count({ where }),
    ]);
    const s = gstSummary(
      items.map((i) => ({ lineTotal: Number(i.lineTotal), taxAmount: Number(i.taxAmount), breakdown: i.taxBreakdown })),
    );
    return { month: wanted, from: from.toISOString(), to: to.toISOString(), bills, ...s };
  }
}
