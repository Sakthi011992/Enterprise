import { Injectable } from '@nestjs/common';
import { OrderStatus } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

// CLOSED: takeaway and bar-counter orders close straight after payment (Phase 2).
const COUNTED: OrderStatus[] = [OrderStatus.PAID, OrderStatus.PARTIALLY_PAID, OrderStatus.CLOSED];

@Injectable()
export class ReportsRepository {
  constructor(private prisma: PrismaService) {}

  aggregate(from: Date) {
    return this.prisma.order.aggregate({
      where: { createdAt: { gte: from }, status: { in: COUNTED } },
      _sum: { grandTotal: true, taxAmount: true },
      _count: { _all: true },
    });
  }

  topProducts(limit: number) {
    return this.prisma.orderItem.groupBy({
      by: ['productId', 'productName'],
      where: { productId: { not: null } }, // Phase 10: packaging and delivery-fee lines are not products
      _sum: { quantity: true, lineTotal: true },
      orderBy: { _sum: { quantity: 'desc' } },
      take: limit,
    });
  }

  recentOrders(limit: number) {
    return this.prisma.order.findMany({
      take: limit,
      orderBy: { createdAt: 'desc' },
      include: { cashier: { select: { username: true } } },
    });
  }

  // ---------------------------------------------------------------------------
  // Phase 10: channels report
  // ---------------------------------------------------------------------------

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  /** Paid (PAID / CLOSED) orders created in [start, end). */
  paidOrdersIn(outletId: string, start: Date, end: Date) {
    return this.prisma.order.findMany({
      where: { outletId, createdAt: { gte: start, lt: end }, status: { in: [OrderStatus.PAID, OrderStatus.CLOSED] } },
      select: { source: true, channelId: true, grandTotal: true },
    });
  }

  /** Voided orders created in [start, end). */
  voidedOrdersIn(outletId: string, start: Date, end: Date) {
    return this.prisma.order.findMany({
      where: { outletId, createdAt: { gte: start, lt: end }, status: OrderStatus.VOID },
      select: { source: true, channelId: true, grandTotal: true },
    });
  }

  /** Online orders cancelled in [start, end), accepted or not. */
  cancelledOnlineIn(outletId: string, start: Date, end: Date) {
    return this.prisma.onlineOrder.findMany({
      where: { outletId, status: 'CANCELLED', cancelledAt: { gte: start, lt: end } },
      select: { kind: true, total: true },
    });
  }

  channelKinds(outletId: string) {
    return this.prisma.onlineChannel.findMany({ where: { outletId }, select: { id: true, kind: true } });
  }

  /** Live settlements whose period overlaps [from, to] (date-only). */
  settlementsOverlapping(outletId: string, from: Date, to: Date) {
    return this.prisma.aggregatorSettlement.findMany({
      where: { outletId, status: { not: 'VOID' }, periodFrom: { lte: to }, periodTo: { gte: from } },
      select: { channelId: true, periodFrom: true, periodTo: true, commission: true, commissionGst: true, tds: true, otherDeductions: true },
    });
  }
}
