import { readdirSync, readFileSync, statSync } from 'fs';
import { join } from 'path';
import { FEATURE_CATALOG } from '../saas/saas-catalog';
import {
  classifyPath,
  CORE_ROUTES,
  FEATURE_ROUTES,
  methodRouteAllows,
  normalizePath,
  prefixMatches,
  PUBLIC_FEATURE_ROUTES,
  publicFeatureFor,
  READ_ONLY_ALLOWED,
  SKIP_ROUTES,
  SUSPENDED_ALLOWED,
} from './feature-routes';

// All of src, not only src/modules: the guard refuses unlisted routes (fail closed), so a controller
// anywhere (e.g. src/themes) must be listed.
const MODULES_DIR = join(__dirname, '..', '..');

function controllerFiles(dir: string): string[] {
  const out: string[] = [];
  for (const name of readdirSync(dir)) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) out.push(...controllerFiles(full));
    else if (name.endsWith('.controller.ts')) out.push(full);
  }
  return out;
}

/** Every route path a controller file exposes: the `@Controller('x')` path, or the method paths when it has none. */
function pathsOf(file: string): string[] {
  const src = readFileSync(file, 'utf8');
  const out: string[] = [];
  let emptyController = false;
  const re = /@Controller\(\s*(?:'([^']*)'|"([^"]*)"|`([^`]*)`|\{[^}]*?path:\s*['"`]([^'"`]*)['"`][^}]*\}|)\s*\)/g;
  for (let m = re.exec(src); m; m = re.exec(src)) {
    const p = m[1] ?? m[2] ?? m[3] ?? m[4] ?? '';
    if (p === '') emptyController = true;
    else out.push(p);
  }
  if (emptyController) {
    const methodRe = /@(?:Get|Post|Put|Patch|Delete)\(\s*['"`]([^'"`]+)['"`]/g;
    for (let m = methodRe.exec(src); m; m = methodRe.exec(src)) out.push(m[1]);
  }
  return out;
}

describe('route map coverage', () => {
  const files = controllerFiles(MODULES_DIR);
  const all = files.flatMap((f) => pathsOf(f).map((p) => ({ file: f.slice(MODULES_DIR.length + 1), path: p.replace(/^\/+/, '') })));

  it('finds the controllers', () => {
    expect(files.length).toBeGreaterThan(50);
    expect(all.length).toBeGreaterThan(80);
  });

  it('covers every @Controller path (or method path of a path-less controller) with one of the lists', () => {
    const uncovered = all.filter((r) => classifyPath(r.path).kind === 'unknown').map((r) => `${r.file}: ${r.path}`);
    expect(uncovered).toEqual([]);
  });

  it('never lists the same prefix twice, in one list or across lists', () => {
    const prefixes = [...SKIP_ROUTES, ...FEATURE_ROUTES.map((e) => e.prefix), ...CORE_ROUTES];
    const dup = prefixes.filter((p, i) => prefixes.indexOf(p) !== i);
    expect(dup).toEqual([]);
  });

  it('only maps to features that exist in the catalog', () => {
    const keys = new Set(FEATURE_CATALOG.map((f) => f.key));
    expect(FEATURE_ROUTES.filter((e) => !keys.has(e.feature))).toEqual([]);
    expect(PUBLIC_FEATURE_ROUTES.filter((e) => !keys.has(e.feature))).toEqual([]);
  });

  it('keeps every public prefix in FEATURE_ROUTES with the same feature', () => {
    for (const p of PUBLIC_FEATURE_ROUTES) {
      expect(FEATURE_ROUTES).toContainEqual({ prefix: p.prefix, feature: p.feature });
    }
  });

  it('lists the platform, diagnostics, support, metrics, subscription, entitlements, auth and health as skipped', () => {
    for (const p of ['platform', 'diagnostics', 'support', 'metrics', 'subscription', 'entitlements', 'auth', 'health']) {
      expect(SKIP_ROUTES).toContain(p);
    }
  });
});

describe('classifyPath', () => {
  const feature = (p: string) => {
    const r = classifyPath(p);
    return r.kind === 'feature' ? r.feature : r.kind;
  };

  it('maps the main modules to their features', () => {
    expect(feature('accounting/accounts')).toBe('accounting');
    expect(feature('accounting/export/tally')).toBe('accounting');
    expect(feature('hr/staff')).toBe('hr');
    expect(feature('queue/entries')).toBe('queue');
    expect(feature('stock/items')).toBe('inventory');
    expect(feature('products/:id/recipes')).toBe('inventory');
    expect(feature('crm/customers/:id')).toBe('crm');
    expect(feature('ho/dashboard')).toBe('multi_outlet');
    expect(feature('ai/sessions')).toBe('ai_assistant');
    expect(feature('online/credentials/:provider')).toBe('aggregators');
    expect(feature('online/orders')).toBe('online_ordering');
  });

  it('the longest prefix wins: a specific feature route beats the core route it sits under', () => {
    expect(feature('tables/qr-sheet')).toBe('qr_ordering');
    expect(feature('tables/:id/guest-pin')).toBe('qr_ordering');
    expect(feature('tables/:id/qr/rotate')).toBe('qr_ordering');
    expect(feature('tables/:id/status')).toBe('core');
    expect(feature('tables')).toBe('core');
    expect(feature('products')).toBe('core');
    expect(feature('menu/outlet-prices')).toBe('multi_outlet');
    expect(feature('menu')).toBe('core');
    expect(feature('orders/:id/payments')).toBe('core');
  });

  it('skips the platform and subscription routes and reports unlisted ones as unknown', () => {
    expect(classifyPath('subscription/invoices').kind).toBe('skip');
    expect(classifyPath('platform/tenants').kind).toBe('skip');
    expect(classifyPath('webhooks/whatsapp').kind).toBe('skip');
    expect(classifyPath('something-new').kind).toBe('unknown');
  });
});

describe('helpers', () => {
  it('prefixMatches works by whole segments and treats :param as a wildcard', () => {
    expect(prefixMatches('hr', 'hr/staff')).toBe(true);
    expect(prefixMatches('hr', 'hrx/staff')).toBe(false);
    expect(prefixMatches('tables/:id/qr', 'tables/abc/qr/rotate')).toBe(true);
    expect(prefixMatches('tables/:id/qr', 'tables/qr-sheet')).toBe(false);
    expect(prefixMatches('a/b', 'a')).toBe(false);
  });

  it('normalizePath strips the query, the global prefix and slashes', () => {
    expect(normalizePath('/api/v1/orders/:id/payments')).toBe('orders/:id/payments');
    expect(normalizePath('/api/v1/orders?x=1')).toBe('orders');
    expect(normalizePath('/orders/')).toBe('orders');
    expect(normalizePath('/v2/x/y', 'v2')).toBe('x/y');
    expect(normalizePath('/api/v1')).toBe('');
  });

  it('publicFeatureFor finds the feature of a public endpoint only', () => {
    expect(publicFeatureFor('public/order/:outletCode')).toBe('online_ordering');
    expect(publicFeatureFor('public/queue/entry/:publicToken')).toBe('queue');
    expect(publicFeatureFor('guest/t/:qrToken')).toBe('qr_ordering');
    expect(publicFeatureFor('guest-requests')).toBeNull();
    expect(publicFeatureFor('orders')).toBeNull();
  });

  it('methodRouteAllows matches by method and prefix', () => {
    expect(methodRouteAllows(READ_ONLY_ALLOWED, 'POST', 'orders/:id/payments')).toBe(true);
    expect(methodRouteAllows(READ_ONLY_ALLOWED, 'post', 'orders/:id/close')).toBe(true);
    expect(methodRouteAllows(READ_ONLY_ALLOWED, 'POST', 'orders')).toBe(false);
    expect(methodRouteAllows(READ_ONLY_ALLOWED, 'POST', 'orders/:id/items')).toBe(false);
    expect(methodRouteAllows(READ_ONLY_ALLOWED, 'PATCH', 'notifications/:id')).toBe(true);
    expect(methodRouteAllows(SUSPENDED_ALLOWED, 'GET', 'accounting/export/tally')).toBe(true);
    expect(methodRouteAllows(SUSPENDED_ALLOWED, 'POST', 'accounting/export/tally')).toBe(false);
  });
});
