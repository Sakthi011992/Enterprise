import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { TenantContext } from '../../common/tenancy/tenant-context';

/** Display / kiosk device kinds: these are the "screens" a plan limits. */
export const SCREEN_DEVICE_TYPES = ['KDS', 'TV', 'KIOSK'] as const;

export type SubscriptionRow = Prisma.SubscriptionGetPayload<{
  include: {
    plan: { include: { features: true; limits: true } };
    addons: { include: { addon: true } };
  };
}>;

export interface CatalogRow {
  key: string;
  name: string;
  core: boolean;
  dependsOn: string[];
  sortOrder: number;
}

export interface OverrideRow {
  featureKey: string;
  enabled: boolean;
  until: Date | null;
}

export interface LimitOverrideRow {
  key: string;
  value: number | null;
}

export interface ToggleRow {
  outletId: string;
  featureKey: string;
  enabled: boolean;
}

export interface TenantEntitlementRows {
  subscription: SubscriptionRow | null;
  overrides: OverrideRow[];
  limitOverrides: LimitOverrideRow[];
  toggles: ToggleRow[];
}

export interface PublishedPlanRow {
  key: string;
  version: number;
  name: string;
  priceMonthly: Prisma.Decimal | null;
  priceYearly: Prisma.Decimal | null;
  features: { featureKey: string; mode: 'INCLUDED' | 'ADDON' }[];
  limits: { key: string; value: number | null }[];
}

export interface FlagRow {
  key: string;
  stage: 'OFF' | 'INTERNAL' | 'BETA' | 'PERCENT_25' | 'ALL';
  killed: boolean;
}

/**
 * Data access for entitlements and limits. Every read runs as system: the entitlement cache is keyed by an explicit
 * tenant id and is also filled from places with no tenant context (the queue sender, public routes).
 */
@Injectable()
export class EntitlementsRepository {
  constructor(private prisma: PrismaService) {}

  private sys<T>(fn: () => Promise<T>): Promise<T> {
    return TenantContext.runAsSystem(fn);
  }

  catalog(): Promise<CatalogRow[]> {
    return this.sys(() =>
      this.prisma.feature.findMany({
        select: { key: true, name: true, core: true, dependsOn: true, sortOrder: true },
        orderBy: { sortOrder: 'asc' },
      }),
    );
  }

  loadTenant(tenantId: string): Promise<TenantEntitlementRows> {
    return this.sys(async () => {
      const [subscription, overrides, limitOverrides, toggles] = await Promise.all([
        this.prisma.subscription.findFirst({
          where: { tenantId },
          include: {
            plan: { include: { features: true, limits: true } },
            addons: { include: { addon: true } },
          },
        }),
        this.prisma.tenantFeatureOverride.findMany({
          where: { tenantId },
          select: { featureKey: true, enabled: true, until: true },
        }),
        this.prisma.tenantLimitOverride.findMany({ where: { tenantId }, select: { key: true, value: true } }),
        this.prisma.outletFeatureToggle.findMany({
          where: { tenantId },
          select: { outletId: true, featureKey: true, enabled: true },
        }),
      ]);
      return { subscription, overrides, limitOverrides, toggles };
    });
  }

  /** Latest published version of every public plan. */
  publishedPlans(): Promise<PublishedPlanRow[]> {
    return this.sys(async () => {
      const rows = await this.prisma.plan.findMany({
        where: { publishedAt: { not: null }, isPublic: true },
        include: { features: true, limits: true },
        orderBy: [{ key: 'asc' }, { version: 'desc' }],
      });
      const seen = new Set<string>();
      const out: PublishedPlanRow[] = [];
      for (const r of rows) {
        if (seen.has(r.key)) continue;
        seen.add(r.key);
        out.push({
          key: r.key,
          version: r.version,
          name: r.name,
          priceMonthly: r.priceMonthly,
          priceYearly: r.priceYearly,
          features: r.features.map((f) => ({ featureKey: f.featureKey, mode: f.mode })),
          limits: r.limits.map((l) => ({ key: l.key, value: l.value })),
        });
      }
      return out;
    });
  }

  // ---- release flags ----------------------------------------------------------------------------------------------

  flags(): Promise<FlagRow[]> {
    return this.sys(() => this.prisma.featureFlag.findMany({ select: { key: true, stage: true, killed: true } }));
  }

  tenantFlags(tenantId: string): Promise<{ flagKey: string; enabled: boolean }[]> {
    return this.sys(() => this.prisma.tenantFlag.findMany({ where: { tenantId }, select: { flagKey: true, enabled: true } }));
  }

  async isBeta(tenantId: string): Promise<boolean> {
    const row = await this.sys(() => this.prisma.betaTenant.findFirst({ where: { tenantId }, select: { tenantId: true } }));
    return row !== null;
  }

  async tenantSlug(tenantId: string): Promise<string | null> {
    const row = await this.sys(() => this.prisma.tenant.findFirst({ where: { id: tenantId }, select: { slug: true } }));
    return row?.slug ?? null;
  }

  // ---- counts for limits ------------------------------------------------------------------------------------------

  countActiveUsers(tenantId: string): Promise<number> {
    return this.sys(() => this.prisma.user.count({ where: { tenantId, isActive: true, deletedAt: null } }));
  }

  countScreens(tenantId: string): Promise<number> {
    return this.sys(() =>
      this.prisma.device.count({ where: { tenantId, isActive: true, type: { in: [...SCREEN_DEVICE_TYPES] } } }),
    );
  }

  countActiveOutlets(tenantId: string): Promise<number> {
    return this.sys(() => this.prisma.outlet.count({ where: { tenantId, isActive: true } }));
  }

  // ---- usage meters -----------------------------------------------------------------------------------------------

  async usedFor(tenantId: string, key: string, period: string): Promise<number> {
    const row = await this.sys(() =>
      this.prisma.usageMeter.findFirst({ where: { tenantId, key, period }, select: { used: true } }),
    );
    return row?.used ?? 0;
  }

  async usageForPeriod(tenantId: string, period: string): Promise<Record<string, number>> {
    const rows = await this.sys(() =>
      this.prisma.usageMeter.findMany({ where: { tenantId, period }, select: { key: true, used: true } }),
    );
    return Object.fromEntries(rows.map((r) => [r.key, r.used]));
  }

  /** Atomic add (n may be negative to give back). Returns the new total. */
  async addUsage(tenantId: string, key: string, period: string, n: number): Promise<number> {
    const row = await this.sys(() =>
      this.prisma.usageMeter.upsert({
        where: { tenantId_key_period: { tenantId, key, period } },
        create: { tenantId, key, period, used: Math.max(0, n) },
        update: { used: { increment: n } },
        select: { used: true },
      }),
    );
    return row.used;
  }

  // ---- public routes: who does this outlet code / table QR belong to ----------------------------------------------

  async outletByCode(code: string): Promise<{ tenantId: string; outletId: string } | null> {
    const row = await this.sys(() =>
      this.prisma.outlet.findFirst({ where: { code, isActive: true }, select: { id: true, tenantId: true } }),
    );
    return row ? { tenantId: row.tenantId, outletId: row.id } : null;
  }

  async tableByQrToken(qrToken: string): Promise<{ tenantId: string; outletId: string } | null> {
    const row = await this.sys(() =>
      this.prisma.diningTable.findFirst({ where: { qrToken }, select: { outletId: true, tenantId: true } }),
    );
    return row ? { tenantId: row.tenantId, outletId: row.outletId } : null;
  }

  /** Oldest unpaid SaaS invoice due date (for the banner). */
  async oldestUnpaidDueAt(tenantId: string): Promise<Date | null> {
    const row = await this.sys(() =>
      this.prisma.saasInvoice.findFirst({
        where: { tenantId, status: { in: ['ISSUED', 'OVERDUE'] } },
        orderBy: { dueAt: 'asc' },
        select: { dueAt: true },
      }),
    );
    return row?.dueAt ?? null;
  }
}
