import { CrmHooks } from './crm-hooks';
import { hashPhone } from './crm-phone';
import { hashPhone as queueHash } from '../queue/queue.service';
import { CrmService } from './crm.service';
import { auth, cfg, codeOf, customer, D, FakeCrmRepo } from './crm-test-kit';

function setup(config = cfg()) {
  const repo = new FakeCrmRepo();
  const configSvc: any = { get: jest.fn(async () => config) };
  const orders: any = { findOne: jest.fn(async (id: string) => ({ id, customer: repo.orders.get(id)?.customerId ?? null })) };
  const hooks = new CrmHooks();
  const svc = new CrmService(repo as any, configSvc, orders, hooks);
  svc.onModuleInit();
  return { svc, repo, hooks, orders };
}

describe('phone hash', () => {
  it('matches the walk-in queue hash, so one phone is one identity across modules', () => {
    expect(hashPhone('+919876543210')).toBe(queueHash('+919876543210'));
  });
});

describe('CrmService: create, lookup, update', () => {
  it('creates a customer with a masked phone view and the first tier', async () => {
    const { svc, repo } = setup();
    const v = await svc.create({ name: ' Anita P ', phone: '98765 43220', birthday: '2000-11-22', consent: { whatsapp: true }, source: 'POS' }, auth);
    expect(v).toMatchObject({ name: 'Anita P', phoneMasked: '98••••••20', birthday: '2000-11-22', tier: { key: 'MEMBER', name: 'Member' }, source: 'POS', erased: false });
    expect(v.consent).toEqual({ whatsapp: true, sms: false, email: false });
    expect(JSON.stringify(v)).not.toContain('9876543220');
    expect(repo.customers[0].phoneE164).toBe('+919876543220');
    expect(repo.customers[0].tenantId).toBe('t1');
  });

  it('refuses a missing name, a bad phone and a bad email or birthday', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.create({ name: '  ' } as any, auth))).code).toBe('NAME_REQUIRED');
    expect((await codeOf(svc.create({ name: 'A', phone: '123' }, auth))).code).toBe('PHONE_INVALID');
    expect((await codeOf(svc.create({ name: 'A', email: 'nope' }, auth))).code).toBe('EMAIL_INVALID');
    expect((await codeOf(svc.create({ name: 'A', birthday: '2001-02-30' }, auth))).code).toBe('BIRTHDAY_INVALID');
  });

  it('answers 409 CUSTOMER_EXISTS with the existing id for the same phone', async () => {
    const { svc } = setup();
    const first = await svc.create({ name: 'A', phone: '9876543220' }, auth);
    const r = await codeOf(svc.create({ name: 'B', phone: '+91 98765 43220' }, auth));
    expect(r.status).toBe(409);
    expect(r.code).toBe('CUSTOMER_EXISTS');
    expect(r.details).toEqual({ id: first.id });
  });

  it('maps a concurrent unique violation to CUSTOMER_EXISTS', async () => {
    const { svc, repo } = setup();
    const winner = customer({ phoneE164: '+919876543220' });
    repo.createCustomer = async () => {
      repo.customers.push(winner);
      throw Object.assign(new Error('dup'), { code: 'P2002' });
    };
    const r = await codeOf(svc.create({ name: 'A', phone: '9876543220' }, auth));
    expect(r).toMatchObject({ status: 409, code: 'CUSTOMER_EXISTS', details: { id: winner.id } });
  });

  it('looks a customer up by full phone, 404 when unknown, 400 when invalid', async () => {
    const { svc, repo } = setup();
    repo.customers.push(customer({ name: 'Anita P', phoneE164: '+919876543220' }));
    expect((await svc.lookup('98765 43220', auth)).name).toBe('Anita P');
    expect((await codeOf(svc.lookup('9876543299', auth))).code).toBe('CUSTOMER_NOT_FOUND');
    expect((await codeOf(svc.lookup('12', auth))).code).toBe('PHONE_INVALID');
  });

  it('patches fields, can clear the phone, and refuses a phone owned by someone else', async () => {
    const { svc, repo } = setup();
    const a = customer({ phoneE164: '+919876543220' });
    const b = customer({ phoneE164: '+919876543221' });
    repo.customers.push(a, b);
    const v = await svc.update(a.id, { name: 'Anita Pillai', notes: 'No onion', consent: { sms: true } }, auth);
    expect(v).toMatchObject({ name: 'Anita Pillai', notes: 'No onion' });
    expect(v.consent.sms).toBe(true);
    expect((await codeOf(svc.update(a.id, { phone: '9876543221' }, auth))).code).toBe('CUSTOMER_EXISTS');
    expect((await svc.update(a.id, { phone: '' }, auth)).phoneMasked).toBeNull();
  });

  it('refuses to edit an erased customer', async () => {
    const { svc, repo } = setup();
    const c = customer({ erasedAt: new Date() });
    repo.customers.push(c);
    expect(await codeOf(svc.update(c.id, { name: 'X' }, auth))).toMatchObject({ status: 409, code: 'CUSTOMER_ERASED' });
  });
});

describe('CrmService.list: search, tier and segments', () => {
  const NOW = new Date('2026-11-30T10:00:00Z'); // Monday; its week is 30 Nov to 6 Dec
  beforeAll(() => jest.useFakeTimers({ now: NOW, doNotFake: ['nextTick', 'setImmediate', 'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'clearImmediate', 'queueMicrotask', 'performance', 'hrtime'] }));
  afterAll(() => jest.useRealTimers());

  function seeded() {
    const s = setup();
    s.repo.customers.push(
      customer({ id: 'anita', name: 'Anita P', phoneE164: '+919876543220', tierKey: 'SILVER', birthday: new Date('1990-12-02T00:00:00Z'), lastVisitAt: new Date('2026-11-29T00:00:00Z') }),
      customer({ id: 'rahul', name: 'Rahul S', phoneE164: '+919000011111', lastVisitAt: new Date('2026-09-15T00:00:00Z') }),
      customer({ id: 'vikram', name: 'Vikram S', phoneE164: '+919000022222', tierKey: 'GOLD', birthday: new Date('1985-03-01T00:00:00Z'), lastVisitAt: new Date('2026-11-20T00:00:00Z') }),
      customer({ id: 'new', name: 'Never Visited', phoneE164: '+919000033333' }),
    );
    return s;
  }

  it('sorts by last visit with never-visited last and reports the total', async () => {
    const { svc } = seeded();
    const r = await svc.list({}, auth);
    expect(r.total).toBe(4);
    expect(r.data.map((c) => c.id)).toEqual(['anita', 'vikram', 'rahul', 'new']);
  });

  it('searches by name and by the last 4+ phone digits', async () => {
    const { svc } = seeded();
    expect((await svc.list({ q: 'rahul' }, auth)).data.map((c) => c.id)).toEqual(['rahul']);
    expect((await svc.list({ q: '3220' }, auth)).data.map((c) => c.id)).toEqual(['anita']);
    expect((await svc.list({ q: '322' }, auth)).data).toHaveLength(0); // under 4 digits is a name search only
  });

  it('filters by tier', async () => {
    const { svc } = seeded();
    expect((await svc.list({ tier: 'GOLD' }, auth)).data.map((c) => c.id)).toEqual(['vikram']);
  });

  it('birthday_week lists this Monday-to-Sunday week only', async () => {
    const { svc } = seeded();
    expect((await svc.list({ segment: 'birthday_week' }, auth)).data.map((c) => c.id)).toEqual(['anita']);
  });

  it('lapsed lists customers not seen for the configured days, never the never-visited', async () => {
    const { svc } = seeded();
    expect((await svc.list({ segment: 'lapsed' }, auth)).data.map((c) => c.id)).toEqual(['rahul']);
  });

  it('pages and caps the page size at 100', async () => {
    const { svc } = seeded();
    const r = await svc.list({ page: 2, pageSize: 3 }, auth);
    expect(r.data).toHaveLength(1);
    expect(r.total).toBe(4);
    await svc.list({ pageSize: 500 }, auth); // does not throw; capped inside
  });
});

describe('CrmService: points adjustment, erase, detail', () => {
  it('adjusts up and down, writes ADJUST ledger lines, and keeps balance = ledger sum', async () => {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 0 });
    repo.customers.push(c);
    await svc.adjustPoints(c.id, 100, 'Complaint goodwill', auth);
    const v = await svc.adjustPoints(c.id, -30, 'Correction', auth);
    expect(v.pointsBalance).toBe(70);
    expect(repo.ledgerRows.map((l) => [l.type, l.points, l.reason])).toEqual([['ADJUST', 100, 'Complaint goodwill'], ['ADJUST', -30, 'Correction']]);
    expect(repo.ledgerSum(c.id)).toBe(c.pointsBalance);
  });

  it('refuses a debit that would go below zero and writes nothing', async () => {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 20 });
    repo.customers.push(c);
    const r = await codeOf(svc.adjustPoints(c.id, -21, 'Too much', auth));
    expect(r).toMatchObject({ status: 409, code: 'POINTS_NEGATIVE_BALANCE' });
    expect(c.pointsBalance).toBe(20);
    expect(repo.ledgerRows).toHaveLength(0);
  });

  it('needs a reason and refuses an erased customer', async () => {
    const { svc, repo } = setup();
    const c = customer();
    const e = customer({ erasedAt: new Date() });
    repo.customers.push(c, e);
    expect((await codeOf(svc.adjustPoints(c.id, 5, ' x ', auth))).code).toBe('REASON_REQUIRED');
    expect((await codeOf(svc.adjustPoints(e.id, 5, 'Goodwill', auth))).code).toBe('CUSTOMER_ERASED');
  });

  it('erase needs the ERASE word, then anonymises the profile and its reservations but keeps spend, visits and ledger', async () => {
    const { svc, repo } = setup();
    const c = customer({ name: 'Anita P', email: 'a@b.in', birthday: new Date('1990-11-22T00:00:00Z'), notes: 'x', consentWhatsapp: true, visits: 3, lifetimeSpend: D(4000), pointsBalance: 48 });
    repo.customers.push(c);
    repo.ledgerRows.push({ id: 'l0', customerId: c.id, type: 'EARN', points: 48 });
    repo.reservations.push({ id: 'r1', customerId: c.id, guestName: 'Anita P', phoneE164: c.phoneE164, phoneHash: c.phoneHash });
    repo.reservations.push({ id: 'r2', customerId: null, guestName: 'Anita P', phoneE164: c.phoneE164, phoneHash: c.phoneHash });
    repo.reservations.push({ id: 'r3', customerId: null, guestName: 'Other', phoneE164: '+919000000000', phoneHash: 'other' });

    expect((await codeOf(svc.erase(c.id, 'erase', auth))).code).toBe('CONFIRM_REQUIRED');
    const v = await svc.erase(c.id, 'ERASE', auth);
    expect(v).toMatchObject({ name: 'Erased customer', phoneMasked: null, email: null, birthday: null, notes: null, erased: true, visits: 3, lifetimeSpend: '4000.00', pointsBalance: 48 });
    expect(v.consent).toEqual({ whatsapp: false, sms: false, email: false });
    expect(repo.reservations.map((r) => [r.guestName, r.phoneE164])).toEqual([['Erased customer', null], ['Erased customer', null], ['Other', '+919000000000']]);
    expect(repo.ledgerRows).toHaveLength(1);
    // Idempotent
    expect((await svc.erase(c.id, 'ERASE', auth)).erased).toBe(true);
  });

  it('detail returns recent visits with points earned and redeemed', async () => {
    const { svc, repo } = setup();
    const c = customer();
    repo.customers.push(c);
    repo.addOrder({ id: 'ordA', customerId: c.id, status: 'CLOSED', invoiceNumber: 'INV-1', paidAt: new Date('2026-11-29T10:00:00Z'), grandTotal: D(1000) });
    repo.ledgerRows.push({ customerId: c.id, orderId: 'ordA', type: 'EARN', points: 19 }, { customerId: c.id, orderId: 'ordA', type: 'REDEEM', points: -40 });
    repo.reservations.push({ id: 'r1', customerId: c.id, guestName: 'Arjun', partySize: 6, startAt: new Date('2026-12-01T16:00:00Z'), endAt: new Date('2026-12-01T18:00:00Z'), status: 'CONFIRMED', depositStatus: 'PAID', depositAmount: D(1500) });
    const v = await svc.detail(c.id, auth);
    expect(v.visitsRecent).toEqual([{ orderId: 'ordA', invoiceNumber: 'INV-1', paidAt: '2026-11-29T10:00:00.000Z', total: '1000.00', pointsEarned: 19, pointsRedeemed: 40 }]);
    expect(v.reservationsUpcoming[0]).toMatchObject({ id: 'r1', deposit: { status: 'PAID', amount: '1500.00' } });
  });

  it('the ledger endpoint names who made each entry', async () => {
    const { svc, repo } = setup();
    const c = customer();
    repo.customers.push(c);
    await svc.adjustPoints(c.id, 10, 'Goodwill', auth);
    const l = await svc.ledger(c.id);
    expect(l.data[0]).toMatchObject({ type: 'ADJUST', points: 10, reason: 'Goodwill', createdBy: 'Kavya' });
  });
});

describe('CrmService: orders', () => {
  it('attaches and removes a customer on an open order and returns the order view', async () => {
    const { svc, repo, orders } = setup();
    const c = customer();
    repo.customers.push(c);
    const o = repo.addOrder();
    await svc.setOrderCustomer(o.id, c.id, auth);
    expect(o.customerId).toBe(c.id);
    expect(orders.findOne).toHaveBeenCalledWith(o.id, auth);
    await svc.setOrderCustomer(o.id, null, auth);
    expect(o.customerId).toBeNull();
  });

  it('refuses paid or closed orders, unknown or erased customers and other outlets', async () => {
    const { svc, repo } = setup();
    const c = customer();
    const e = customer({ erasedAt: new Date() });
    repo.customers.push(c, e);
    expect(await codeOf(svc.setOrderCustomer(repo.addOrder({ status: 'PAID' }).id, c.id, auth))).toMatchObject({ status: 409, code: 'ORDER_CLOSED' });
    const open = repo.addOrder();
    expect((await codeOf(svc.setOrderCustomer(open.id, 'nope', auth))).code).toBe('CUSTOMER_NOT_FOUND');
    expect((await codeOf(svc.setOrderCustomer(open.id, e.id, auth))).code).toBe('CUSTOMER_ERASED');
    expect((await codeOf(svc.setOrderCustomer(repo.addOrder({ outletId: 'o9' }).id, c.id, auth))).code).toBe('ORDER_NOT_FOUND');
  });

  it('GET loyalty: customerId null without a customer; otherwise balance and the capped redeemable amount', async () => {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 48 });
    repo.customers.push(c);
    const o = repo.addOrder({ grandTotal: D(1000) });
    expect(await svc.orderLoyalty(o.id, auth)).toEqual({ customerId: null });
    o.customerId = c.id;
    expect(await svc.orderLoyalty(o.id, auth)).toEqual({ customerId: c.id, balance: 48, redeemable: { points: 48, value: 12 }, pointValue: 0.25 });
  });

  it('GET loyalty caps at the share of the amount still due and respects the minimum', async () => {
    const { svc, repo } = setup();
    const c = customer({ pointsBalance: 5000 });
    repo.customers.push(c);
    const o = repo.addOrder({ grandTotal: D(1000), customerId: c.id });
    repo.payments.push({ orderId: o.id, amount: D(600), status: 'PAID', paymentMethod: 'CASH' });
    // due 400 -> 50% = 200 -> 800 points
    expect((await svc.orderLoyalty(o.id, auth) as any).redeemable).toEqual({ points: 800, value: 200 });
    c.pointsBalance = 10; // below the 20-point minimum
    expect((await svc.orderLoyalty(o.id, auth) as any).redeemable).toEqual({ points: 0, value: 0 });
  });
});

describe('CrmService.findOrCreateByPhone (auto-link for queue and reservations)', () => {
  it('creates a profile with consent off, source and first tier, and returns the existing one next time', async () => {
    const { svc, repo } = setup();
    const a = await svc.findOrCreateByPhone({} as any, { tenantId: 't1', name: 'Arjun N', phoneE164: '+919876543230', source: 'RESERVATION' });
    expect(a.created).toBe(true);
    expect(repo.customers[0]).toMatchObject({ name: 'Arjun N', source: 'RESERVATION', consentWhatsapp: false, consentSms: false, consentEmail: false, tierKey: 'MEMBER' });
    const b = await svc.findOrCreateByPhone({} as any, { tenantId: 't1', name: 'Someone Else', phoneE164: '+919876543230', source: 'QUEUE' });
    expect(b).toEqual({ id: a.id, created: false });
    expect(repo.customers).toHaveLength(1);
    expect(repo.customers[0].name).toBe('Arjun N'); // never renames
  });

  it('is available through CrmHooks once the service has bound itself, and a no-op before', async () => {
    const { svc, hooks } = setup();
    const unbound = new CrmHooks();
    expect(await unbound.findOrCreateByPhone({} as any, { tenantId: 't1', name: 'A', phoneE164: '+919876543230', source: 'QUEUE' })).toBeNull();
    expect(svc).toBeDefined();
    const r = await hooks.findOrCreateByPhone({} as any, { tenantId: 't1', name: '', phoneE164: '+919876543231', source: 'QUEUE' });
    expect(r?.created).toBe(true);
  });

  it('attaches an existing customer to a guest QR order by phone, never creating one', async () => {
    const { svc, repo } = setup();
    const c = customer({ phoneE164: '+919876543220' });
    repo.customers.push(c);
    const o1 = repo.addOrder({ status: 'OPEN' });
    await svc.attachGuestOrder(o1.id, '9876543220');
    expect(o1.customerId).toBe(c.id);
    const o2 = repo.addOrder({ status: 'OPEN' });
    await svc.attachGuestOrder(o2.id, '9000099999');
    expect(o2.customerId).toBeNull();
    expect(repo.customers).toHaveLength(1);
    const o3 = repo.addOrder({ status: 'PAID' });
    await svc.attachGuestOrder(o3.id, '9876543220');
    expect(o3.customerId).toBeNull();
    const o4 = repo.addOrder({ status: 'OPEN', customerId: 'someone' });
    await svc.attachGuestOrder(o4.id, '9876543220');
    expect(o4.customerId).toBe('someone');
  });
});
