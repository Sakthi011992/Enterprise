/**
 * Route map for the entitlement guard (PLAN 2.5). Paths are written WITHOUT the global prefix (`/api/v1`), without a
 * leading slash, and may contain `:param` segments (a `:param` segment in a prefix matches any one segment).
 *
 * Every `@Controller('...')` path (and, for controllers with an empty path, every method route) under
 * `src/modules/**` must be covered by FEATURE_ROUTES, CORE_ROUTES or SKIP_ROUTES (feature-routes.spec.ts reads the
 * controllers with fs). A request is matched against the three lists together and the LONGEST matching prefix wins, so
 * a specific feature entry (`tables/qr-sheet`) beats a broader core entry (`tables`). The same prefix must not appear
 * in two lists.
 */
export interface RouteEntry {
  prefix: string;
  feature: string;
}

/** Routes that belong to a non-core feature. */
export const FEATURE_ROUTES: readonly RouteEntry[] = [
  { prefix: 'kds', feature: 'kds' },

  // qr_ordering: guest QR ordering and the staff side of guest requests.
  { prefix: 'guest', feature: 'qr_ordering' },
  { prefix: 'guest-requests', feature: 'qr_ordering' },
  { prefix: 'service-requests', feature: 'qr_ordering' },
  { prefix: 'settings/guest', feature: 'qr_ordering' },
  { prefix: 'tables/qr-sheet', feature: 'qr_ordering' },
  { prefix: 'tables/:id/guest-pin', feature: 'qr_ordering' },
  { prefix: 'tables/:id/qr', feature: 'qr_ordering' },

  // inventory (incl. recipes, counts, wastage)
  { prefix: 'stock', feature: 'inventory' },
  { prefix: 'inventory', feature: 'inventory' },
  { prefix: 'products/:id/recipes', feature: 'inventory' },

  // procurement
  { prefix: 'purchase-orders', feature: 'procurement' },
  { prefix: 'vendors', feature: 'procurement' },
  { prefix: 'grns', feature: 'procurement' },
  { prefix: 'debit-notes', feature: 'procurement' },

  // walk-in queue (staff + guest side)
  { prefix: 'queue', feature: 'queue' },
  { prefix: 'public/queue', feature: 'queue' },

  // online ordering (own page + the order inbox + channel list) and aggregator-only tooling
  { prefix: 'online/orders', feature: 'online_ordering' },
  { prefix: 'online/channels', feature: 'online_ordering' },
  { prefix: 'public/order', feature: 'online_ordering' },
  { prefix: 'online/credentials', feature: 'aggregators' },
  { prefix: 'online/sync-jobs', feature: 'aggregators' },
  { prefix: 'online/settlements', feature: 'aggregators' },
  { prefix: 'online/simulate', feature: 'aggregators' },

  // crm
  { prefix: 'crm/customers', feature: 'crm' },
  { prefix: 'crm/config', feature: 'crm' },

  // reservations
  { prefix: 'reservations', feature: 'reservations' },
  { prefix: 'public/reservations', feature: 'reservations' },

  { prefix: 'accounting', feature: 'accounting' },
  { prefix: 'hr', feature: 'hr' },

  // multi_outlet: head office, franchise, central kitchen / supply, outlet prices
  { prefix: 'multi-outlet', feature: 'multi_outlet' },
  { prefix: 'ho', feature: 'multi_outlet' },
  { prefix: 'franchise', feature: 'multi_outlet' },
  { prefix: 'supply', feature: 'multi_outlet' },
  { prefix: 'menu/outlet-prices', feature: 'multi_outlet' },

  // S-E (AI) controller lives in a parallel workstream: it is not in this tree yet.
  { prefix: 'ai', feature: 'ai_assistant' },
];

/** Core POS routes: always allowed by plan (the mode check still applies). */
export const CORE_ROUTES: readonly string[] = [
  'orders',
  'files', // private uploads, own tenant only (uploads/files.controller.ts, Dec 2026)
  'payments',
  'invoices',
  'reports',
  'day-close',
  'cash-drawer',
  'products',
  'product-images',
  'categories',
  'modifier-groups',
  'combos',
  'price-rules',
  'tax',
  'tax-classes',
  'menu',
  'branding',
  'locales',
  'users',
  'personas',
  'permissions',
  'outlets',
  'devices',
  'notifications',
  'approvals',
  'outlet-settings',
  'areas',
  'tables',
  'printers',
  'station-routes',
  'print-jobs',
  'tabs',
  'locker',
  'kiosk',
  'admin/kiosk',
];

/** Routes the guard does not look at at all (no feature check, no mode check). */
export const SKIP_ROUTES: readonly string[] = [
  'platform',
  'diagnostics',
  'support',
  'metrics',
  'subscription',
  'entitlements',
  'auth',
  'health',
  // inbound provider webhooks (public, signature checked in the handler)
  'webhooks',
];

/**
 * Public (no login) endpoints of a feature. When the feature is off for the tenant they answer 404. Each prefix must
 * also be in FEATURE_ROUTES with the same feature.
 */
export const PUBLIC_FEATURE_ROUTES: readonly RouteEntry[] = [
  { prefix: 'public/order', feature: 'online_ordering' },
  { prefix: 'public/reservations', feature: 'reservations' },
  { prefix: 'public/queue', feature: 'queue' },
  { prefix: 'guest', feature: 'qr_ordering' },
];

export type HttpMethodName = 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';

export interface MethodRoute {
  /** '*' = any method. */
  method: HttpMethodName | '*';
  prefix: string;
}

/**
 * READ_ONLY mode refuses every non-GET request except these: settling and closing orders that already exist, the
 * day close. (Exports are GET; logout, subscription and support routes are in SKIP_ROUTES.)
 */
export const READ_ONLY_ALLOWED: readonly MethodRoute[] = [
  { method: 'POST', prefix: 'orders/:id/payments' },
  { method: 'POST', prefix: 'orders/:id/close' },
  { method: 'POST', prefix: 'orders/:id/bill' },
  { method: 'POST', prefix: 'payments' },
  { method: 'POST', prefix: 'reports/z' },
  { method: 'POST', prefix: 'reports/x/print' },
  { method: 'POST', prefix: 'day-close/z-lock' },
  { method: '*', prefix: 'notifications' },
];

/**
 * SUSPENDED mode refuses everything except these (checked on routes that are not skipped). Sign-in, the subscription
 * pages, SaaS invoices and the data export are SKIP_ROUTES; this lists the module exports that stay reachable.
 */
export const SUSPENDED_ALLOWED: readonly MethodRoute[] = [
  { method: 'GET', prefix: 'accounting/export' },
  { method: 'GET', prefix: 'hr/payroll/export' },
];

const segments = (path: string): string[] => path.split('/').filter((s) => s.length > 0);

/** Does `prefix` match the start of `path`? A `:param` segment in the prefix matches any segment. */
export function prefixMatches(prefix: string, path: string): boolean {
  const p = segments(prefix);
  const s = segments(path);
  if (p.length > s.length) return false;
  return p.every((seg, i) => seg.startsWith(':') || seg === s[i]);
}

/** Strips the query string, the global prefix (`api/v1` by default) and slashes. */
export function normalizePath(path: string, globalPrefix = defaultGlobalPrefix()): string {
  let p = path.split('?')[0];
  p = segments(p).join('/');
  const gp = segments(globalPrefix).join('/');
  if (gp && (p === gp || p.startsWith(`${gp}/`))) p = p.slice(gp.length).replace(/^\//, '');
  return p;
}

export function defaultGlobalPrefix(env: NodeJS.ProcessEnv = process.env): string {
  return `${env.API_PREFIX ?? 'api'}/${env.API_VERSION ?? 'v1'}`;
}

export type RouteKind =
  | { kind: 'skip' }
  | { kind: 'core' }
  | { kind: 'feature'; feature: string }
  | { kind: 'unknown' };

/** Longest matching prefix across all three lists wins; on a tie the list order skip, feature, core decides. */
export function classifyPath(path: string): RouteKind {
  const candidates: { len: number; kind: RouteKind }[] = [];
  for (const prefix of SKIP_ROUTES) candidates.push({ len: segments(prefix).length, kind: { kind: 'skip' } });
  for (const e of FEATURE_ROUTES) candidates.push({ len: segments(e.prefix).length, kind: { kind: 'feature', feature: e.feature } });
  for (const prefix of CORE_ROUTES) candidates.push({ len: segments(prefix).length, kind: { kind: 'core' } });
  const prefixes = [...SKIP_ROUTES, ...FEATURE_ROUTES.map((e) => e.prefix), ...CORE_ROUTES];
  let bestLen = -1;
  let bestKind: RouteKind = { kind: 'unknown' };
  candidates.forEach((c, i) => {
    if (c.len > bestLen && prefixMatches(prefixes[i], path)) {
      bestLen = c.len;
      bestKind = c.kind;
    }
  });
  return bestKind;
}

/** The feature of a public endpoint, or null when the path is not a feature-gated public route. */
export function publicFeatureFor(path: string): string | null {
  let bestLen = -1;
  let feature: string | null = null;
  for (const e of PUBLIC_FEATURE_ROUTES) {
    const len = segments(e.prefix).length;
    if (len > bestLen && prefixMatches(e.prefix, path)) {
      bestLen = len;
      feature = e.feature;
    }
  }
  return feature;
}

export function methodRouteAllows(list: readonly MethodRoute[], method: string, path: string): boolean {
  const m = method.toUpperCase();
  return list.some((r) => (r.method === '*' || r.method === m) && prefixMatches(r.prefix, path));
}
