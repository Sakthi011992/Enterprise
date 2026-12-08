import { Injectable } from '@nestjs/common';
import { PrismaService } from '../../prisma/prisma.service';

type Row = Record<string, unknown>;
type Page = { tenantId: string; skip: number; take: number };

/**
 * Reads the main tenant tables page by page for the data export. Tenant-scoped delegates are filtered by the request's
 * tenant context and by the explicit tenantId.
 */
@Injectable()
export class DataExportRepository {
  constructor(private prisma: PrismaService) {}

  /** Table name (file name in the zip) -> page reader. Order is the order of files in the zip. */
  readers(): { name: string; read: (p: Page) => Promise<Row[]> }[] {
    const asRows = (rows: unknown) => rows as Row[];
    const order = { orderBy: { id: 'asc' as const } };
    return [
      { name: 'outlets', read: async (p) => asRows(await this.prisma.outlet.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'users', read: async (p) => asRows(await this.prisma.user.findMany({ where: { tenantId: p.tenantId, deletedAt: null }, skip: p.skip, take: p.take, ...order })) },
      { name: 'categories', read: async (p) => asRows(await this.prisma.category.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'products', read: async (p) => asRows(await this.prisma.product.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'customers', read: async (p) => asRows(await this.prisma.customer.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'orders', read: async (p) => asRows(await this.prisma.order.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'payments', read: async (p) => asRows(await this.prisma.payment.findMany({ where: { order: { tenantId: p.tenantId } }, skip: p.skip, take: p.take, ...order })) },
      { name: 'stock_items', read: async (p) => asRows(await this.prisma.stockItem.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'vendors', read: async (p) => asRows(await this.prisma.vendor.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'purchase_orders', read: async (p) => asRows(await this.prisma.purchaseOrder.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'expenses', read: async (p) => asRows(await this.prisma.expense.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'reservations', read: async (p) => asRows(await this.prisma.reservation.findMany({ where: { tenantId: p.tenantId }, skip: p.skip, take: p.take, ...order })) },
      { name: 'saas_invoices', read: async (p) => asRows(await this.prisma.saasInvoice.findMany({ where: { tenantId: p.tenantId, status: { not: 'DRAFT' } }, skip: p.skip, take: p.take, ...order })) },
    ];
  }
}
