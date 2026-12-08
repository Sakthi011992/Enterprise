import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';
import { Tx } from '../tenants/tenants.repository';

const PLAN_INCLUDE = { features: true, limits: true } satisfies Prisma.PlanInclude;
export type PlanRow = Prisma.PlanGetPayload<{ include: typeof PLAN_INCLUDE }>;

export interface PlanDraftData {
  name: string;
  priceMonthly: number | null;
  priceYearly: number | null;
  notes: string | null;
  features: { key: string; mode: 'INCLUDED' | 'ADDON' }[];
  limits: { key: string; value: number | null }[];
}

/** Data access for the feature catalog, plan versions, add-ons and coupons. */
@Injectable()
export class CatalogRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 30_000 });
  }

  features() {
    return this.prisma.feature.findMany({ orderBy: [{ sortOrder: 'asc' }, { key: 'asc' }] });
  }

  /** Every version of every plan, newest version first within a key. */
  allPlans(): Promise<PlanRow[]> {
    return this.prisma.plan.findMany({ include: PLAN_INCLUDE, orderBy: [{ key: 'asc' }, { version: 'desc' }] });
  }

  plansByKey(key: string): Promise<PlanRow[]> {
    return this.prisma.plan.findMany({ where: { key }, include: PLAN_INCLUDE, orderBy: { version: 'desc' } });
  }

  addons() {
    return this.prisma.addon.findMany({ orderBy: { key: 'asc' } });
  }

  async subscriberCounts(): Promise<Map<string, number>> {
    const rows = await this.prisma.subscription.groupBy({ by: ['planId'], where: { status: { not: 'CANCELLED' } }, _count: { _all: true } });
    return new Map(rows.map((r) => [r.planId, r._count._all]));
  }

  async createDraft(tx: Tx, key: string, version: number, data: PlanDraftData): Promise<string> {
    const plan = await tx.plan.create({
      data: { key, version, name: data.name, priceMonthly: data.priceMonthly, priceYearly: data.priceYearly, notes: data.notes, isPublic: true, publishedAt: null },
    });
    await this.writeChildren(tx, plan.id, data);
    return plan.id;
  }

  async updateDraft(tx: Tx, id: string, data: PlanDraftData): Promise<void> {
    await tx.plan.update({ where: { id }, data: { name: data.name, priceMonthly: data.priceMonthly, priceYearly: data.priceYearly, notes: data.notes } });
    await tx.planFeature.deleteMany({ where: { planId: id } });
    await tx.planLimit.deleteMany({ where: { planId: id } });
    await this.writeChildren(tx, id, data);
  }

  private async writeChildren(tx: Tx, planId: string, data: PlanDraftData): Promise<void> {
    if (data.features.length > 0) await tx.planFeature.createMany({ data: data.features.map((f) => ({ planId, featureKey: f.key, mode: f.mode })) });
    if (data.limits.length > 0) await tx.planLimit.createMany({ data: data.limits.map((l) => ({ planId, key: l.key, value: l.value })) });
  }

  publish(tx: Tx, id: string, userId: string, now: Date) {
    return tx.plan.update({ where: { id }, data: { publishedAt: now, publishedById: userId } });
  }

  /** Live subscriptions on the key's plans other than `exceptPlanId`, with the key of their pending plan. */
  async subscriptionsOnOtherVersions(tx: Tx, key: string, exceptPlanId: string) {
    const subs = await tx.subscription.findMany({
      where: { plan: { key }, planId: { not: exceptPlanId }, status: { not: 'CANCELLED' } },
      select: { id: true, tenantId: true, pendingPlanId: true, currentPeriodEnd: true },
    });
    const pendingIds = [...new Set(subs.map((s) => s.pendingPlanId).filter((x): x is string => !!x))];
    const pending = pendingIds.length > 0 ? await tx.plan.findMany({ where: { id: { in: pendingIds } }, select: { id: true, key: true } }) : [];
    const keyById = new Map(pending.map((p) => [p.id, p.key]));
    return subs.map((s) => ({ ...s, pendingKey: s.pendingPlanId ? (keyById.get(s.pendingPlanId) ?? null) : null }));
  }

  async setPendingPlan(tx: Tx, subscriptionId: string, planId: string): Promise<void> {
    await tx.subscription.update({ where: { id: subscriptionId }, data: { pendingPlanId: planId } });
  }

  findAddon(key: string) {
    return this.prisma.addon.findUnique({ where: { key } });
  }

  upsertAddon(key: string, data: { name: string; featureKeys: string[]; limitDeltas: Record<string, number> | null; priceMonthly: number; priceYearly: number; stackable: boolean; isActive: boolean }) {
    const limitDeltas = data.limitDeltas === null ? Prisma.DbNull : (data.limitDeltas as Prisma.InputJsonValue);
    return this.prisma.addon.upsert({
      where: { key },
      update: { ...data, limitDeltas },
      create: { key, ...data, limitDeltas },
    });
  }

  coupons() {
    return this.prisma.coupon.findMany({ orderBy: { code: 'asc' } });
  }

  findCoupon(code: string) {
    return this.prisma.coupon.findUnique({ where: { code } });
  }

  createCoupon(data: { code: string; percentOff: number | null; amountOff: number | null; cycles: number; validUntil: Date | null; isActive: boolean }) {
    return this.prisma.coupon.create({ data });
  }
}
