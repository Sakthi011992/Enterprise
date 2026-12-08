import {
  errorPct,
  invoiceNumber,
  limitFor,
  monthKeys,
  mrrHistory,
  nextInvoiceSeq,
  pctChange,
  periodDays,
  planRank,
  rollbackStage,
  shouldRollback,
  slugify,
  subscriptionPrice,
} from './platform-math';

const d = (iso: string) => new Date(`${iso}T00:00:00.000Z`);
const inv = (tenantId: string, start: string, end: string, lines: any[], status = 'PAID') => ({ tenantId, status, periodStart: d(start), periodEnd: d(end), lines });

describe('revenue math', () => {
  it('MRR history: monthly invoices count in their month, a yearly one 1/12 in each of its 12 months, prorations and void are ignored', () => {
    const keys = monthKeys('2026-12-15', 3);
    expect(keys).toEqual(['2026-10', '2026-11', '2026-12']);
    const h = mrrHistory(
      [
        inv('t1', '2026-11-10', '2026-12-09', [{ kind: 'PLAN', amount: '2999.00' }]),
        inv('t1', '2026-12-10', '2027-01-09', [{ kind: 'PLAN', amount: '2999.00' }, { kind: 'ADDON', amount: '799.00' }, { kind: 'COUPON', amount: '-379.80' }]),
        inv('t2', '2026-10-01', '2027-09-30', [{ kind: 'PLAN', amount: '59990.00' }]),
        inv('t1', '2026-12-20', '2027-01-09', [{ kind: 'PRORATION_CREDIT', amount: '-2031.58' }, { kind: 'PRORATION_CHARGE', amount: '4063.84' }]),
        inv('t3', '2026-12-01', '2026-12-31', [{ kind: 'PLAN', amount: '1499.00' }], 'VOID'),
      ],
      keys,
    );
    expect(h.get('2026-10')).toEqual({ mrr: expect.anything(), payers: 1 });
    expect(h.get('2026-10')!.mrr.toFixed(2)).toBe('4999.17'); // 59990 / 12
    expect(h.get('2026-11')!.mrr.toFixed(2)).toBe('7998.17'); // 2999 + 4999.17
    expect(h.get('2026-12')!.mrr.toFixed(2)).toBe('8417.37'); // 2999 + 799 - 379.80 + 4999.17
    expect(h.get('2026-12')!.payers).toBe(2);
  });

  it('percent change, 1 dp, 0 without a previous value', () => {
    expect(pctChange(1100, 1000)).toBe(10);
    expect(pctChange('8417.37', '7998.17')).toBe(5.2);
    expect(pctChange(100, 0)).toBe(0);
  });

  it('subscription price: plan or custom price plus add-ons for the cycle', () => {
    const sub: any = { cycle: 'MONTHLY', customPrice: null, plan: { priceMonthly: '2999.00', priceYearly: '29990.00' }, addons: [{ quantity: 2, addon: { priceMonthly: '999.00', priceYearly: '9990.00' } }] };
    expect(subscriptionPrice(sub).toFixed(2)).toBe('4997.00');
    expect(subscriptionPrice({ ...sub, cycle: 'YEARLY' }).toFixed(2)).toBe('49970.00');
    expect(subscriptionPrice({ ...sub, customPrice: '0', addons: [] }).toFixed(2)).toBe('0.00');
    expect(planRank(null)).toBe(Infinity);
  });
});

describe('invoice numbering', () => {
  it('next sequence per financial year, ignoring non-numeric demo numbers', () => {
    expect(nextInvoiceSeq(['SAAS/2026-27/DEMO-PAST-DUE'], '2026-27')).toBe(1);
    expect(nextInvoiceSeq(['SAAS/2026-27/0001', 'SAAS/2026-27/0007', 'SAAS/2025-26/0100'], '2026-27')).toBe(8);
    expect(invoiceNumber('2026-27', 1)).toBe('SAAS/2026-27/0001');
    expect(invoiceNumber('2026-27', 12345)).toBe('SAAS/2026-27/12345');
  });
});

describe('flag rules', () => {
  it('error percentage, minimum events, strictly above threshold, rollback stage', () => {
    expect(errorPct(1, 3)).toBe(33.33);
    expect(errorPct(0, 0)).toBeNull();
    expect(shouldRollback({ errors: 3, total: 100 }, 2)).toBe(true);
    expect(shouldRollback({ errors: 2, total: 100 }, 2)).toBe(false);
    expect(shouldRollback({ errors: 49, total: 49 }, 2)).toBe(false);
    expect(rollbackStage('BETA', 'INTERNAL')).toBe('INTERNAL');
    expect(rollbackStage('PERCENT_25', 'BETA')).toBe('BETA');
    expect(rollbackStage('PERCENT_25', 'ALL')).toBe('INTERNAL');
    expect(rollbackStage('BETA', null)).toBe('INTERNAL');
  });
});

describe('misc', () => {
  it('period days count the change day', () => {
    expect(periodDays('2026-12-10', '2027-01-09', '2026-12-20')).toEqual({ left: 21, total: 31 });
    expect(periodDays('2026-12-10', '2027-01-09', '2026-11-01')).toEqual({ left: 31, total: 31 });
  });
  it('limits: override wins, unlimited stays unlimited, add-on deltas add up', () => {
    const plan = [{ key: 'ai_credits', value: 0 }, { key: 'users', value: null }];
    const addons = [{ quantity: 2, limitDeltas: { ai_credits: 500 } }];
    expect(limitFor('ai_credits', plan, addons, [])).toBe(1000);
    expect(limitFor('users', plan, addons, [])).toBeNull();
    expect(limitFor('ai_credits', plan, addons, [{ key: 'ai_credits', value: 50 }])).toBe(50);
    expect(limitFor('screens', plan, addons, [])).toBe(0);
  });
  it('slugify', () => {
    expect(slugify('Hop House!')).toBe('hop-house');
    expect(slugify('!!!')).toBe('tenant');
  });
});
