import { AppMode } from '../saas/saas-math';
import { TenantEntitlements } from './entitlement.service';
import { PublishedPlanRow } from './entitlements.repository';

export type InPlan = 'INCLUDED' | 'ADDON' | 'NONE';

export interface FeatureView {
  allowed: boolean;
  reason: null | 'NOT_IN_PLAN' | 'OFF_AT_OUTLET';
  inPlan: InPlan;
  upgradeTo: 'growth' | 'pro' | 'enterprise' | null;
}

export interface BannerView {
  kind: 'PAST_DUE' | 'GRACE' | 'READ_ONLY' | 'SUSPENDED';
  text: string;
  dueAt: string | null;
}

export interface EntitlementsView {
  status: string;
  mode: AppMode;
  banner: BannerView | null;
  features: Record<string, FeatureView>;
  limits: Record<string, { limit: number | null; used: number }>;
  flags: Record<string, boolean>;
}

const PLAN_ORDER = ['starter', 'growth', 'pro', 'enterprise'];
const UPGRADE_TARGETS = new Set(['growth', 'pro', 'enterprise']);

/** The cheapest plan that includes the feature (INCLUDED, not add-on) and sits above what the tenant has. */
export function upgradeTarget(featureKey: string, plans: PublishedPlanRow[]): 'growth' | 'pro' | 'enterprise' | null {
  const ranked = [...plans].sort((a, b) => {
    const ia = PLAN_ORDER.indexOf(a.key);
    const ib = PLAN_ORDER.indexOf(b.key);
    return (ia === -1 ? 99 : ia) - (ib === -1 ? 99 : ib);
  });
  for (const p of ranked) {
    if (!UPGRADE_TARGETS.has(p.key)) continue;
    if (p.features.some((f) => f.featureKey === featureKey && f.mode === 'INCLUDED')) {
      return p.key as 'growth' | 'pro' | 'enterprise';
    }
  }
  return null;
}

/** How the feature relates to the tenant's plan: included, offered as an add-on, or not offered at all. */
export function inPlanOf(e: TenantEntitlements, key: string): InPlan {
  const def = e.catalog.find((c) => c.key === key);
  if (def?.core) return 'INCLUDED';
  const mode = e.planModes[key];
  if (mode === 'INCLUDED') return 'INCLUDED';
  if (mode === 'ADDON' || e.addonFeatures.includes(key)) return 'ADDON';
  return 'NONE';
}

export function featureViews(e: TenantEntitlements, outletId: string | null, plans: PublishedPlanRow[]): Record<string, FeatureView> {
  const toggles = outletId ? (e.toggles[outletId] ?? {}) : {};
  const out: Record<string, FeatureView> = {};
  for (const c of e.catalog) {
    const inPlanAllowed = e.features[c.key] === true;
    const off = inPlanAllowed && toggles[c.key] === false;
    const reason = !inPlanAllowed ? 'NOT_IN_PLAN' : off ? 'OFF_AT_OUTLET' : null;
    out[c.key] = {
      allowed: reason === null,
      reason,
      inPlan: inPlanOf(e, c.key),
      upgradeTo: reason === 'NOT_IN_PLAN' ? upgradeTarget(c.key, plans) : null,
    };
  }
  return out;
}

const BANNER_TEXT: Record<BannerView['kind'], string> = {
  PAST_DUE: 'Your subscription payment is overdue. Please pay the invoice to avoid interruption.',
  GRACE: 'Your subscription is in its grace period. Pay now to keep full access.',
  READ_ONLY: 'Your subscription is overdue, so the app is read-only. Open orders can still be settled and the day closed.',
  SUSPENDED: 'Your subscription is suspended. Only the Subscription page and data export are available.',
};

export function bannerFor(e: TenantEntitlements, dueAt: Date | null): BannerView | null {
  const kind = e.status === 'PAST_DUE' || e.status === 'GRACE' || e.status === 'READ_ONLY' || e.status === 'SUSPENDED'
    ? e.status
    : e.status === 'CANCELLED'
      ? 'SUSPENDED'
      : null;
  if (!kind) return null;
  return { kind, text: BANNER_TEXT[kind], dueAt: dueAt ? dueAt.toISOString() : null };
}
