import { Prisma } from '@prisma/client';
import { DEFAULT_ADDONS, DEFAULT_PLANS, FEATURE_CATALOG } from '../saas/saas-catalog';
import { EntitlementService } from './entitlement.service';
import { EntitlementsRepository, PublishedPlanRow, SubscriptionRow } from './entitlements.repository';
import { LimitService } from './limit.service';

/** Test helpers for the entitlement specs: an in-memory EntitlementsRepository that mirrors the real filters. */

export interface FakeState {
  planKey: string;
  status: SubscriptionRow['status'];
  trialEndsAt: Date | null;
  cycle: 'MONTHLY' | 'YEARLY';
  addonKeys: { key: string; quantity: number }[];
  overrides: { featureKey: string; enabled: boolean; until: Date | null }[];
  limitOverrides: { key: string; value: number | null }[];
  toggles: { outletId: string; featureKey: string; enabled: boolean }[];
  noSubscription: boolean;
  users: number;
  screens: number;
  outlets: number;
  usage: Record<string, number>;
  flags: { key: string; stage: 'OFF' | 'INTERNAL' | 'BETA' | 'PERCENT_25' | 'ALL'; killed: boolean }[];
  tenantFlags: { flagKey: string; enabled: boolean }[];
  beta: boolean;
  slug: string;
  unpaidDueAt: Date | null;
  outletCodes: Record<string, { tenantId: string; outletId: string }>;
  qrTokens: Record<string, { tenantId: string; outletId: string }>;
}

export function freshState(over: Partial<FakeState> = {}): FakeState {
  return {
    planKey: 'growth',
    status: 'ACTIVE',
    trialEndsAt: null,
    cycle: 'MONTHLY',
    addonKeys: [],
    overrides: [],
    limitOverrides: [],
    toggles: [],
    noSubscription: false,
    users: 3,
    screens: 1,
    outlets: 1,
    usage: {},
    flags: [],
    tenantFlags: [],
    beta: false,
    slug: 'hop-house',
    unpaidDueAt: null,
    outletCodes: {},
    qrTokens: {},
    ...over,
  };
}

function planRow(key: string): PublishedPlanRow {
  const p = DEFAULT_PLANS.find((d) => d.key === key);
  if (!p) throw new Error(`no plan ${key}`);
  return {
    key: p.key,
    version: p.version,
    name: p.name,
    priceMonthly: p.priceMonthly === null ? null : new Prisma.Decimal(p.priceMonthly),
    priceYearly: p.priceYearly === null ? null : new Prisma.Decimal(p.priceYearly),
    features: p.features.map((f) => ({ featureKey: f.key, mode: f.mode })),
    limits: Object.entries(p.limits).map(([k, v]) => ({ key: k, value: v })),
  };
}

/** Counts how often each loader ran, so specs can assert the 60 s cache. */
export function makeFakeRepo(state: FakeState) {
  const calls = { loadTenant: 0, flags: 0, publishedPlans: 0, outletByCode: 0, tableByQrToken: 0 };
  const repo = {
    catalog: async () =>
      FEATURE_CATALOG.map((f) => ({ key: f.key, name: f.name, core: f.core, dependsOn: [...f.dependsOn], sortOrder: f.sortOrder })),
    loadTenant: async () => {
      calls.loadTenant++;
      if (state.noSubscription) return { subscription: null, overrides: [], limitOverrides: [], toggles: [] };
      const plan = planRow(state.planKey);
      const subscription = {
        id: 's1',
        tenantId: 't1',
        planId: `plan-${plan.key}`,
        cycle: state.cycle,
        status: state.status,
        trialEndsAt: state.trialEndsAt,
        currentPeriodStart: new Date('2026-12-01T00:00:00Z'),
        currentPeriodEnd: new Date('2026-12-31T00:00:00Z'),
        customPrice: null,
        plan: {
          id: `plan-${plan.key}`,
          key: plan.key,
          version: plan.version,
          name: plan.name,
          features: plan.features.map((f) => ({ planId: `plan-${plan.key}`, featureKey: f.featureKey, mode: f.mode })),
          limits: plan.limits.map((l) => ({ planId: `plan-${plan.key}`, key: l.key, value: l.value })),
        },
        addons: state.addonKeys.map((a) => {
          const def = DEFAULT_ADDONS.find((d) => d.key === a.key);
          if (!def) throw new Error(`no addon ${a.key}`);
          return { quantity: a.quantity, addon: { key: def.key, featureKeys: [...def.featureKeys], limitDeltas: def.limitDeltas } };
        }),
      } as unknown as SubscriptionRow;
      return {
        subscription,
        overrides: state.overrides.map((o) => ({ ...o })),
        limitOverrides: state.limitOverrides.map((o) => ({ ...o })),
        toggles: state.toggles.map((t) => ({ ...t })),
      };
    },
    publishedPlans: async () => {
      calls.publishedPlans++;
      return DEFAULT_PLANS.map((p) => planRow(p.key));
    },
    flags: async () => {
      calls.flags++;
      return state.flags.map((f) => ({ ...f }));
    },
    tenantFlags: async () => state.tenantFlags.map((f) => ({ ...f })),
    isBeta: async () => state.beta,
    tenantSlug: async () => state.slug,
    countActiveUsers: async () => state.users,
    countScreens: async () => state.screens,
    countActiveOutlets: async () => state.outlets,
    usedFor: async (_t: string, key: string) => state.usage[key] ?? 0,
    usageForPeriod: async () => ({ ...state.usage }),
    addUsage: async (_t: string, key: string, _period: string, n: number) => {
      state.usage[key] = Math.max(0, (state.usage[key] ?? 0) + n);
      return state.usage[key];
    },
    outletByCode: async (code: string) => {
      calls.outletByCode++;
      return state.outletCodes[code] ?? null;
    },
    tableByQrToken: async (token: string) => {
      calls.tableByQrToken++;
      return state.qrTokens[token] ?? null;
    },
    oldestUnpaidDueAt: async () => state.unpaidDueAt,
  };
  return { repo: repo as unknown as EntitlementsRepository, calls };
}

export function makeServices(over: Partial<FakeState> = {}, now = new Date('2026-12-08T10:00:00Z')) {
  const state = freshState(over);
  const { repo, calls } = makeFakeRepo(state);
  const entitlements = new EntitlementService(repo);
  let current = now;
  entitlements.clock = () => current;
  const limits = new LimitService(entitlements, repo);
  return {
    state,
    calls,
    repo,
    entitlements,
    limits,
    advance: (ms: number) => {
      current = new Date(current.getTime() + ms);
    },
  };
}
