import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';
import { Tx } from '../tenants/tenants.repository';

const UNPAID = ['ISSUED', 'OVERDUE'] as const;

/** Data access for SaaS invoices. */
@Injectable()
export class BillingRepository {
  constructor(private prisma: PrismaService) {}

  /** Every number used in a financial year (the table is small; the caller parses the sequence). */
  async numbersInYear(tx: Tx, fy: string): Promise<string[]> {
    const rows = await tx.saasInvoice.findMany({ where: { number: { startsWith: `SAAS/${fy}/` } }, select: { number: true } });
    return rows.map((r) => r.number);
  }

  createInvoice(tx: Tx, data: Prisma.SaasInvoiceUncheckedCreateInput) {
    return tx.saasInvoice.create({ data });
  }

  list(filter: { status?: string; tenantId?: string }) {
    const where: Prisma.SaasInvoiceWhereInput = {};
    if (filter.status) where.status = filter.status as Prisma.SaasInvoiceWhereInput['status'];
    if (filter.tenantId) where.tenantId = filter.tenantId;
    return this.prisma.saasInvoice.findMany({ where, orderBy: { issuedAt: 'desc' }, take: 500 });
  }

  find(id: string) {
    return this.prisma.saasInvoice.findUnique({ where: { id } });
  }

  /** Marks an unpaid invoice paid; returns the number of rows changed (0 when it was no longer unpaid). */
  async markPaid(id: string, data: { paidAt: Date; paymentMethod: string; paymentRef: string; recordedById: string }): Promise<number> {
    const r = await this.prisma.saasInvoice.updateMany({ where: { id, status: { in: [...UNPAID] } }, data: { status: 'PAID', ...data } });
    return r.count;
  }

  async markVoid(id: string): Promise<number> {
    const r = await this.prisma.saasInvoice.updateMany({ where: { id, status: { in: [...UNPAID] } }, data: { status: 'VOID' } });
    return r.count;
  }

  /** Earliest due date among the tenant's unpaid invoices, or null. */
  async oldestUnpaidDue(tenantId: string): Promise<Date | null> {
    const row = await this.prisma.saasInvoice.findFirst({ where: { tenantId, status: { in: [...UNPAID] } }, orderBy: { dueAt: 'asc' }, select: { dueAt: true } });
    return row?.dueAt ?? null;
  }

  /** ISSUED invoices of the tenant whose due date has passed become OVERDUE. */
  async markOverdue(tenantId: string, now: Date): Promise<number> {
    const r = await this.prisma.saasInvoice.updateMany({ where: { tenantId, status: 'ISSUED', dueAt: { lt: now } }, data: { status: 'OVERDUE' } });
    return r.count;
  }

  /** Atomic period roll: succeeds only while the subscription is still on `fromPeriodEnd`. */
  async rollPeriod(tx: Tx, subscriptionId: string, fromPeriodEnd: Date, data: Prisma.SubscriptionUncheckedUpdateManyInput): Promise<number> {
    const r = await tx.subscription.updateMany({ where: { id: subscriptionId, currentPeriodEnd: fromPeriodEnd }, data });
    return r.count;
  }

  /** Invoices for MRR history: everything issued since `since`. */
  forMrr(since: Date) {
    return this.prisma.saasInvoice.findMany({
      where: { periodEnd: { gte: since }, status: { not: 'VOID' } },
      select: { tenantId: true, status: true, periodStart: true, periodEnd: true, lines: true },
    });
  }

  tenantInfo(tenantId: string) {
    return this.prisma.tenant.findUnique({ where: { id: tenantId }, select: { id: true, name: true } });
  }

  profileOf(tenantId: string) {
    return this.prisma.tenantProfile.findUnique({ where: { tenantId } });
  }
}
