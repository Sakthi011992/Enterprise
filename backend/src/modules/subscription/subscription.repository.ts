import { Injectable } from '@nestjs/common';
import { Prisma, PlanRequestKind } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { TenantContext } from '../../common/tenancy/tenant-context';

type Tx = Prisma.TransactionClient;

export interface InvoiceRow {
  id: string;
  number: string;
  periodStart: Date;
  periodEnd: Date;
  subtotal: Prisma.Decimal;
  cgst: Prisma.Decimal;
  sgst: Prisma.Decimal;
  igst: Prisma.Decimal;
  total: Prisma.Decimal;
  status: string;
  issuedAt: Date;
  dueAt: Date;
  paidAt: Date | null;
}

export interface AddonRow {
  id: string;
  key: string;
  name: string;
  priceMonthly: Prisma.Decimal;
  priceYearly: Prisma.Decimal;
  isActive: boolean;
}

export interface PlanRequestRow {
  id: string;
  kind: string;
  planKey: string | null;
  addonKey: string | null;
  cycle: string | null;
  note: string | null;
  status: string;
  createdAt: Date;
}

const INVOICE_SELECT = {
  id: true,
  number: true,
  periodStart: true,
  periodEnd: true,
  subtotal: true,
  cgst: true,
  sgst: true,
  igst: true,
  total: true,
  status: true,
  issuedAt: true,
  dueAt: true,
  paidAt: true,
} as const;

/** Data access for the tenant's subscription pages. Platform tables are read as system; tenant tables are scoped. */
@Injectable()
export class SubscriptionRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 30_000 });
  }

  /** Active add-ons offered for sale (platform table, not tenant scoped). */
  addons(): Promise<AddonRow[]> {
    return TenantContext.runAsSystem(() =>
      this.prisma.addon.findMany({
        where: { isActive: true },
        select: { id: true, key: true, name: true, priceMonthly: true, priceYearly: true, isActive: true },
        orderBy: { key: 'asc' },
      }),
    );
  }

  async addonByKey(key: string): Promise<{ key: string; isActive: boolean } | null> {
    return TenantContext.runAsSystem(() =>
      this.prisma.addon.findFirst({ where: { key }, select: { key: true, isActive: true } }),
    );
  }

  /** Subscription fields the page shows that the entitlement cache does not keep. */
  subscriptionInfo(tenantId: string) {
    return TenantContext.runAsSystem(() =>
      this.prisma.subscription.findFirst({
        where: { tenantId },
        select: {
          cycle: true,
          customPrice: true,
          currentPeriodEnd: true,
          addons: { select: { quantity: true, addon: { select: { key: true } } } },
        },
      }),
    );
  }

  async findActiveOutlet(tenantId: string, outletId: string): Promise<{ id: string } | null> {
    return this.prisma.outlet.findFirst({ where: { id: outletId, tenantId, isActive: true }, select: { id: true } });
  }

  async tenantName(tenantId: string): Promise<string | null> {
    const row = await TenantContext.runAsSystem(() =>
      this.prisma.tenant.findFirst({ where: { id: tenantId }, select: { name: true } }),
    );
    return row?.name ?? null;
  }

  // ---- outlet toggles -------------------------------------------------------------------------------------------

  upsertToggle(tx: Tx, tenantId: string, outletId: string, featureKey: string, enabled: boolean) {
    return tx.outletFeatureToggle.upsert({
      where: { outletId_featureKey: { outletId, featureKey } },
      create: { tenantId, outletId, featureKey, enabled },
      update: { enabled },
    });
  }

  // ---- plan requests --------------------------------------------------------------------------------------------

  pendingRequests(tenantId: string): Promise<PlanRequestRow[]> {
    return this.prisma.planChangeRequest.findMany({
      where: { tenantId, status: 'PENDING' },
      select: { id: true, kind: true, planKey: true, addonKey: true, cycle: true, note: true, status: true, createdAt: true },
      orderBy: { createdAt: 'desc' },
    });
  }

  async hasPendingRequest(
    tenantId: string,
    where: { kind: PlanRequestKind; planKey: string | null; addonKey: string | null; cycle: 'MONTHLY' | 'YEARLY' | null },
  ): Promise<boolean> {
    const n = await this.prisma.planChangeRequest.count({
      where: { tenantId, status: 'PENDING', kind: where.kind, planKey: where.planKey, addonKey: where.addonKey, cycle: where.cycle },
    });
    return n > 0;
  }

  createRequest(data: Prisma.PlanChangeRequestUncheckedCreateInput): Promise<PlanRequestRow> {
    return this.prisma.planChangeRequest.create({
      data,
      select: { id: true, kind: true, planKey: true, addonKey: true, cycle: true, note: true, status: true, createdAt: true },
    });
  }

  // ---- invoices -------------------------------------------------------------------------------------------------

  /** Drafts are internal: tenants see issued, paid, overdue and void invoices only. */
  listInvoices(tenantId: string): Promise<InvoiceRow[]> {
    return this.prisma.saasInvoice.findMany({
      where: { tenantId, status: { not: 'DRAFT' } },
      select: INVOICE_SELECT,
      orderBy: { issuedAt: 'desc' },
      take: 100,
    });
  }

  findInvoice(tenantId: string, id: string): Promise<{ id: string; number: string } | null> {
    return this.prisma.saasInvoice.findFirst({
      where: { id, tenantId, status: { not: 'DRAFT' } },
      select: { id: true, number: true },
    });
  }
}
