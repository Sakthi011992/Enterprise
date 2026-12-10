// Feature catalog, default plans (version 1) and add-ons (docs/phase-11/PLAN.md 2.2).
// The Phase 11 migration (20261226100000_saas_monitoring_ai) inserts the same data; keep both in sync.
// prisma/seed.ts upserts from this file.

export type FeatureStatusName = 'BETA' | 'GA' | 'DEPRECATED';

export interface FeatureDef {
  key: string;
  name: string;
  module: string;
  description: string | null;
  dependsOn: string[];
  core: boolean;
  status: FeatureStatusName;
  sortOrder: number;
}

export const FEATURE_CATALOG: readonly FeatureDef[] = [
  { key: 'pos', name: 'POS, tables, bar tabs, happy hours', module: 'Sales', description: null, dependsOn: [], core: true, status: 'GA', sortOrder: 1 },
  { key: 'kds', name: 'Kitchen & bar display', module: 'Sales', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 2 },
  { key: 'qr_ordering', name: 'QR ordering & guest requests', module: 'Guests', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 3 },
  { key: 'inventory', name: 'Inventory & liquor variance', module: 'Stock', description: 'Includes recipes, counts and wastage', dependsOn: [], core: false, status: 'GA', sortOrder: 4 },
  { key: 'procurement', name: 'Vendors, POs, GRNs', module: 'Stock', description: null, dependsOn: ['inventory'], core: false, status: 'GA', sortOrder: 5 },
  { key: 'queue', name: 'Walk-in queue + WhatsApp', module: 'Guests', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 6 },
  { key: 'online_ordering', name: 'Own online ordering page', module: 'Online', description: null, dependsOn: ['qr_ordering'], core: false, status: 'GA', sortOrder: 7 },
  { key: 'aggregators', name: 'Swiggy / Zomato', module: 'Online', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 8 },
  { key: 'signage', name: 'Digital signage + Display Control', module: 'Displays', description: 'Future phase; flag only', dependsOn: [], core: false, status: 'BETA', sortOrder: 9 },
  { key: 'campaigns', name: 'Brand campaigns', module: 'Displays', description: 'Future phase; flag only', dependsOn: [], core: false, status: 'BETA', sortOrder: 10 },
  { key: 'crm', name: 'CRM & loyalty', module: 'Guests', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 11 },
  { key: 'reservations', name: 'Reservations & events', module: 'Guests', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 12 },
  { key: 'accounting', name: 'Accounting', module: 'Finance', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 13 },
  { key: 'hr', name: 'Staff & HR', module: 'People', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 14 },
  { key: 'multi_outlet', name: 'Head office, central kitchen, franchise, outlet prices', module: 'Outlets', description: null, dependsOn: ['inventory'], core: false, status: 'GA', sortOrder: 15 },
  { key: 'ai_assistant', name: 'AI Assistant & insights', module: 'AI', description: null, dependsOn: [], core: false, status: 'GA', sortOrder: 16 },
];

export type PlanKey = 'starter' | 'growth' | 'pro' | 'enterprise';
export type PlanFeatureModeName = 'INCLUDED' | 'ADDON';

export const LIMIT_KEYS = ['users', 'screens', 'outlets', 'whatsapp_messages', 'ai_credits', 'storage_gb'] as const;
export type LimitKey = (typeof LIMIT_KEYS)[number];

export interface PlanDef {
  key: PlanKey;
  version: number;
  name: string;
  /** null = custom price. */
  priceMonthly: string | null;
  priceYearly: string | null;
  features: { key: string; mode: PlanFeatureModeName }[];
  /** null = unlimited. */
  limits: Record<LimitKey, number | null>;
}

const inc = (...keys: string[]) => keys.map((key) => ({ key, mode: 'INCLUDED' as const }));
const addon = (...keys: string[]) => keys.map((key) => ({ key, mode: 'ADDON' as const }));

const STARTER_FEATURES = ['pos', 'kds', 'qr_ordering'];
const GROWTH_FEATURES = [...STARTER_FEATURES, 'inventory', 'procurement', 'queue', 'online_ordering'];
const PRO_FEATURES = [...GROWTH_FEATURES, 'signage', 'crm', 'reservations', 'accounting', 'hr', 'multi_outlet', 'ai_assistant'];

export const DEFAULT_PLANS: readonly PlanDef[] = [
  {
    key: 'starter',
    version: 1,
    name: 'Starter',
    priceMonthly: '1499.00',
    priceYearly: '14990.00',
    features: inc(...STARTER_FEATURES),
    limits: { users: 5, screens: 2, outlets: 1, whatsapp_messages: 0, ai_credits: 0, storage_gb: 2 },
  },
  {
    key: 'growth',
    version: 1,
    name: 'Growth',
    priceMonthly: '2999.00',
    priceYearly: '29990.00',
    features: [...inc(...GROWTH_FEATURES), ...addon('aggregators', 'signage', 'ai_assistant')],
    limits: { users: 15, screens: 5, outlets: 1, whatsapp_messages: 5000, ai_credits: 0, storage_gb: 10 },
  },
  {
    key: 'pro',
    version: 1,
    name: 'Pro',
    priceMonthly: '5999.00',
    priceYearly: '59990.00',
    features: [...inc(...PRO_FEATURES), ...addon('aggregators', 'campaigns')],
    limits: { users: 50, screens: 20, outlets: 3, whatsapp_messages: 20000, ai_credits: 500, storage_gb: 50 },
  },
  {
    key: 'enterprise',
    version: 1,
    name: 'Enterprise',
    priceMonthly: null,
    priceYearly: null,
    features: inc(...FEATURE_CATALOG.map((f) => f.key)),
    limits: { users: null, screens: null, outlets: null, whatsapp_messages: null, ai_credits: null, storage_gb: null },
  },
];

export interface AddonDef {
  key: string;
  name: string;
  featureKeys: string[];
  limitDeltas: Record<string, number> | null;
  priceMonthly: string;
  priceYearly: string;
  stackable: boolean;
}

export const DEFAULT_ADDONS: readonly AddonDef[] = [
  { key: 'signage', name: 'Digital signage', featureKeys: ['signage'], limitDeltas: null, priceMonthly: '499.00', priceYearly: '4990.00', stackable: false },
  { key: 'ai_assistant', name: 'AI Assistant', featureKeys: ['ai_assistant'], limitDeltas: { ai_credits: 500 }, priceMonthly: '799.00', priceYearly: '7990.00', stackable: false },
  { key: 'whatsapp_pack', name: 'WhatsApp pack (+5,000 messages)', featureKeys: [], limitDeltas: { whatsapp_messages: 5000 }, priceMonthly: '999.00', priceYearly: '9990.00', stackable: true },
  { key: 'screen_pack', name: 'Screen pack (+5 screens)', featureKeys: [], limitDeltas: { screens: 5 }, priceMonthly: '499.00', priceYearly: '4990.00', stackable: true },
  { key: 'aggregators', name: 'Aggregators (Swiggy / Zomato)', featureKeys: ['aggregators'], limitDeltas: null, priceMonthly: '999.00', priceYearly: '9990.00', stackable: false },
  { key: 'campaigns', name: 'Brand campaigns', featureKeys: ['campaigns'], limitDeltas: null, priceMonthly: '1499.00', priceYearly: '14990.00', stackable: false },
];
