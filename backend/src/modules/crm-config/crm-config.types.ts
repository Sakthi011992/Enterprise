/** Per-tenant CRM and loyalty configuration (docs/phase-6/PLAN.md 2.2). One row per tenant. */

export interface LoyaltyTier {
  key: string;
  name: string;
  minLifetimeSpend: number;
  multiplier: number;
}

export interface CrmConfigValue {
  loyalty: {
    enabled: boolean;
    /** Points per 100 rupees of eligible spend (0 to 100). */
    earnPointsPer100: number;
    earnOnLiquor: boolean;
    /** Rupees per point (0.01 to 10). */
    pointValue: number;
    minRedeemPoints: number;
    /** Share of the bill's amount due that points may pay (1 to 100). */
    maxRedeemPercent: number;
    /** Ascending by minLifetimeSpend; the first tier starts at 0; keys unique. */
    tiers: LoyaltyTier[];
  };
  segments: { lapsedDays: number };
}

export const DEFAULT_CRM_CONFIG: CrmConfigValue = {
  loyalty: {
    enabled: true,
    earnPointsPer100: 2,
    earnOnLiquor: false,
    pointValue: 0.25,
    minRedeemPoints: 20,
    maxRedeemPercent: 50,
    tiers: [
      { key: 'MEMBER', name: 'Member', minLifetimeSpend: 0, multiplier: 1 },
      { key: 'SILVER', name: 'Silver', minLifetimeSpend: 50000, multiplier: 1.25 },
      { key: 'GOLD', name: 'Gold', minLifetimeSpend: 150000, multiplier: 1.5 },
    ],
  },
  segments: { lapsedDays: 60 },
};

/** Merges a stored JSON blob over the defaults, so missing keys (older rows) get default values. */
export function crmWithDefaults(raw: unknown): CrmConfigValue {
  const obj = (v: unknown) => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, any>) : {});
  const r = obj(raw);
  const d = DEFAULT_CRM_CONFIG;
  const loyalty = obj(r.loyalty);
  const tiers =
    Array.isArray(loyalty.tiers) && loyalty.tiers.length > 0
      ? (loyalty.tiers as LoyaltyTier[]).map((t) => ({ ...t }))
      : d.loyalty.tiers.map((t) => ({ ...t }));
  return {
    loyalty: { ...d.loyalty, ...loyalty, tiers } as CrmConfigValue['loyalty'],
    segments: { ...d.segments, ...obj(r.segments) } as CrmConfigValue['segments'],
  };
}
