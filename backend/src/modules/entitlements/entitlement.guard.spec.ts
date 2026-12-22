import { ExecutionContext, HttpException, NotFoundException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { Public } from '../../common/decorators/public.decorator';
import { EntitlementGuard, guestClaims } from './entitlement.guard';
import { FakeState, makeServices } from './entitlements-test-kit';

class Routes {
  handler() {}

  @Public()
  publicHandler() {}
}

interface Req {
  method: string;
  path: string;
  user?: { tenantId: string; outletId: string } | null;
  params?: Record<string, string>;
  headers?: Record<string, string>;
}

function setup(over: Partial<FakeState> = {}) {
  const k = makeServices(over);
  const guard = new EntitlementGuard(new Reflector(), k.entitlements, k.repo);
  const run = (req: Req, handler: keyof Routes = 'handler') => {
    const request = {
      method: req.method,
      route: { path: `/api/v1/${req.path}` },
      params: req.params ?? {},
      headers: req.headers ?? {},
      user: req.user === undefined ? { tenantId: 't1', outletId: 'main' } : (req.user ?? undefined),
    };
    const ctx = {
      getHandler: () => Routes.prototype[handler],
      getClass: () => Routes,
      switchToHttp: () => ({ getRequest: () => request }),
    } as unknown as ExecutionContext;
    return guard.canActivate(ctx);
  };
  return { ...k, guard, run };
}

async function failure(p: Promise<unknown>): Promise<HttpException> {
  try {
    await p;
  } catch (e) {
    return e as HttpException;
  }
  throw new Error('expected the guard to refuse');
}

const body = (e: HttpException) => e.getResponse() as { code: string; details?: Record<string, unknown> };

describe('EntitlementGuard: features', () => {
  it('refuses a signed-in route that is in no list with 403 ROUTE_NOT_CLASSIFIED (fail closed)', async () => {
    const { run } = setup({ planKey: 'enterprise' });
    const e = await failure(run({ method: 'GET', path: 'something-new/items' }));
    expect(e.getStatus()).toBe(403);
    expect(body(e).code).toBe('ROUTE_NOT_CLASSIFIED');
    // Not signed in: the auth guards decide, this guard does not.
    await expect(run({ method: 'GET', path: 'something-new/items', user: null })).resolves.toBe(true);
  });

  it('lets core routes through on any plan', async () => {
    const { run } = setup({ planKey: 'starter' });
    await expect(run({ method: 'POST', path: 'orders' })).resolves.toBe(true);
  });

  it('refuses a feature that is not in the plan with 403 FEATURE_NOT_IN_PLAN { feature }', async () => {
    const { run } = setup({ planKey: 'growth' });
    const e = await failure(run({ method: 'GET', path: 'accounting/accounts' }));
    expect(e.getStatus()).toBe(403);
    expect(body(e)).toMatchObject({ code: 'FEATURE_NOT_IN_PLAN', details: { feature: 'accounting' } });
  });

  it('allows a plan feature, and an add-on feature once the add-on is bought', async () => {
    const growth = setup({ planKey: 'growth' });
    await expect(growth.run({ method: 'GET', path: 'stock/items' })).resolves.toBe(true);
    const noAddon = setup({ planKey: 'growth' });
    expect(body(await failure(noAddon.run({ method: 'GET', path: 'online/credentials/:provider' }))).code).toBe('FEATURE_NOT_IN_PLAN');
    const withAddon = setup({ planKey: 'growth', addonKeys: [{ key: 'aggregators', quantity: 1 }] });
    await expect(withAddon.run({ method: 'GET', path: 'online/credentials/:provider' })).resolves.toBe(true);
  });

  it('refuses with 403 FEATURE_OFF_AT_OUTLET when the outlet toggle is off, but only at that outlet', async () => {
    const { run } = setup({ toggles: [{ outletId: 'main', featureKey: 'queue', enabled: false }] });
    const e = await failure(run({ method: 'GET', path: 'queue/entries' }));
    expect(body(e)).toMatchObject({ code: 'FEATURE_OFF_AT_OUTLET', details: { feature: 'queue' } });
    await expect(run({ method: 'GET', path: 'queue/entries', user: { tenantId: 't1', outletId: 'rooftop' } })).resolves.toBe(true);
  });

  it('lets a specific feature route inside a core prefix through the feature check (tables/qr-sheet)', async () => {
    const { run } = setup({ planKey: 'starter', toggles: [{ outletId: 'main', featureKey: 'qr_ordering', enabled: false }] });
    expect(body(await failure(run({ method: 'GET', path: 'tables/qr-sheet' }))).code).toBe('FEATURE_OFF_AT_OUTLET');
    await expect(run({ method: 'PATCH', path: 'tables/:id/status' })).resolves.toBe(true);
  });

  it('does not look at skipped routes (subscription, entitlements, auth) in any mode', async () => {
    const { run } = setup({ status: 'SUSPENDED' });
    for (const path of ['subscription', 'subscription/invoices', 'subscription/export', 'entitlements', 'auth/logout', 'platform/tenants']) {
      await expect(run({ method: 'POST', path })).resolves.toBe(true);
    }
  });

  it('passes unauthenticated requests on (the auth guards decide)', async () => {
    const { run } = setup({ planKey: 'starter' });
    await expect(run({ method: 'GET', path: 'accounting/accounts', user: null })).resolves.toBe(true);
  });

  it('treats a tenant with no subscription row as unrestricted', async () => {
    const { run } = setup({ noSubscription: true });
    await expect(run({ method: 'POST', path: 'accounting/accounts' })).resolves.toBe(true);
  });

  it('lets a feature override switch a feature on', async () => {
    const { run } = setup({ planKey: 'growth', overrides: [{ featureKey: 'accounting', enabled: true, until: null }] });
    await expect(run({ method: 'GET', path: 'accounting/accounts' })).resolves.toBe(true);
  });
});

describe('EntitlementGuard: modes', () => {
  it.each(['TRIAL', 'ACTIVE', 'PAST_DUE', 'GRACE'] as const)('%s is normal: writes are allowed', async (status) => {
    const { run } = setup({ status });
    await expect(run({ method: 'POST', path: 'orders' })).resolves.toBe(true);
  });

  it('READ_ONLY refuses new orders and edits with 402 SUBSCRIPTION_READ_ONLY but still reads', async () => {
    const { run } = setup({ status: 'READ_ONLY' });
    for (const [method, path] of [['POST', 'orders'], ['POST', 'orders/:id/items'], ['PATCH', 'products/:id'], ['DELETE', 'categories/:id']] as const) {
      const e = await failure(run({ method, path }));
      expect(e.getStatus()).toBe(402);
      expect(body(e).code).toBe('SUBSCRIPTION_READ_ONLY');
    }
    await expect(run({ method: 'GET', path: 'orders/open' })).resolves.toBe(true);
  });

  it('READ_ONLY allows settling and closing an existing order and the day close', async () => {
    const { run } = setup({ status: 'READ_ONLY' });
    for (const path of ['orders/:id/payments', 'orders/:id/close', 'orders/:id/bill', 'payments', 'reports/z', 'reports/x/print', 'day-close/z-lock']) {
      await expect(run({ method: 'POST', path })).resolves.toBe(true);
    }
    await expect(run({ method: 'GET', path: 'accounting/export/tally' })).resolves.toBe(true);
  });

  it('a trial that has ended counts as READ_ONLY before the billing job has run', async () => {
    const { run } = setup({ status: 'TRIAL', trialEndsAt: new Date('2026-12-07T00:00:00Z') });
    expect(body(await failure(run({ method: 'POST', path: 'orders' }))).code).toBe('SUBSCRIPTION_READ_ONLY');
  });

  it('SUSPENDED refuses everything (even reads) with 402 SUBSCRIPTION_SUSPENDED except the module exports', async () => {
    const { run } = setup({ status: 'SUSPENDED' });
    for (const [method, path] of [['GET', 'orders/open'], ['POST', 'orders'], ['POST', 'orders/:id/payments'], ['POST', 'reports/z']] as const) {
      const e = await failure(run({ method, path }));
      expect(e.getStatus()).toBe(402);
      expect(body(e).code).toBe('SUBSCRIPTION_SUSPENDED');
    }
    await expect(run({ method: 'GET', path: 'accounting/export/tally' })).resolves.toBe(true);
    await expect(run({ method: 'GET', path: 'hr/payroll/export' })).resolves.toBe(true);
  });

  it('CANCELLED is treated like SUSPENDED', async () => {
    const { run } = setup({ status: 'CANCELLED' });
    expect(body(await failure(run({ method: 'GET', path: 'orders/open' }))).code).toBe('SUBSCRIPTION_SUSPENDED');
  });

  it('checks the feature before the mode', async () => {
    const { run } = setup({ planKey: 'growth', status: 'READ_ONLY' });
    expect(body(await failure(run({ method: 'GET', path: 'accounting/accounts' }))).code).toBe('FEATURE_NOT_IN_PLAN');
  });
});

describe('EntitlementGuard: public routes', () => {
  const tokenFor = (claims: Record<string, unknown>) =>
    `Bearer h.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.s`;

  it('answers 404 on a public route of a feature that is off for the tenant behind the outlet code', async () => {
    const { run } = setup({ planKey: 'starter', outletCodes: { HOP: { tenantId: 't1', outletId: 'main' } } });
    const e = await failure(run({ method: 'GET', path: 'public/queue/:outletCode', params: { outletCode: 'HOP' }, user: null }, 'publicHandler'));
    expect(e).toBeInstanceOf(NotFoundException);
    expect(e.getStatus()).toBe(404);
  });

  it('answers 404 when the feature is off at that outlet, and passes when it is on', async () => {
    const off = setup({ outletCodes: { HOP: { tenantId: 't1', outletId: 'main' } }, toggles: [{ outletId: 'main', featureKey: 'online_ordering', enabled: false }] });
    expect((await failure(off.run({ method: 'GET', path: 'public/order/:outletCode', params: { outletCode: 'HOP' }, user: null }, 'publicHandler'))).getStatus()).toBe(404);
    const on = setup({ outletCodes: { HOP: { tenantId: 't1', outletId: 'main' } } });
    await expect(on.run({ method: 'GET', path: 'public/order/:outletCode', params: { outletCode: 'HOP' }, user: null }, 'publicHandler')).resolves.toBe(true);
  });

  it('resolves the tenant from a table QR token', async () => {
    const { run } = setup({ planKey: 'growth', overrides: [{ featureKey: 'qr_ordering', enabled: false, until: null }], qrTokens: { QR1: { tenantId: 't1', outletId: 'main' } } });
    const e = await failure(run({ method: 'GET', path: 'guest/t/:qrToken', params: { qrToken: 'QR1' }, user: null }, 'publicHandler'));
    expect(e.getStatus()).toBe(404);
  });

  it('reads the tenant from a guest token on other guest routes', async () => {
    const { run } = setup({ overrides: [{ featureKey: 'qr_ordering', enabled: false, until: null }] });
    const headers = { authorization: tokenFor({ kind: 'guest', tenantId: 't1', outletId: 'main' }) };
    expect((await failure(run({ method: 'GET', path: 'guest/menu', headers, user: null }, 'publicHandler'))).getStatus()).toBe(404);
  });

  it('passes when it cannot tell whose request it is (e.g. a public token) or the route is not feature gated', async () => {
    const { run } = setup({ planKey: 'starter' });
    await expect(run({ method: 'GET', path: 'public/queue/entry/:publicToken', params: { publicToken: 'abc' }, user: null }, 'publicHandler')).resolves.toBe(true);
    await expect(run({ method: 'GET', path: 'kiosk/featured', user: null }, 'publicHandler')).resolves.toBe(true);
  });

  it('ignores the subscription mode on public routes and caches the outlet lookup', async () => {
    const { run, calls } = setup({ status: 'SUSPENDED', outletCodes: { HOP: { tenantId: 't1', outletId: 'main' } } });
    for (let i = 0; i < 3; i++) {
      await run({ method: 'POST', path: 'public/order/:outletCode', params: { outletCode: 'HOP' }, user: null }, 'publicHandler');
    }
    expect(calls.outletByCode).toBe(1);
  });

  it('guestClaims ignores anything that is not a guest token', () => {
    expect(guestClaims(undefined)).toBeNull();
    expect(guestClaims('Basic abc')).toBeNull();
    expect(guestClaims('Bearer a.b')).toBeNull();
    expect(guestClaims('Bearer a.!!!.c')).toBeNull();
    expect(guestClaims(tokenFor({ kind: 'staff', tenantId: 't1', outletId: 'o' }))).toBeNull();
    expect(guestClaims(tokenFor({ kind: 'guest', tenantId: 't1' }))).toBeNull();
    expect(guestClaims([tokenFor({ kind: 'guest', tenantId: 't1', outletId: 'o' })])).toEqual({ tenantId: 't1', outletId: 'o' });
  });
});

describe('EntitlementGuard: cache', () => {
  it('reads the tenant once for many requests, and again after invalidate', async () => {
    const { run, calls, entitlements } = setup();
    for (let i = 0; i < 5; i++) await run({ method: 'GET', path: 'orders/open' });
    expect(calls.loadTenant).toBe(1);
    entitlements.invalidate('t1');
    await run({ method: 'GET', path: 'orders/open' });
    expect(calls.loadTenant).toBe(2);
  });

  it('a plan change shows within the cache window once invalidated, and by itself after 60 s', async () => {
    const k = setup({ planKey: 'growth' });
    expect(body(await failure(k.run({ method: 'GET', path: 'accounting/accounts' }))).code).toBe('FEATURE_NOT_IN_PLAN');
    k.state.planKey = 'pro'; // the platform approves the upgrade
    expect(body(await failure(k.run({ method: 'GET', path: 'accounting/accounts' }))).code).toBe('FEATURE_NOT_IN_PLAN'); // still cached
    k.advance(61_000);
    await expect(k.run({ method: 'GET', path: 'accounting/accounts' })).resolves.toBe(true);
  });
});
