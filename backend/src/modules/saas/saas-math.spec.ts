import { Prisma } from '@prisma/client';
import { DEFAULT_ADDONS, DEFAULT_PLANS, FEATURE_CATALOG } from './saas-catalog';
import {
  DUNNING,
  EntitlementInput,
  creditsFor,
  consentAllows,
  dunningStatus,
  financialYear,
  fingerprint,
  flagBucket,
  flagOn,
  forecast,
  ForecastDay,
  incidentFor,
  invoiceLines,
  invoiceSubtotal,
  modeFor,
  mrr,
  outletAllowed,
  periodFor,
  proration,
  resolveEntitlements,
  saasTax,
  trialStatus,
  usagePercent,
} from './saas-math';

const D = (v: number | string) => new Prisma.Decimal(v);
const at = (iso: string) => new Date(iso);
const NOW = at('2026-12-20T10:00:00Z');

const catalog = FEATURE_CATALOG.map((f) => ({ key: f.key, core: f.core, dependsOn: [...f.dependsOn] }));
const planInput = (key: string): EntitlementInput['plan'] => {
  const p = DEFAULT_PLANS.find((x) => x.key === key)!;
  return { features: p.features.map((f) => ({ ...f })), limits: Object.entries(p.limits).map(([k, value]) => ({ key: k, value })) };
};
const input = (over: Partial<EntitlementInput> = {}): EntitlementInput => ({
  plan: planInput('growth'),
  addons: [],
  overrides: [],
  limitOverrides: [],
  catalog,
  now: NOW,
  ...over,
});
const on = (e: { features: Record<string, boolean> }) => Object.keys(e.features).filter((k) => e.features[k]).sort();

describe('resolveEntitlements', () => {
  it('Growth: inventory and walk-in queue are in, accounting and HR out, add-ons off, limits 15 / 5 / 1', () => {
    const e = resolveEntitlements(input());
    expect(e.features.pos).toBe(true);
    expect(e.features.inventory).toBe(true);
    expect(e.features.queue).toBe(true);
    expect(e.features.accounting).toBe(false);
    expect(e.features.hr).toBe(false);
    expect(e.features.signage).toBe(false); // ADDON mode, no add-on
    expect(e.features.ai_assistant).toBe(false);
    expect(e.features.aggregators).toBe(false);
    expect(e.limits).toEqual({ users: 15, screens: 5, outlets: 1, whatsapp_messages: 5000, ai_credits: 0, storage_gb: 10 });
    expect(Object.keys(e.features).sort()).toEqual(FEATURE_CATALOG.map((f) => f.key).sort());
  });

  it('Starter has only pos, kds and qr_ordering', () => {
    expect(on(resolveEntitlements(input({ plan: planInput('starter') })))).toEqual(['kds', 'pos', 'qr_ordering']);
  });

  it('Pro includes accounting, HR, CRM, reservations, multi-outlet and AI; aggregators and campaigns are add-ons', () => {
    const e = resolveEntitlements(input({ plan: planInput('pro') }));
    for (const k of ['accounting', 'hr', 'crm', 'reservations', 'multi_outlet', 'ai_assistant', 'signage']) expect(e.features[k]).toBe(true);
    expect(e.features.aggregators).toBe(false);
    expect(e.features.campaigns).toBe(false);
  });

  it('Enterprise has everything and unlimited limits', () => {
    const e = resolveEntitlements(input({ plan: planInput('enterprise') }));
    expect(on(e)).toEqual(FEATURE_CATALOG.map((f) => f.key).sort());
    expect(Object.values(e.limits).every((v) => v === null)).toBe(true);
  });

  it('core features are on even when the plan lacks them', () => {
    const e = resolveEntitlements(input({ plan: { features: [], limits: [] } }));
    expect(on(e)).toEqual(['pos']);
  });

  it('an add-on turns on an ADDON feature, and one the plan does not list at all', () => {
    const growth = resolveEntitlements(input({ addons: [{ featureKeys: ['signage'], limitDeltas: null, quantity: 1 }] }));
    expect(growth.features.signage).toBe(true);
    const starter = resolveEntitlements(input({ plan: planInput('starter'), addons: [{ featureKeys: ['signage'], limitDeltas: null, quantity: 1 }] }));
    expect(starter.features.signage).toBe(true);
  });

  it('add-on limit deltas add up times quantity; unlimited stays unlimited; a missing limit starts at 0', () => {
    const e = resolveEntitlements(
      input({
        addons: [
          { featureKeys: [], limitDeltas: { screens: 5 }, quantity: 2 },
          { featureKeys: ['ai_assistant'], limitDeltas: { ai_credits: 500, brand_new: 3 }, quantity: 1 },
        ],
      }),
    );
    expect(e.limits.screens).toBe(15);
    expect(e.limits.ai_credits).toBe(500);
    expect(e.limits.brand_new).toBe(3);
    const ent = resolveEntitlements(input({ plan: planInput('enterprise'), addons: [{ featureKeys: [], limitDeltas: { screens: 5 }, quantity: 1 }] }));
    expect(ent.limits.screens).toBeNull();
  });

  it('a limit override replaces the result, including null for unlimited', () => {
    const e = resolveEntitlements(
      input({
        addons: [{ featureKeys: [], limitDeltas: { screens: 5 }, quantity: 1 }],
        limitOverrides: [
          { key: 'screens', value: 8 },
          { key: 'users', value: null },
          { key: 'extra', value: 1 },
        ],
      }),
    );
    expect(e.limits.screens).toBe(8);
    expect(e.limits.users).toBeNull();
    expect(e.limits.extra).toBe(1);
  });

  it('an override wins until its end date, then stops counting', () => {
    const base = input({ overrides: [{ featureKey: 'accounting', enabled: true, until: at('2026-12-31T00:00:00Z') }] });
    expect(resolveEntitlements(base).features.accounting).toBe(true);
    expect(resolveEntitlements({ ...base, now: at('2026-12-31T00:00:00Z') }).features.accounting).toBe(false); // until is exclusive
    expect(resolveEntitlements({ ...base, now: at('2027-01-01T00:00:00Z') }).features.accounting).toBe(false);
    const forever = input({ overrides: [{ featureKey: 'accounting', enabled: true, until: null }] });
    expect(resolveEntitlements({ ...forever, now: at('2030-01-01T00:00:00Z') }).features.accounting).toBe(true);
  });

  it('an override can switch an included feature off, but never a core one', () => {
    const e = resolveEntitlements(
      input({
        overrides: [
          { featureKey: 'queue', enabled: false, until: null },
          { featureKey: 'pos', enabled: false, until: null },
          { featureKey: 'not_in_catalog', enabled: true, until: null },
        ],
      }),
    );
    expect(e.features.queue).toBe(false);
    expect(e.features.pos).toBe(true);
    expect('not_in_catalog' in e.features).toBe(false);
  });

  it('a feature whose dependency is off is off (procurement needs inventory)', () => {
    const e = resolveEntitlements(input({ overrides: [{ featureKey: 'inventory', enabled: false, until: null }] }));
    expect(e.features.inventory).toBe(false);
    expect(e.features.procurement).toBe(false);
    expect(e.features.queue).toBe(true);
  });

  it('dependencies cascade (multi_outlet needs inventory; online_ordering needs qr_ordering)', () => {
    const e = resolveEntitlements(
      input({
        plan: planInput('pro'),
        overrides: [
          { featureKey: 'inventory', enabled: false, until: null },
          { featureKey: 'qr_ordering', enabled: false, until: null },
        ],
      }),
    );
    expect(e.features.multi_outlet).toBe(false);
    expect(e.features.procurement).toBe(false);
    expect(e.features.online_ordering).toBe(false);
  });

  it('cascades through a chain longer than one step, whatever the catalog order', () => {
    const chain = [
      { key: 'c', core: false, dependsOn: ['b'] },
      { key: 'b', core: false, dependsOn: ['a'] },
      { key: 'a', core: false, dependsOn: [] },
    ];
    const e = resolveEntitlements({
      plan: { features: [{ key: 'b', mode: 'INCLUDED' }, { key: 'c', mode: 'INCLUDED' }], limits: [] },
      addons: [],
      overrides: [],
      limitOverrides: [],
      catalog: chain,
      now: NOW,
    });
    expect(e.features).toEqual({ a: false, b: false, c: false });
  });

  it('a core feature with a missing dependency stays on', () => {
    const e = resolveEntitlements({
      plan: { features: [], limits: [] },
      addons: [],
      overrides: [],
      limitOverrides: [],
      catalog: [{ key: 'x', core: true, dependsOn: ['y'] }, { key: 'y', core: false, dependsOn: [] }],
      now: NOW,
    });
    expect(e.features).toEqual({ x: true, y: false });
  });
});

describe('outletAllowed', () => {
  const features = { pos: true, queue: true, accounting: false };
  it('ok when in the plan and not toggled off', () => {
    expect(outletAllowed(features, {}, 'queue')).toBe('ok');
    expect(outletAllowed(features, { queue: true }, 'queue')).toBe('ok');
  });
  it('OFF_AT_OUTLET when the outlet switched it off', () => {
    expect(outletAllowed(features, { queue: false }, 'queue')).toBe('OFF_AT_OUTLET');
  });
  it('NOT_IN_PLAN first, also for unknown keys and whatever the toggle says', () => {
    expect(outletAllowed(features, { accounting: true }, 'accounting')).toBe('NOT_IN_PLAN');
    expect(outletAllowed(features, {}, 'nope')).toBe('NOT_IN_PLAN');
    expect(outletAllowed(features, { accounting: false }, 'accounting')).toBe('NOT_IN_PLAN');
  });
});

describe('flagOn', () => {
  const tenant = (over: Partial<{ id: string; isBeta: boolean; override: boolean | null }> = {}) => ({ id: 't-1', isBeta: false, override: null, ...over });
  it('the kill switch beats everything, even an override', () => {
    expect(flagOn({ stage: 'ALL', killed: true }, tenant({ override: true }), true)).toBe(false);
  });
  it('a tenant override beats the stage, both ways', () => {
    expect(flagOn({ stage: 'OFF', killed: false }, tenant({ override: true }), false)).toBe(true);
    expect(flagOn({ stage: 'ALL', killed: false }, tenant({ override: false }), true)).toBe(false);
  });
  it('OFF: nobody; INTERNAL: internal only; BETA: beta tenants and internal; ALL: everyone', () => {
    const f = (stage: 'OFF' | 'INTERNAL' | 'BETA' | 'PERCENT_25' | 'ALL') => ({ key: 'k', stage, killed: false });
    expect(flagOn(f('OFF'), tenant({ isBeta: true }), true)).toBe(false);
    expect(flagOn(f('INTERNAL'), tenant({ isBeta: true }), false)).toBe(false);
    expect(flagOn(f('INTERNAL'), tenant(), true)).toBe(true);
    expect(flagOn(f('BETA'), tenant({ isBeta: true }), false)).toBe(true);
    expect(flagOn(f('BETA'), tenant(), true)).toBe(true);
    expect(flagOn(f('BETA'), tenant(), false)).toBe(false);
    expect(flagOn(f('ALL'), tenant(), false)).toBe(true);
  });
  it('PERCENT_25 adds a stable quarter of tenants on top of beta and internal', () => {
    const f = { key: 'qr_ordering.v2', stage: 'PERCENT_25' as const, killed: false };
    expect(flagOn(f, tenant({ isBeta: true }), false)).toBe(true);
    expect(flagOn(f, tenant(), true)).toBe(true);
    const ids = Array.from({ length: 400 }, (_, n) => `tenant-${n}`);
    const hits = ids.filter((id) => flagOn(f, tenant({ id }), false));
    expect(hits.length).toBeGreaterThan(60);
    expect(hits.length < 140).toBe(true);
    for (const id of ids) expect(flagOn(f, tenant({ id }), false)).toBe(flagBucket(id, f.key) < 25);
  });
  it('PERCENT_25 without a key hashes the tenant id alone', () => {
    const id = 'tenant-7';
    expect(flagOn({ stage: 'PERCENT_25', killed: false }, tenant({ id }), false)).toBe(flagBucket(id, '') < 25);
  });
  it('flagBucket is stable and in 0..99', () => {
    expect(flagBucket('t-1', 'a')).toBe(flagBucket('t-1', 'a'));
    expect(flagBucket('t-1', 'a')).not.toBe(flagBucket('t-1', 'b') + 1000);
    for (let n = 0; n < 200; n++) {
      const b = flagBucket(`x${n}`, 'k');
      expect(b >= 0 && b < 100 && Number.isInteger(b)).toBe(true);
    }
    expect(flagBucket('é', 'ü')).toBe(flagBucket('é', 'ü'));
  });
});

describe('dunningStatus', () => {
  const due = at('2026-12-01T00:00:00Z');
  const after = (days: number, hours = 0) => new Date(due.getTime() + days * 86_400_000 + hours * 3_600_000);
  it('has the default thresholds', () => {
    expect(DUNNING).toEqual({ pastDue: 1, grace: 7, readOnly: 14, suspend: 30 });
  });
  it('follows the exit test: +1 past due, +7 grace, +14 read-only, +30 suspended', () => {
    expect(dunningStatus('ACTIVE', due, after(0, 23))).toBe('ACTIVE');
    expect(dunningStatus('ACTIVE', due, after(1))).toBe('PAST_DUE');
    expect(dunningStatus('PAST_DUE', due, after(6, 23))).toBe('PAST_DUE');
    expect(dunningStatus('PAST_DUE', due, after(7))).toBe('GRACE');
    expect(dunningStatus('GRACE', due, after(13, 23))).toBe('GRACE');
    expect(dunningStatus('GRACE', due, after(14))).toBe('READ_ONLY');
    expect(dunningStatus('READ_ONLY', due, after(29, 23))).toBe('READ_ONLY');
    expect(dunningStatus('READ_ONLY', due, after(30))).toBe('SUSPENDED');
    expect(dunningStatus('SUSPENDED', due, after(90))).toBe('SUSPENDED');
  });
  it('a trial with an overdue invoice moves on as well', () => {
    expect(dunningStatus('TRIAL', due, after(2))).toBe('PAST_DUE');
  });
  it('nothing unpaid: a dunning status returns to ACTIVE, TRIAL and ACTIVE stay', () => {
    for (const s of ['PAST_DUE', 'GRACE', 'READ_ONLY', 'SUSPENDED'] as const) expect(dunningStatus(s, null, NOW)).toBe('ACTIVE');
    expect(dunningStatus('ACTIVE', null, NOW)).toBe('ACTIVE');
    expect(dunningStatus('TRIAL', null, NOW)).toBe('TRIAL');
  });
  it('an invoice that is not due yet counts as nothing unpaid', () => {
    expect(dunningStatus('GRACE', after(3), due)).toBe('ACTIVE');
    expect(dunningStatus('TRIAL', after(3), due)).toBe('TRIAL');
  });
  it('never changes CANCELLED', () => {
    expect(dunningStatus('CANCELLED', due, after(60))).toBe('CANCELLED');
    expect(dunningStatus('CANCELLED', null, NOW)).toBe('CANCELLED');
  });
  it('takes custom thresholds', () => {
    const cfg = { pastDue: 2, grace: 3, readOnly: 4, suspend: 5 };
    expect(dunningStatus('ACTIVE', due, after(1), cfg)).toBe('ACTIVE');
    expect(dunningStatus('ACTIVE', due, after(2), cfg)).toBe('PAST_DUE');
    expect(dunningStatus('ACTIVE', due, after(5), cfg)).toBe('SUSPENDED');
  });
});

describe('trialStatus / modeFor', () => {
  it('TRIAL until the end instant, READ_ONLY from it; no end date means TRIAL', () => {
    expect(trialStatus(at('2026-12-29T00:00:00Z'), at('2026-12-28T23:59:59Z'))).toBe('TRIAL');
    expect(trialStatus(at('2026-12-29T00:00:00Z'), at('2026-12-29T00:00:00Z'))).toBe('READ_ONLY');
    expect(trialStatus(null, NOW)).toBe('TRIAL');
  });
  it('maps every status to an app mode', () => {
    expect(modeFor('TRIAL')).toBe('NORMAL');
    expect(modeFor('ACTIVE')).toBe('NORMAL');
    expect(modeFor('PAST_DUE')).toBe('BANNER');
    expect(modeFor('GRACE')).toBe('BANNER');
    expect(modeFor('READ_ONLY')).toBe('READ_ONLY');
    expect(modeFor('SUSPENDED')).toBe('SUSPENDED');
    expect(modeFor('CANCELLED')).toBe('SUSPENDED');
  });
});

describe('periodFor', () => {
  it('monthly: the same day next month minus one day', () => {
    expect(periodFor('MONTHLY', '2026-12-10')).toEqual({ start: '2026-12-10', end: '2027-01-09' });
    expect(periodFor('MONTHLY', '2026-12-01')).toEqual({ start: '2026-12-01', end: '2026-12-31' });
    expect(periodFor('MONTHLY', '2026-02-01')).toEqual({ start: '2026-02-01', end: '2026-02-28' });
    expect(periodFor('MONTHLY', '2026-01-15')).toEqual({ start: '2026-01-15', end: '2026-02-14' });
  });
  it('monthly clamps a day the next month does not have', () => {
    expect(periodFor('MONTHLY', '2026-01-31')).toEqual({ start: '2026-01-31', end: '2026-02-27' });
    expect(periodFor('MONTHLY', '2028-01-31')).toEqual({ start: '2028-01-31', end: '2028-02-28' });
  });
  it('yearly: the same day next year minus one day', () => {
    expect(periodFor('YEARLY', '2026-12-10')).toEqual({ start: '2026-12-10', end: '2027-12-09' });
    expect(periodFor('YEARLY', '2026-01-01')).toEqual({ start: '2026-01-01', end: '2026-12-31' });
    expect(periodFor('YEARLY', '2028-02-29')).toEqual({ start: '2028-02-29', end: '2029-02-27' });
  });
  it('rejects a malformed date', () => {
    expect(() => periodFor('MONTHLY', '10/12/2026')).toThrow('Invalid date');
  });
});

describe('invoiceLines', () => {
  it('plan + AI add-on (exit test 5)', () => {
    const lines = invoiceLines({ name: 'Growth', price: '2999' }, [{ name: 'AI Assistant', price: '799' }], null, 'MONTHLY');
    expect(lines.map((l) => [l.kind, l.description, l.amount.toFixed(2)])).toEqual([
      ['PLAN', 'Growth plan (monthly)', '2999.00'],
      ['ADDON', 'AI Assistant add-on (monthly)', '799.00'],
    ]);
    expect(invoiceSubtotal(lines).toFixed(2)).toBe('3798.00');
  });
  it('yearly wording and add-on quantity', () => {
    const lines = invoiceLines({ name: 'Pro', price: D(59990) }, [{ name: 'Screen pack', price: 4990, quantity: 3 }], null, 'YEARLY');
    expect(lines[0].description).toBe('Pro plan (yearly)');
    expect(lines[1].description).toBe('Screen pack add-on x 3 (yearly)');
    expect(lines[1].amount.toFixed(2)).toBe('14970.00');
  });
  it('rounds each line half-up to 2 dp', () => {
    const lines = invoiceLines({ name: 'X', price: '10.005' }, [{ name: 'Y', price: '0.125', quantity: 1 }], null, 'MONTHLY');
    expect(lines.map((l) => l.amount.toFixed(2))).toEqual(['10.01', '0.13']);
  });
  it('a percentage coupon is a negative line on the lines above, rounded', () => {
    const lines = invoiceLines({ name: 'Growth', price: '2999' }, [{ name: 'AI', price: '799' }], { code: 'LAUNCH10', percentOff: '10' }, 'MONTHLY');
    expect(lines[2]).toMatchObject({ kind: 'COUPON', description: 'Coupon LAUNCH10' });
    expect(lines[2].amount.toFixed(2)).toBe('-379.80');
    expect(invoiceSubtotal(lines).toFixed(2)).toBe('3418.20');
  });
  it('an amount coupon is a flat negative line, capped at what is billed', () => {
    const flat = invoiceLines({ name: 'Growth', price: '2999' }, [], { code: 'FLAT500', amountOff: 500 }, 'MONTHLY');
    expect(flat[1].amount.toFixed(2)).toBe('-500.00');
    const capped = invoiceLines({ name: 'Starter', price: '1499' }, [], { code: 'BIG', amountOff: 5000 }, 'MONTHLY');
    expect(capped[1].amount.toFixed(2)).toBe('-1499.00');
    expect(invoiceSubtotal(capped).toFixed(2)).toBe('0.00');
  });
  it('a percentage wins when a coupon has both; a coupon with nothing adds no line', () => {
    const both = invoiceLines({ name: 'G', price: '1000' }, [], { code: 'B', percentOff: '5', amountOff: '500' }, 'MONTHLY');
    expect(both[1].amount.toFixed(2)).toBe('-50.00');
    expect(invoiceLines({ name: 'G', price: '1000' }, [], { code: 'N' }, 'MONTHLY')).toHaveLength(1);
    expect(invoiceLines({ name: 'G', price: '1000' }, [], { code: 'N', percentOff: null, amountOff: null }, 'MONTHLY')).toHaveLength(1);
    expect(invoiceLines({ name: 'G', price: '1000' }, [], { code: 'Z', percentOff: 0 }, 'MONTHLY')).toHaveLength(1);
  });
  it('a custom plan without a price has no plan line', () => {
    const lines = invoiceLines({ name: 'Enterprise', price: null }, [{ name: 'AI', price: '799' }], null, 'MONTHLY');
    expect(lines.map((l) => l.kind)).toEqual(['ADDON']);
    expect(invoiceSubtotal([]).toFixed(2)).toBe('0.00');
  });
});

describe('proration', () => {
  it('Growth to Pro on the 20th of a 10 Dec to 9 Jan period: 21 of 31 days', () => {
    const p = proration('2999', '5999', '2026-12-10', '2027-01-09', '2026-12-20');
    expect(p.credit.toFixed(2)).toBe('2031.58'); // 2999 x 21 / 31
    expect(p.charge.toFixed(2)).toBe('4063.84'); // 5999 x 21 / 31
    expect(p.net.toFixed(2)).toBe('2032.26');
  });
  it('the change day counts: changing on the first day bills the whole period, on the last day one day', () => {
    expect(proration(100, 200, '2026-12-01', '2026-12-31', '2026-12-01').net.toFixed(2)).toBe('100.00');
    const last = proration(310, 620, '2026-12-01', '2026-12-31', '2026-12-31');
    expect(last.credit.toFixed(2)).toBe('10.00');
    expect(last.charge.toFixed(2)).toBe('20.00');
  });
  it('a change before the period uses it whole, after it uses none', () => {
    expect(proration(100, 200, '2026-12-01', '2026-12-31', '2026-11-15').net.toFixed(2)).toBe('100.00');
    const none = proration(100, 200, '2026-12-01', '2026-12-31', '2027-01-05');
    expect(none.credit.toFixed(2)).toBe('0.00');
    expect(none.charge.toFixed(2)).toBe('0.00');
    expect(none.net.toFixed(2)).toBe('0.00');
  });
  it('a downgrade gives a negative net', () => {
    expect(proration(200, 100, '2026-12-01', '2026-12-31', '2026-12-01').net.toFixed(2)).toBe('-100.00');
  });
  it('rounds half-up', () => {
    // 0.5 x 1 / 4 = 0.125 -> 0.13
    expect(proration('0.5', 0, '2026-12-01', '2026-12-04', '2026-12-04').credit.toFixed(2)).toBe('0.13');
  });
  it('accepts Dates (calendar day in UTC) and strings alike', () => {
    const p = proration(D(300), D(300), at('2026-12-01T00:00:00Z'), at('2026-12-30T00:00:00Z'), at('2026-12-16T18:00:00Z'));
    expect(p.credit.toFixed(2)).toBe('150.00');
    expect(p.net.toFixed(2)).toBe('0.00');
  });
});

describe('saasTax', () => {
  it('same state: 18 % as CGST + SGST', () => {
    const t = saasTax('3798', '33', '33');
    expect([t.cgst.toFixed(2), t.sgst.toFixed(2), t.igst.toFixed(2), t.total.toFixed(2)]).toEqual(['341.82', '341.82', '0.00', '4481.64']);
  });
  it('another state: all IGST', () => {
    const t = saasTax(D('3798'), '33', '27');
    expect([t.cgst.toFixed(2), t.sgst.toFixed(2), t.igst.toFixed(2), t.total.toFixed(2)]).toEqual(['0.00', '0.00', '683.64', '4481.64']);
  });
  it('no tenant state counts as the same state', () => {
    const t = saasTax(1000, '33', null);
    expect([t.cgst.toFixed(2), t.sgst.toFixed(2), t.total.toFixed(2)]).toEqual(['90.00', '90.00', '1180.00']);
  });
  it('rounds the tax half-up and gives the odd paisa to SGST', () => {
    const t = saasTax('0.25', '33', '33'); // 0.045 -> 0.05 -> 0.02 + 0.03
    expect([t.cgst.toFixed(2), t.sgst.toFixed(2), t.total.toFixed(2)]).toEqual(['0.02', '0.03', '0.30']);
  });
  it('a zero subtotal has no tax', () => {
    expect(saasTax(0, '33', '33').total.toFixed(2)).toBe('0.00');
  });
});

describe('financialYear', () => {
  it('April to March', () => {
    expect(financialYear('2026-04-01')).toBe('2026-27');
    expect(financialYear('2027-03-31')).toBe('2026-27');
    expect(financialYear('2026-03-31')).toBe('2025-26');
    expect(financialYear('2026-12-10')).toBe('2026-27');
    expect(financialYear('2099-04-01')).toBe('2099-00');
    expect(financialYear('2009-04-01')).toBe('2009-10');
  });
  it('reads a Date in IST', () => {
    expect(financialYear(at('2026-03-31T20:00:00Z'))).toBe('2026-27'); // 1 April 01:30 IST
    expect(financialYear(at('2026-03-31T10:00:00Z'))).toBe('2025-26');
    expect(financialYear(at('2026-12-10T00:00:00Z'))).toBe('2026-27');
  });
});

describe('mrr', () => {
  it('monthly as is, yearly divided by 12', () => {
    expect(mrr([{ cycle: 'MONTHLY', price: '2999' }, { cycle: 'YEARLY', price: '59990' }, { cycle: 'MONTHLY', price: D(0) }]).toFixed(2)).toBe('7998.17');
  });
  it('rounds once at the end', () => {
    expect(mrr([{ cycle: 'YEARLY', price: '10' }, { cycle: 'YEARLY', price: '10' }, { cycle: 'YEARLY', price: '10' }]).toFixed(2)).toBe('2.50');
  });
  it('is 0 for nothing', () => {
    expect(mrr([]).toFixed(2)).toBe('0.00');
  });
});

describe('usagePercent / creditsFor', () => {
  it('percent of the limit, rounded, uncapped; null for unlimited', () => {
    expect(usagePercent(0, 15)).toBe(0);
    expect(usagePercent(12, 15)).toBe(80);
    expect(usagePercent(1, 3)).toBe(33);
    expect(usagePercent(2, 3)).toBe(67);
    expect(usagePercent(18, 15)).toBe(120);
    expect(usagePercent(5, null)).toBeNull();
  });
  it('a limit of 0 is full once used', () => {
    expect(usagePercent(0, 0)).toBe(0);
    expect(usagePercent(3, 0)).toBe(100);
  });
  it('credits: 1 per started 2,000 input tokens + 1 per started 500 output tokens, at least 1', () => {
    expect(creditsFor(0, 0)).toBe(1);
    expect(creditsFor(100, 10)).toBe(2);
    expect(creditsFor(2000, 0)).toBe(1);
    expect(creditsFor(2001, 0)).toBe(2);
    expect(creditsFor(0, 500)).toBe(1);
    expect(creditsFor(0, 501)).toBe(2);
    expect(creditsFor(8000, 1000)).toBe(6);
    expect(creditsFor(-5, -5)).toBe(1);
    expect(creditsFor(NaN, NaN)).toBe(1);
  });
});

describe('consentAllows', () => {
  const sev = ['DEBUG', 'INFO', 'WARN', 'ERROR'] as const;
  const row = (level: 'OFF' | 'ERRORS_ONLY' | 'STANDARD' | 'FULL_DIAGNOSTIC', until: Date | null, source: 'API' | 'DEVICE' | 'CHECK' | 'CLIENT' = 'API') =>
    sev.map((s) => consentAllows(level, until, NOW, s, source));
  it('OFF stores nothing, even with a full window', () => {
    expect(row('OFF', null)).toEqual([false, false, false, false]);
    expect(row('OFF', at('2027-01-01T00:00:00Z'))).toEqual([false, false, false, false]);
  });
  it('ERRORS_ONLY stores errors from any source', () => {
    expect(row('ERRORS_ONLY', null)).toEqual([false, false, false, true]);
    expect(row('ERRORS_ONLY', null, 'DEVICE')).toEqual([false, false, false, true]);
  });
  it('STANDARD stores errors and warnings, plus INFO from devices and checks', () => {
    expect(row('STANDARD', null)).toEqual([false, false, true, true]);
    expect(row('STANDARD', null, 'CLIENT')).toEqual([false, false, true, true]);
    expect(row('STANDARD', null, 'DEVICE')).toEqual([false, true, true, true]);
    expect(row('STANDARD', null, 'CHECK')).toEqual([false, true, true, true]);
  });
  it('FULL_DIAGNOSTIC stores everything until fullUntil, then behaves as STANDARD', () => {
    expect(row('FULL_DIAGNOSTIC', at('2026-12-21T00:00:00Z'))).toEqual([true, true, true, true]);
    expect(row('FULL_DIAGNOSTIC', NOW)).toEqual([false, false, true, true]); // until is exclusive
    expect(row('FULL_DIAGNOSTIC', at('2026-12-19T00:00:00Z'))).toEqual([false, false, true, true]);
    expect(row('FULL_DIAGNOSTIC', null)).toEqual([false, false, true, true]);
  });
});

describe('fingerprint', () => {
  it('is 12 hex characters and stable', () => {
    expect(fingerprint('PRINT', 'PRINT_FAILED', 'Printer offline')).toMatch(/^[0-9a-f]{12}$/);
    expect(fingerprint('PRINT', 'PRINT_FAILED', 'Printer offline')).toBe(fingerprint('PRINT', 'PRINT_FAILED', 'Printer offline'));
  });
  it('ignores numbers, ids, case and extra spaces', () => {
    const a = fingerprint('PAYMENT', 'DECLINED', 'Order 1234 declined for 3f2c9d1a-1234-5678-9abc-0123456789ab at table 7');
    const b = fingerprint('PAYMENT', 'DECLINED', 'order  99 DECLINED for 00000000-0000-0000-0000-000000000000 at table 12');
    expect(a).toBe(b);
    expect(fingerprint('API', null, 'job deadbeef12345678 failed')).toBe(fingerprint('API', null, 'job cafebabe87654321 failed'));
  });
  it('differs by source, code and wording', () => {
    const base = fingerprint('PRINT', 'A', 'Printer offline');
    expect(fingerprint('DEVICE', 'A', 'Printer offline')).not.toBe(base);
    expect(fingerprint('PRINT', 'B', 'Printer offline')).not.toBe(base);
    expect(fingerprint('PRINT', 'A', 'Printer jammed')).not.toBe(base);
  });
  it('treats a missing code as empty', () => {
    expect(fingerprint('API', null, 'x')).toBe(fingerprint('API', undefined, 'x'));
    expect(fingerprint('API', null, 'x')).toBe(fingerprint('API', '', 'x'));
  });
});

describe('incidentFor', () => {
  it('P1 above 10 % errors with at least 20 requests', () => {
    expect(incidentFor({ requests: 100, errors: 11, failedPayments: 0 })).toBe('P1');
    expect(incidentFor({ requests: 20, errors: 3, failedPayments: 0 })).toBe('P1');
  });
  it('exactly 10 % is not enough, nor are too few requests', () => {
    expect(incidentFor({ requests: 100, errors: 10, failedPayments: 0 })).toBeNull();
    expect(incidentFor({ requests: 19, errors: 19, failedPayments: 0 })).toBeNull();
    expect(incidentFor({ requests: 0, errors: 0, failedPayments: 0 })).toBeNull();
  });
  it('P1 at 5 failed payments, whatever the error rate', () => {
    expect(incidentFor({ requests: 0, errors: 0, failedPayments: 5 })).toBe('P1');
    expect(incidentFor({ requests: 1000, errors: 0, failedPayments: 4 })).toBeNull();
  });
});

describe('forecast', () => {
  // 2026-12-07 is a Monday. `from` = Monday 2026-12-07: history is the 8 weeks 2026-10-12 .. 2026-12-06.
  const day = (date: string, net: number, covers: number, items: Record<string, number> = {}): ForecastDay => ({ date, net, covers, items });
  const addDays = (iso: string, n: number) => new Date(Date.parse(iso) + n * 86_400_000).toISOString().slice(0, 10);
  const FROM = '2026-12-07';
  /** One entry per day of the 56 days before FROM; net by weekday (Mon=1..Sun=0) times a per-half factor. */
  const build = (netByWeekday: number[], factorEarlier: number, factorRecent: number): ForecastDay[] => {
    const out: ForecastDay[] = [];
    for (let n = 56; n >= 1; n--) {
      const date = addDays(FROM, -n);
      const wd = new Date(Date.parse(date)).getUTCDay();
      const f = n > 28 ? factorEarlier : factorRecent;
      out.push(day(date, netByWeekday[wd] * f, Math.round((netByWeekday[wd] * f) / 1000), { burger: 4, mojito: 2 }));
    }
    return out;
  };
  const base = [20000, 10000, 10000, 12000, 15000, 30000, 40000]; // Sun..Sat

  it('flat history repeats the same-weekday mean for 7 days starting at `from`', () => {
    const f = forecast(build(base, 1, 1), FROM);
    expect(f.days.map((d) => d.date)).toEqual(['2026-12-07', '2026-12-08', '2026-12-09', '2026-12-10', '2026-12-11', '2026-12-12', '2026-12-13']);
    expect(f.days.map((d) => d.net)).toEqual([10000, 10000, 12000, 15000, 30000, 40000, 20000]);
    expect(f.days.map((d) => d.covers)).toEqual([10, 10, 12, 15, 30, 40, 20]);
  });
  it('applies the trend of the last 4 weeks over the 4 before', () => {
    const up = forecast(build(base, 1, 1.1), FROM);
    expect(up.days[0].net).toBe(11550); // mean of 8 Mondays 10500 x trend 1.1
  });
  it('clamps the trend to 0.8 .. 1.2', () => {
    const wild = forecast(build(base, 1, 3), FROM);
    // mean over 8 weeks with 4x1 and 4x3 = 2 x 10000, trend clamped to 1.2
    expect(wild.days[0].net).toBe(24000);
    const crash = forecast(build(base, 3, 1), FROM);
    expect(crash.days[0].net).toBe(16000); // mean 2 x 10000 x 0.8
  });
  it('without earlier sales the trend is 1', () => {
    const history = build(base, 0, 1);
    expect(forecast(history, FROM).days[0].net).toBe(5000); // 4 zero weeks + 4 weeks of 10000
  });
  it('days with no history give 0 and are skipped in the mean', () => {
    const history = [day('2026-12-02', 100, 10), day('2026-11-25', 300, 30)]; // two Wednesdays
    const f = forecast(history, FROM);
    expect(f.days.map((d) => [d.net, d.covers])).toEqual([[0, 0], [0, 0], [200, 20], [0, 0], [0, 0], [0, 0], [0, 0]]);
  });
  it('ignores history on or after `from` and before the 8-week window', () => {
    const history = [day('2026-12-07', 9999, 99), day('2026-12-06', 100, 10), day('2026-10-11', 9999, 99), day('2026-10-12', 100, 10)];
    const f = forecast(history, FROM);
    expect(f.days[6]).toEqual({ date: '2026-12-13', net: 100, covers: 10 }); // the Sunday 12-06
    expect(f.days[0]).toEqual({ date: '2026-12-07', net: 100, covers: 10 }); // the Monday 10-12
  });
  it('top items: 8-week total / 8 per week, x trend, biggest first, ties by id, top 5, zero left out', () => {
    const history = build(base, 1, 1).map((h, i) => ({
      ...h,
      items: { burger: 4, mojito: 2, aaa: 1, zzz: 1, c: 3, d: 3, e: 1, tiny: i === 0 ? 1 : 0 },
    }));
    const f = forecast(history, FROM);
    // per week: 7 days x qty
    expect(f.topItems).toEqual([
      { productId: 'burger', qty: 28 },
      { productId: 'c', qty: 21 },
      { productId: 'd', qty: 21 },
      { productId: 'mojito', qty: 14 },
      { productId: 'aaa', qty: 7 },
    ]);
  });
  it('accepts a Date for `from` and another number of days', () => {
    const f = forecast(build(base, 1, 1), new Date('2026-12-07T00:00:00Z'), 3);
    expect(f.days).toHaveLength(3);
    expect(f.topItems[0]).toEqual({ productId: 'burger', qty: 12 }); // 28 x 3 / 7
  });
  it('empty history gives zeros and no items', () => {
    const f = forecast([], FROM);
    expect(f.days).toHaveLength(7);
    expect(f.days.every((d) => d.net === 0 && d.covers === 0)).toBe(true);
    expect(f.topItems).toEqual([]);
  });
  it('rounds net to 2 dp and covers to whole numbers', () => {
    const history = [day('2026-12-02', 100.01, 3), day('2026-11-25', 100.02, 4)];
    const f = forecast(history, FROM);
    expect(f.days[2].net).toBe(100.02); // 100.015 rounds half up in floating point
    expect(f.days[2].covers).toBe(4); // 3.5
  });
});

describe('catalog constants', () => {
  it('has the 16 features, 4 plans and 6 add-ons of PLAN 2.2', () => {
    expect(FEATURE_CATALOG).toHaveLength(16);
    expect(DEFAULT_PLANS.map((p) => p.key)).toEqual(['starter', 'growth', 'pro', 'enterprise']);
    expect(DEFAULT_ADDONS.map((a) => a.key)).toEqual(['signage', 'ai_assistant', 'whatsapp_pack', 'screen_pack', 'aggregators', 'campaigns']);
    expect(FEATURE_CATALOG.filter((f) => f.core).map((f) => f.key)).toEqual(['pos']);
  });
  it('plan features and add-on features only use catalog keys', () => {
    const keys = new Set(FEATURE_CATALOG.map((f) => f.key));
    for (const p of DEFAULT_PLANS) for (const f of p.features) expect(keys.has(f.key)).toBe(true);
    for (const a of DEFAULT_ADDONS) for (const k of a.featureKeys) expect(keys.has(k)).toBe(true);
    for (const f of FEATURE_CATALOG) for (const d of f.dependsOn) expect(keys.has(d)).toBe(true);
  });
  it('every default plan has all six limits', () => {
    for (const p of DEFAULT_PLANS) expect(Object.keys(p.limits).sort()).toEqual(['ai_credits', 'outlets', 'screens', 'storage_gb', 'users', 'whatsapp_messages']);
  });
});
