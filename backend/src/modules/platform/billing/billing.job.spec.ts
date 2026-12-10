import { day, FakeBillingRepo, FakeTenantsRepo, fakeAudit, fakeHooks, fakeNotifier, GROWTH_1, PRO_1, ENT_1, AI_ADDON, config, Store, subscription } from '../platform-test-kit';
import { BillingJob } from './billing.job';
import { BillingService } from './billing.service';
import { InvoiceIssuer } from './invoice-issuer.service';
import { SubscriptionChangeService } from '../tenants/subscription-change.service';

function setup() {
  const store = new Store();
  const tenants: any = new FakeTenantsRepo(store);
  const billing: any = new FakeBillingRepo(store);
  const issuer = new InvoiceIssuer(billing, config());
  const notifier = fakeNotifier();
  const audit = fakeAudit();
  const hooks = fakeHooks();
  const job = new BillingJob(billing, tenants, issuer, notifier, audit, hooks);
  const svc = new BillingService(billing, tenants, notifier, audit, hooks);
  const changes = new SubscriptionChangeService(tenants, issuer, notifier, audit, hooks);
  return { store, job, svc, changes, notifier, audit, hooks };
}

const at = (iso: string) => new Date(iso);

describe('renewal', () => {
  it('issues SAAS/2026-27/0001 at period end + 1, 18 % GST, due in 7 days, and rolls the period (idempotent)', async () => {
    const s = setup();
    s.store.invoices.push({ number: 'SAAS/2026-27/DEMO-PAST-DUE', tenantId: 'x', status: 'PAID', dueAt: day('2026-12-01') });
    s.store.subs = [subscription()];
    expect((await s.job.runOnce(at('2027-01-09T10:00:00Z'))).renewed).toBe(0); // still inside the period (ends 9 Jan)
    const pass = await s.job.runOnce(at('2027-01-10T06:00:00Z'));
    expect(pass).toMatchObject({ renewed: 1, invoices: ['SAAS/2026-27/0001'] });
    const inv = s.store.invoices.find((i) => i.number === 'SAAS/2026-27/0001');
    expect(inv.subtotal.toFixed(2)).toBe('2999.00');
    expect(inv.cgst.toFixed(2)).toBe('269.91');
    expect(inv.sgst.toFixed(2)).toBe('269.91');
    expect(inv.total.toFixed(2)).toBe('3538.82');
    expect(inv.dueAt).toEqual(at('2027-01-17T06:00:00Z'));
    expect(s.store.subs[0].currentPeriodStart).toEqual(day('2027-01-10'));
    expect(s.store.subs[0].currentPeriodEnd).toEqual(day('2027-02-09'));
    expect((await s.job.runOnce(at('2027-01-10T08:00:00Z'))).renewed).toBe(0);
    expect((await s.job.runOnce(at('2027-02-10T06:00:00Z'))).invoices).toEqual(['SAAS/2026-27/0002']);
  });

  it('applies a pending plan and cycle, counts a coupon down and bills nothing for Enterprise at price 0', async () => {
    const s = setup();
    s.store.coupons = [{ id: 'c1', code: 'WELCOME', percentOff: '10.00', amountOff: null, cycles: 1 }];
    s.store.subs = [
      subscription({ pendingPlanId: PRO_1.id, couponId: 'c1', couponCyclesLeft: 1 }),
      subscription({ id: 's2', tenantId: 't2', planId: ENT_1.id, plan: ENT_1, customPrice: '0.00' }),
    ];
    const pass = await s.job.runOnce(at('2027-01-10T06:00:00Z'));
    expect(pass.renewed).toBe(2);
    expect(pass.invoices).toEqual(['SAAS/2026-27/0001']);
    const inv = s.store.invoices[0];
    expect(inv.lines.map((l: any) => [l.kind, l.amount])).toEqual([['PLAN', '5999.00'], ['COUPON', '-599.90']]);
    expect(s.store.subs[0]).toMatchObject({ planId: PRO_1.id, pendingPlanId: null, couponId: null, couponCyclesLeft: 0 });
  });

  it('turns an expired trial READ_ONLY once and never bills it', async () => {
    const s = setup();
    s.store.subs = [subscription({ status: 'TRIAL', trialEndsAt: at('2026-12-18T00:00:00Z'), currentPeriodEnd: day('2026-12-18') })];
    expect((await s.job.runOnce(at('2026-12-17T10:00:00Z'))).trialsExpired).toBe(0);
    expect((await s.job.runOnce(at('2026-12-19T10:00:00Z'))).trialsExpired).toBe(1);
    expect(s.store.subs[0].status).toBe('READ_ONLY');
    await s.job.runOnce(at('2027-03-01T10:00:00Z'));
    expect(s.store.invoices).toHaveLength(0);
    expect(s.store.subs[0].status).toBe('READ_ONLY');
  });
});

describe('dunning with a test clock', () => {
  it('walks ACTIVE -> PAST_DUE (+1) -> GRACE (+7) -> READ_ONLY (+14) -> SUSPENDED (+30) with alerts at the last two', async () => {
    const s = setup();
    s.store.subs = [subscription({ currentPeriodEnd: day('2027-12-31') })];
    s.store.invoices.push({ id: 'i1', number: 'SAAS/2026-27/0001', tenantId: 't1', status: 'ISSUED', dueAt: at('2026-12-17T00:00:00Z'), total: '3538.82' });
    const status = async (iso: string) => (await s.job.runOnce(at(iso)), s.store.subs[0].status);
    expect(await status('2026-12-17T12:00:00Z')).toBe('ACTIVE');
    expect(await status('2026-12-18T00:00:00Z')).toBe('PAST_DUE');
    expect(s.store.invoices[0].status).toBe('OVERDUE');
    expect(await status('2026-12-24T00:00:00Z')).toBe('GRACE');
    expect(s.hooks.raiseAlert).not.toHaveBeenCalled();
    expect(await status('2026-12-31T00:00:00Z')).toBe('READ_ONLY');
    expect(s.hooks.raiseAlert).toHaveBeenCalledWith(expect.objectContaining({ kind: 'DUNNING', severity: 'P2', tenantId: 't1' }));
    expect(await status('2027-01-16T00:00:00Z')).toBe('SUSPENDED');
    expect(s.hooks.raiseAlert).toHaveBeenLastCalledWith(expect.objectContaining({ kind: 'DUNNING', severity: 'P1' }));
    expect(s.hooks.invalidate).toHaveBeenCalledWith('t1');
  });

  it('a recorded payment (UTR) makes the invoice PAID and the subscription ACTIVE again; a manual suspension is not revived by the job', async () => {
    const s = setup();
    s.store.subs = [subscription({ status: 'READ_ONLY', currentPeriodEnd: day('2027-12-31') })];
    s.store.invoices.push({ id: 'i1', number: 'SAAS/2026-27/0001', tenantId: 't1', status: 'OVERDUE', dueAt: at('2026-12-01T00:00:00Z'), total: '3538.82', subtotal: '2999', cgst: '0', sgst: '0', igst: '0', lines: [], periodStart: day('2026-12-01'), periodEnd: day('2026-12-31'), issuedAt: day('2026-11-24') });
    const out = await s.svc.recordPayment('i1', { paidAt: '2026-12-20', method: 'UPI', reference: 'UTR123' }, { id: 'u1' });
    expect(out).toMatchObject({ status: 'PAID', paymentRef: 'UTR123', paymentMethod: 'UPI' });
    expect(s.store.subs[0].status).toBe('ACTIVE');
    await expect(s.svc.recordPayment('i1', { paidAt: '2026-12-20', method: 'UPI', reference: 'again' }, { id: 'u1' })).rejects.toMatchObject({ status: 409 });

    s.store.subs[0].status = 'SUSPENDED'; // manual suspend, nothing unpaid
    await s.job.runOnce(at('2026-12-25T00:00:00Z'));
    expect(s.store.subs[0].status).toBe('SUSPENDED');
  });
});

describe('subscription changes', () => {
  it('upgrade to Pro on the 20th: proration invoice with the Growth credit line, net 2032.26, GST 18 %', async () => {
    const s = setup();
    s.store.subs = [subscription()];
    s.changes.clock = () => at('2026-12-20T06:00:00Z');
    const out = await s.changes.apply('t1', { planKey: 'pro', effective: 'NOW' }, { id: 'u1' });
    expect(out.invoice).toMatchObject({ number: 'SAAS/2026-27/0001' });
    const inv = s.store.invoices[0];
    expect(inv.lines.map((l: any) => [l.kind, l.amount])).toEqual([['PRORATION_CREDIT', '-2031.58'], ['PRORATION_CHARGE', '4063.84']]);
    expect(inv.lines[0].description).toContain('21 of 31 days');
    expect(inv.subtotal.toFixed(2)).toBe('2032.26');
    expect(inv.total.toFixed(2)).toBe('2398.07');
    expect(s.store.subs[0]).toMatchObject({ planId: PRO_1.id, pendingPlanId: null });
    expect(s.hooks.invalidate).toHaveBeenCalledWith('t1');
  });

  it('a downgrade waits for renewal (pendingPlanId) and bills nothing', async () => {
    const s = setup();
    s.store.plans.push({ ...GROWTH_1, id: 'p-s1', key: 'starter', name: 'Starter', priceMonthly: '1499.00', priceYearly: '14990.00' });
    s.store.subs = [subscription()];
    s.changes.clock = () => at('2026-12-20T06:00:00Z');
    const out = await s.changes.apply('t1', { planKey: 'starter', effective: 'NOW' }, { id: 'u1' });
    expect(out.invoice).toBeNull();
    expect(s.store.subs[0]).toMatchObject({ planId: GROWTH_1.id, pendingPlanId: 'p-s1' });
  });

  it('a trial with a cycle converts to paid today: ACTIVE, first invoice 0001 with plan + AI add-on', async () => {
    const s = setup();
    s.store.subs = [subscription({ status: 'TRIAL', trialEndsAt: at('2026-12-31T00:00:00Z'), currentPeriodStart: day('2026-12-01'), currentPeriodEnd: day('2026-12-31') })];
    s.changes.clock = () => at('2026-12-10T06:00:00Z');
    const out = await s.changes.apply('t1', { cycle: 'MONTHLY', addons: [{ key: 'ai_assistant', quantity: 1 }], effective: 'NOW' }, { id: 'u1' });
    expect(out.invoice).toMatchObject({ number: 'SAAS/2026-27/0001' });
    const inv = s.store.invoices[0];
    expect(inv.lines.map((l: any) => l.kind)).toEqual(['PLAN', 'ADDON']);
    expect(inv.subtotal.toFixed(2)).toBe('3798.00');
    expect(inv.total.toFixed(2)).toBe('4481.64');
    expect(s.store.subs[0]).toMatchObject({ status: 'ACTIVE', trialEndsAt: null, currentPeriodStart: day('2026-12-10'), currentPeriodEnd: day('2027-01-09') });
    expect(s.audit.log).toHaveBeenCalledWith(expect.objectContaining({ action: 'TRIAL_CONVERTED' }));
  });
});
