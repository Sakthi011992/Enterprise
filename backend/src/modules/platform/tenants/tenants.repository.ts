import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

export type Tx = Prisma.TransactionClient;

const SUB_INCLUDE = { plan: true, addons: { include: { addon: true } } } satisfies Prisma.SubscriptionInclude;
export type SubscriptionRow = Prisma.SubscriptionGetPayload<{ include: typeof SUB_INCLUDE }>;

const OPEN_TICKET = ['OPEN', 'IN_PROGRESS', 'WAITING_CUSTOMER'] as const;

export interface BootstrapData {
  tenant: { name: string; slug: string };
  outlet: { name: string; code: string; timezone: string; stateCode: string };
  personas: {
    key: string;
    name: string;
    homeRoute: string;
    loginMethod: 'PASSWORD' | 'PIN';
    isSystem: boolean;
    permissions: { permissionKey: string; level: string; limitValue: string | null }[];
  }[];
  adminPersonaKey: string;
  admin: { username: string; email: string | null; displayName: string; phone: string | null };
  profile: { city: string; stateCode: string; gstin: string | null; billingEmail: string | null; billingPhone: string | null };
}

/** Data access for the platform's tenant administration: listing, detail, subscription, overrides, flags, bootstrap. */
@Injectable()
export class TenantsRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 30_000 });
  }

  // ---- reads ---------------------------------------------------------------------------------

  listTenants(q?: string) {
    const where: Prisma.TenantWhereInput = q
      ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { slug: { contains: q, mode: 'insensitive' } }] }
      : {};
    return this.prisma.tenant.findMany({ where, orderBy: { name: 'asc' } });
  }

  findTenant(id: string) {
    return this.prisma.tenant.findUnique({ where: { id } });
  }

  setTenantActive(id: string, isActive: boolean) {
    return this.prisma.tenant.update({ where: { id }, data: { isActive } });
  }

  async subscriptions(): Promise<SubscriptionRow[]> {
    return this.prisma.subscription.findMany({ include: SUB_INCLUDE });
  }

  subscriptionFor(tenantId: string): Promise<SubscriptionRow | null> {
    return this.prisma.subscription.findUnique({ where: { tenantId }, include: SUB_INCLUDE });
  }

  profiles() {
    return this.prisma.tenantProfile.findMany();
  }

  profileFor(tenantId: string) {
    return this.prisma.tenantProfile.findUnique({ where: { tenantId } });
  }

  async activeOutletCounts(): Promise<Map<string, number>> {
    const rows = await this.prisma.outlet.groupBy({ by: ['tenantId'], where: { isActive: true }, _count: { _all: true } });
    return new Map(rows.map((r) => [r.tenantId, r._count._all]));
  }

  async lastActive(): Promise<Map<string, Date>> {
    const rows = await this.prisma.device.groupBy({ by: ['tenantId'], _max: { lastSeenAt: true } });
    const out = new Map<string, Date>();
    for (const r of rows) if (r._max.lastSeenAt) out.set(r.tenantId, r._max.lastSeenAt);
    return out;
  }

  async errorCountsSince(since: Date): Promise<Map<string, number>> {
    const rows = await this.prisma.diagEvent.groupBy({
      by: ['tenantId'],
      where: { severity: 'ERROR', lastSeenAt: { gte: since } },
      _sum: { count: true },
    });
    return new Map(rows.map((r) => [r.tenantId, r._sum.count ?? 0]));
  }

  async openP1Tenants(): Promise<Set<string>> {
    const rows = await this.prisma.supportTicket.findMany({
      where: { priority: 'P1', status: { in: [...OPEN_TICKET] } },
      select: { tenantId: true },
    });
    return new Set(rows.map((r) => r.tenantId));
  }

  consentFor(tenantId: string) {
    return this.prisma.diagnosticsConsent.findUnique({ where: { tenantId } });
  }

  featureOverrides(tenantId: string) {
    return this.prisma.tenantFeatureOverride.findMany({ where: { tenantId }, orderBy: { featureKey: 'asc' } });
  }

  limitOverrides(tenantId: string) {
    return this.prisma.tenantLimitOverride.findMany({ where: { tenantId }, orderBy: { key: 'asc' } });
  }

  tenantFlags(tenantId: string) {
    return this.prisma.tenantFlag.findMany({ where: { tenantId }, orderBy: { flagKey: 'asc' } });
  }

  async isBeta(tenantId: string): Promise<boolean> {
    return (await this.prisma.betaTenant.findUnique({ where: { tenantId } })) !== null;
  }

  recentInvoices(tenantId: string, take: number) {
    return this.prisma.saasInvoice.findMany({ where: { tenantId }, orderBy: { issuedAt: 'desc' }, take });
  }

  usage(tenantId: string, period: string) {
    return this.prisma.usageMeter.findMany({ where: { tenantId, period } });
  }

  allFeatureKeys() {
    return this.prisma.feature.findMany({ select: { key: true } });
  }

  allFlagKeys() {
    return this.prisma.featureFlag.findMany({ select: { key: true } });
  }

  findPlanByKeyLatestPublished(key: string) {
    return this.prisma.plan.findFirst({ where: { key, publishedAt: { not: null } }, orderBy: { version: 'desc' } });
  }

  planLimits(planId: string) {
    return this.prisma.planLimit.findMany({ where: { planId } });
  }

  findPlanById(id: string) {
    return this.prisma.plan.findUnique({ where: { id } });
  }

  findAddonByKey(key: string) {
    return this.prisma.addon.findUnique({ where: { key } });
  }

  findCouponByCode(code: string) {
    return this.prisma.coupon.findUnique({ where: { code } });
  }

  findCouponById(id: string) {
    return this.prisma.coupon.findUnique({ where: { id } });
  }

  slugExists(slug: string) {
    return this.prisma.tenant.findUnique({ where: { slug } }).then((r) => r !== null);
  }

  usernameExists(username: string) {
    return this.prisma.user.findFirst({ where: { username } }).then((r) => r !== null);
  }

  emailExists(email: string) {
    return this.prisma.user.findFirst({ where: { email } }).then((r) => r !== null);
  }

  // ---- writes --------------------------------------------------------------------------------

  /** Tenant, outlet, personas with permissions, admin user (no password) and its outlet assignment, profile, consent. */
  async createTenantBundle(tx: Tx, data: BootstrapData, adminRoleId: string): Promise<{ tenantId: string; outletId: string; adminUserId: string }> {
    const tenant = await tx.tenant.create({ data: { name: data.tenant.name, slug: data.tenant.slug } });
    const tenantId = tenant.id;
    const outlet = await tx.outlet.create({
      data: { tenantId, name: data.outlet.name, code: data.outlet.code, timezone: data.outlet.timezone, stateCode: data.outlet.stateCode },
    });
    const personaIds = new Map<string, string>();
    for (const p of data.personas) {
      const row = await tx.persona.create({
        data: { tenantId, key: p.key, name: p.name, homeRoute: p.homeRoute, loginMethod: p.loginMethod, isSystem: p.isSystem },
      });
      personaIds.set(p.key, row.id);
      if (p.permissions.length > 0) {
        await tx.personaPermission.createMany({
          data: p.permissions.map((g) => ({
            personaId: row.id,
            permissionKey: g.permissionKey,
            level: g.level as Prisma.PersonaPermissionUncheckedCreateInput['level'],
            limitValue: g.limitValue === null ? null : new Prisma.Decimal(g.limitValue),
          })),
        });
      }
    }
    const adminPersonaId = personaIds.get(data.adminPersonaKey);
    if (!adminPersonaId) throw new Error(`Persona "${data.adminPersonaKey}" missing from the bootstrap data`);
    const admin = await tx.user.create({
      data: {
        tenantId,
        username: data.admin.username,
        email: data.admin.email,
        displayName: data.admin.displayName,
        phone: data.admin.phone,
        passwordHash: null,
        roleId: adminRoleId,
        isActive: true,
      },
    });
    await tx.userOutlet.create({ data: { userId: admin.id, outletId: outlet.id, personaId: adminPersonaId, isDefault: true } });
    await tx.tenantProfile.create({ data: { tenantId, ...data.profile } });
    await tx.diagnosticsConsent.create({ data: { tenantId, level: 'ERRORS_ONLY' } });
    return { tenantId, outletId: outlet.id, adminUserId: admin.id };
  }

  async adminRoleId(tx: Tx): Promise<string> {
    const role = await tx.role.upsert({ where: { name: 'ADMIN' }, update: {}, create: { name: 'ADMIN', description: 'Full system access' } });
    return role.id;
  }

  /** Same shape the password-reset flow stores: sha256 of the raw token. The caller builds the link. */
  createResetToken(tx: Tx, userId: string, tokenHash: string, expiresAt: Date) {
    return tx.passwordResetToken.create({ data: { userId, tokenHash, expiresAt } });
  }

  createSubscription(tx: Tx, data: Prisma.SubscriptionUncheckedCreateInput) {
    return tx.subscription.create({ data });
  }

  updateSubscription(tx: Tx, id: string, data: Prisma.SubscriptionUncheckedUpdateInput) {
    return tx.subscription.update({ where: { id }, data });
  }

  /** Replaces the subscription's add-ons with exactly `rows`. */
  async replaceAddons(tx: Tx, subscriptionId: string, rows: { addonId: string; quantity: number }[]) {
    await tx.subscriptionAddon.deleteMany({ where: { subscriptionId } });
    if (rows.length > 0) await tx.subscriptionAddon.createMany({ data: rows.map((r) => ({ subscriptionId, addonId: r.addonId, quantity: r.quantity })) });
  }

  async replaceOverrides(
    tx: Tx,
    tenantId: string,
    features: { featureKey: string; enabled: boolean; until: Date | null; reason: string | null; setById: string | null }[],
    limits: { key: string; value: number | null; reason: string | null }[],
  ) {
    await tx.tenantFeatureOverride.deleteMany({ where: { tenantId } });
    if (features.length > 0) await tx.tenantFeatureOverride.createMany({ data: features.map((f) => ({ tenantId, ...f })) });
    await tx.tenantLimitOverride.deleteMany({ where: { tenantId } });
    if (limits.length > 0) await tx.tenantLimitOverride.createMany({ data: limits.map((l) => ({ tenantId, ...l })) });
  }

  async setTenantFlags(
    tx: Tx,
    tenantId: string,
    flags: { flagKey: string; enabled: boolean | null; setById: string | null }[],
    beta: boolean | undefined,
  ) {
    for (const f of flags) {
      if (f.enabled === null) {
        await tx.tenantFlag.deleteMany({ where: { tenantId, flagKey: f.flagKey } });
      } else {
        await tx.tenantFlag.upsert({
          where: { tenantId_flagKey: { tenantId, flagKey: f.flagKey } },
          update: { enabled: f.enabled, setById: f.setById },
          create: { tenantId, flagKey: f.flagKey, enabled: f.enabled, setById: f.setById },
        });
      }
    }
    if (beta === true) await tx.betaTenant.upsert({ where: { tenantId }, update: {}, create: { tenantId } });
    if (beta === false) await tx.betaTenant.deleteMany({ where: { tenantId } });
  }

  /** A tenant-wide notice for everyone who holds `subscription.view` (notifications repository convention). */
  createNotification(data: { tenantId: string; type: string; title: string; body?: string | null; data?: Record<string, unknown>; permissionKey?: string | null }) {
    return this.prisma.notification.create({
      data: {
        tenantId: data.tenantId,
        outletId: null,
        userId: null,
        permissionKey: data.permissionKey === undefined ? 'subscription.view' : data.permissionKey,
        type: data.type,
        title: data.title,
        body: data.body ?? null,
        data: data.data ? (data.data as Prisma.InputJsonValue) : undefined,
      },
    });
  }

  // ---- plan requests -------------------------------------------------------------------------

  listPlanRequests(status?: string) {
    return this.prisma.planChangeRequest.findMany({
      where: status ? { status: status as Prisma.PlanChangeRequestWhereInput['status'] } : {},
      orderBy: { createdAt: 'desc' },
    });
  }

  findPlanRequest(id: string) {
    return this.prisma.planChangeRequest.findUnique({ where: { id } });
  }

  /** Decides a request only while it is still PENDING; returns 1 when this call claimed it. */
  async decidePlanRequest(id: string, data: { status: 'APPROVED' | 'REJECTED'; decidedById: string; decisionNote: string | null; decidedAt: Date }): Promise<number> {
    const r = await this.prisma.planChangeRequest.updateMany({ where: { id, status: 'PENDING' }, data });
    return r.count;
  }

  async reopenPlanRequest(id: string): Promise<void> {
    await this.prisma.planChangeRequest.update({ where: { id }, data: { status: 'PENDING', decidedById: null, decisionNote: null, decidedAt: null } });
  }

  tenantNames(ids: string[]) {
    return this.prisma.tenant.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
  }
}
