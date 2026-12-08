import { Injectable } from '@nestjs/common';
import { SubscriptionStatus } from '@prisma/client';
import {
  AppMode,
  flagOn,
  modeFor,
  OutletDecision,
  outletAllowed,
  resolveEntitlements,
  trialStatus,
} from '../saas/saas-math';
import { EntitlementsRepository, PublishedPlanRow } from './entitlements.repository';

export const ENTITLEMENT_CACHE_MS = 60_000;

/** Everything the guard and `GET /entitlements` need about one tenant, resolved once and cached. */
export interface TenantEntitlements {
  tenantId: string;
  /** false = the tenant has no Subscription row; it is then treated as unlimited and NORMAL. */
  hasSubscription: boolean;
  /** Stored status; a TRIAL whose end date has passed already counts as READ_ONLY. */
  status: SubscriptionStatus | 'NONE';
  mode: AppMode;
  features: Record<string, boolean>;
  limits: Record<string, number | null>;
  /** plan feature rows: key -> INCLUDED | ADDON (core features are not listed unless the plan lists them). */
  planModes: Record<string, 'INCLUDED' | 'ADDON'>;
  /** features turned on by an add-on, and by a currently active override. */
  addonFeatures: string[];
  overrideOn: string[];
  /** outletId -> featureKey -> enabled (only explicit rows). */
  toggles: Record<string, Record<string, boolean>>;
  catalog: { key: string; name: string; core: boolean; dependsOn: string[]; sortOrder: number }[];
  plan: { key: string; name: string; version: number } | null;
  cycle: 'MONTHLY' | 'YEARLY' | null;
  trialEndsAt: Date | null;
  currentPeriodEnd: Date | null;
}

interface Cached<T> {
  at: number;
  value: Promise<T>;
}

const INTERNAL_ENV = 'PLATFORM_INTERNAL_TENANTS';

/**
 * Resolves what a tenant may use. `forTenant` is cached for 60 s in memory (one cache per process); anything that
 * changes entitlements (platform edits, outlet toggles, plan approvals) calls `invalidate`. Pure maths lives in
 * modules/saas/saas-math.ts.
 */
@Injectable()
export class EntitlementService {
  /** Replaced by specs to drive time. */
  clock: () => Date = () => new Date();

  private tenants = new Map<string, Cached<TenantEntitlements>>();
  private flagCache = new Map<string, Cached<Record<string, boolean>>>();
  private plansCache: Cached<PublishedPlanRow[]> | null = null;

  constructor(private repo: EntitlementsRepository) {}

  /** Resolved entitlements, cached 60 s per tenant. */
  forTenant(tenantId: string): Promise<TenantEntitlements> {
    return this.cached(this.tenants, tenantId, () => this.load(tenantId));
  }

  /** Forgets one tenant (or everything with no argument): entitlements, release flags and the plan list. */
  invalidate(tenantId?: string): void {
    if (tenantId === undefined) {
      this.tenants.clear();
      this.flagCache.clear();
      this.plansCache = null;
    } else {
      this.tenants.delete(tenantId);
      this.flagCache.delete(tenantId);
    }
  }

  async check(tenantId: string, outletId: string | null, featureKey: string): Promise<'ok' | 'NOT_IN_PLAN' | 'OFF_AT_OUTLET'> {
    const e = await this.forTenant(tenantId);
    const toggles = outletId ? (e.toggles[outletId] ?? {}) : {};
    const decision: OutletDecision = outletAllowed(e.features, toggles, featureKey);
    return decision;
  }

  /** The tenant's limit for a key: null = unlimited. A key the plan does not mention is 0. */
  async limit(tenantId: string, key: string): Promise<number | null> {
    const e = await this.forTenant(tenantId);
    if (!e.hasSubscription) return null;
    return key in e.limits ? e.limits[key] : 0;
  }

  /** Release flags for a tenant (PLAN 2.3 flagOn): killed beats override beats stage. Cached with the tenant. */
  flagsFor(tenantId: string): Promise<Record<string, boolean>> {
    return this.cached(this.flagCache, tenantId, async () => {
      const [flags, overrides, isBeta, slug] = await Promise.all([
        this.repo.flags(),
        this.repo.tenantFlags(tenantId),
        this.repo.isBeta(tenantId),
        this.repo.tenantSlug(tenantId),
      ]);
      const internal = (process.env[INTERNAL_ENV] ?? 'default')
        .split(',')
        .map((s) => s.trim())
        .filter((s) => s.length > 0);
      const isInternal = internal.includes(tenantId) || (slug !== null && internal.includes(slug));
      const byKey = new Map(overrides.map((o) => [o.flagKey, o.enabled] as const));
      const out: Record<string, boolean> = {};
      for (const f of flags) {
        out[f.key] = flagOn(f, { id: tenantId, isBeta, override: byKey.has(f.key) ? (byKey.get(f.key) as boolean) : null }, isInternal);
      }
      return out;
    });
  }

  /** Latest published public plans, cached 60 s (used for `upgradeTo` and the plan cards). */
  publishedPlans(): Promise<PublishedPlanRow[]> {
    const now = this.clock().getTime();
    if (this.plansCache && now - this.plansCache.at < ENTITLEMENT_CACHE_MS) return this.plansCache.value;
    const value = this.repo.publishedPlans();
    this.plansCache = { at: now, value };
    value.catch(() => {
      if (this.plansCache?.value === value) this.plansCache = null;
    });
    return value;
  }

  private cached<T>(map: Map<string, Cached<T>>, key: string, load: () => Promise<T>): Promise<T> {
    const now = this.clock().getTime();
    const hit = map.get(key);
    if (hit && now - hit.at < ENTITLEMENT_CACHE_MS) return hit.value;
    const value = load();
    map.set(key, { at: now, value });
    // A failed load must not stay cached.
    value.catch(() => {
      if (map.get(key)?.value === value) map.delete(key);
    });
    return value;
  }

  private async load(tenantId: string): Promise<TenantEntitlements> {
    const now = this.clock();
    const [catalog, rows] = await Promise.all([this.repo.catalog(), this.repo.loadTenant(tenantId)]);
    const toggles: Record<string, Record<string, boolean>> = {};
    for (const t of rows.toggles) (toggles[t.outletId] ??= {})[t.featureKey] = t.enabled;

    const sub = rows.subscription;
    const catalogRows = catalog.map((c) => ({ key: c.key, name: c.name, core: c.core, dependsOn: c.dependsOn, sortOrder: c.sortOrder }));
    if (!sub) {
      // No subscription row: never lock a tenant out because a row is missing. Everything on, no limits.
      const features = Object.fromEntries(catalog.map((c) => [c.key, true]));
      return {
        tenantId,
        hasSubscription: false,
        status: 'NONE',
        mode: 'NORMAL',
        features,
        limits: {},
        planModes: {},
        addonFeatures: [],
        overrideOn: [],
        toggles,
        catalog: catalogRows,
        plan: null,
        cycle: null,
        trialEndsAt: null,
        currentPeriodEnd: null,
      };
    }

    const addons = sub.addons.map((sa) => ({
      featureKeys: sa.addon.featureKeys,
      limitDeltas: (sa.addon.limitDeltas ?? null) as Record<string, number> | null,
      quantity: sa.quantity,
    }));
    const resolved = resolveEntitlements({
      plan: {
        features: sub.plan.features.map((f) => ({ key: f.featureKey, mode: f.mode })),
        limits: sub.plan.limits.map((l) => ({ key: l.key, value: l.value })),
      },
      addons,
      overrides: rows.overrides,
      limitOverrides: rows.limitOverrides,
      catalog: catalog.map((c) => ({ key: c.key, core: c.core, dependsOn: c.dependsOn })),
      now,
    });

    let status: SubscriptionStatus = sub.status;
    if (status === 'TRIAL' && trialStatus(sub.trialEndsAt, now) === 'READ_ONLY') status = 'READ_ONLY';

    const activeOverrides = rows.overrides.filter((o) => o.enabled && (o.until === null || o.until.getTime() > now.getTime()));
    return {
      tenantId,
      hasSubscription: true,
      status,
      mode: modeFor(status),
      features: resolved.features,
      limits: resolved.limits,
      planModes: Object.fromEntries(sub.plan.features.map((f) => [f.featureKey, f.mode])),
      addonFeatures: [...new Set(addons.flatMap((a) => a.featureKeys))],
      overrideOn: activeOverrides.map((o) => o.featureKey),
      toggles,
      catalog: catalogRows,
      plan: { key: sub.plan.key, name: sub.plan.name, version: sub.plan.version },
      cycle: sub.cycle,
      trialEndsAt: sub.trialEndsAt,
      currentPeriodEnd: sub.currentPeriodEnd,
    };
  }
}
