import { JwtService } from '@nestjs/jwt';
import { Prisma } from '@prisma/client';
import { OnlineHooks } from '../online-hooks';
import { OnlineOtpStore } from './online-otp.store';
import { OnlinePublicService } from './online-public.service';
import { OnlineRateLimiter } from './online-rate-limiter';
import { OnlineTokenService } from './online-token.service';
import { codeOf, D, FakeOnlineRepo, NIGHT, NOW, ownChannel } from './online-public-test-kit';

const IP = '1.1.1.1';
const PHONE = '98765 43210';
const E164 = '+919876543210';

function setup() {
  const repo = new FakeOnlineRepo();
  const limiter = new OnlineRateLimiter();
  const otps = new OnlineOtpStore();
  const tokens = new OnlineTokenService(new JwtService({}), { get: (k: string) => (k === 'GUEST_JWT_SECRET' ? 'test-secret' : undefined) } as any);
  const messenger = { sendOtp: jest.fn(async () => undefined), sendUpdate: jest.fn(async () => undefined) };
  const notices = { notify: jest.fn(async () => ['u1']) };
  const realtime = { publish: jest.fn() };
  const hooks = new OnlineHooks();
  const onPlaced = jest.fn(async () => undefined);
  const notify = jest.fn(async () => undefined);
  hooks.bindOnPlaced(onPlaced);
  hooks.bindNotifier({ notify });
  const crm = { findOrCreateByPhone: jest.fn(async () => ({ id: 'cust1', created: true })) };
  const svc = new OnlinePublicService(repo as any, limiter, otps, tokens, messenger as any, notices as any, realtime as any, hooks, crm as any);
  svc.now = () => NOW;
  limiter.now = () => NOW.getTime();
  otps.now = () => NOW.getTime();
  return { svc, repo, limiter, otps, tokens, messenger, notices, realtime, hooks, onPlaced, notify, crm };
}
type Ctx = ReturnType<typeof setup>;

async function login(c: Ctx, phone = PHONE): Promise<string> {
  await c.svc.otpStart('MAIN', { phone }, IP);
  const code = (c.messenger.sendOtp.mock.calls[c.messenger.sendOtp.mock.calls.length - 1] as any)[2].code as string;
  return (await c.svc.otpVerify('MAIN', { phone, code }, IP)).orderToken;
}

const pbm = (qty = 2) => ({ productId: 'pbm', qty });
const delivery = (over: Record<string, unknown> = {}): any => ({
  mode: 'DELIVERY',
  name: 'Meera Iyer',
  address: { line1: '14 Gandhi Nagar', pincode: '641004' },
  items: [pbm()],
  paymentMode: 'CASH_ON_DELIVERY',
  ...over,
});

describe('menu', () => {
  it('returns the outlet, hours, charges and only the OWN channel menu at channel prices', async () => {
    const c = setup();
    c.repo.channel = ownChannel({ priceMarkupPercent: D(10), priceRounding: 'NEAREST_5' });
    const m: any = await c.svc.menu('MAIN', IP);
    expect(m.outlet).toEqual({ name: 'Pegs & Bottles', code: 'MAIN', phone: '+914222000000', address: '12 Race Course Rd, Coimbatore', timezone: 'Asia/Kolkata' });
    expect(m.open).toEqual({ open: true, reason: null, opensAt: null });
    expect(m).toMatchObject({ pickup: true, delivery: true, minOrder: '200.00', deliveryFee: '40.00', freeDeliveryAbove: '1000.00', packaging: '20.00', prepMinutes: 20, deliveryMinutes: 30, slots: [] });
    const items = m.categories.flatMap((x: any) => x.items);
    expect(items.map((i: any) => i.productId).sort()).toEqual(['biryani', 'dosa', 'peanuts', 'pbm', 'thali', 'wings'].sort());
    expect(items.find((i: any) => i.productId === 'biryani')).toMatchObject({ name: 'Chicken Biryani', foodType: 'NON_VEG', price: '420.00', available: true, imageUrl: '/demo-images/chicken-biryani.jpg' });
    expect(items.find((i: any) => i.productId === 'pbm').price).toBe('375.00');
    expect(items.find((i: any) => i.productId === 'wings').available).toBe(false);
    expect(items.find((i: any) => i.productId === 'thali').modifierGroups).toEqual([
      { id: 'g-rice', name: 'Rice', min: 1, max: 1, options: [{ id: 'rice-w', name: 'White', price: '0.00' }, { id: 'rice-j', name: 'Jeera', price: '15.00' }] },
    ]);
  });

  it('says closed with the opening time when outside hours, and paused when paused', async () => {
    const c = setup();
    c.svc.now = () => NIGHT;
    expect(((await c.svc.menu('MAIN', IP)) as any).open).toEqual({ open: false, reason: 'CLOSED', opensAt: '11:00' });
    c.svc.now = () => NOW;
    c.repo.channel = ownChannel({ pausedUntil: new Date(NOW.getTime() + 30 * 60_000) });
    expect(((await c.svc.menu('MAIN', IP)) as any).open).toMatchObject({ open: false, reason: 'PAUSED', opensAt: '19:30' });
  });

  it('offers slots only when scheduling is on', async () => {
    const c = setup();
    c.repo.channel = ownChannel({ scheduleDays: 1 });
    const m: any = await c.svc.menu('MAIN', IP);
    expect(m.slots.length).toBeGreaterThan(0);
    expect(m.slots[0]).toBe('2026-12-05T14:30:00.000Z'); // 19:00 + 20 + 30 min, rounded up to 20:00 IST
  });

  it('404s for an unknown outlet and for a disabled or missing channel', async () => {
    const c = setup();
    expect((await codeOf(c.svc.menu('NOPE', IP))).code).toBe('OUTLET_NOT_FOUND');
    c.repo.channel = ownChannel({ enabled: false });
    expect(await codeOf(c.svc.menu('MAIN', IP))).toMatchObject({ status: 404, code: 'ONLINE_ORDERING_OFF' });
  });
});

describe('quote', () => {
  it('exit test: 2 x Paneer Butter Masala delivered to 641004 = 680 + 20 + 40, GST 37, total 777', async () => {
    const q = await setup().svc.quote('MAIN', { mode: 'DELIVERY', pincode: '641004', items: [pbm()] }, IP);
    expect(q).toEqual({ subtotal: '680.00', packaging: '20.00', deliveryFee: '40.00', tax: '37.00', total: '777.00', errors: [], lineErrors: [] });
  });

  it('delivery is free from 1,000 and pickup has no delivery fee', async () => {
    const c = setup();
    expect((await c.svc.quote('MAIN', { mode: 'DELIVERY', pincode: '641002', items: [pbm(3)] }, IP)).deliveryFee).toBe('0.00');
    expect((await c.svc.quote('MAIN', { mode: 'PICKUP', items: [pbm()] }, IP)).total).toBe('735.00'); // 700 x 1.05
  });

  it('reports MIN_ORDER and PINCODE (641035: "We don\'t deliver there yet")', async () => {
    const c = setup();
    expect((await c.svc.quote('MAIN', { mode: 'PICKUP', items: [{ productId: 'peanuts', qty: 1 }] }, IP)).errors).toEqual(['MIN_ORDER']);
    expect((await c.svc.quote('MAIN', { mode: 'DELIVERY', pincode: '641035', items: [pbm()] }, IP)).errors).toEqual(['PINCODE']);
  });

  it('reports line errors for 86d, unlisted, liquor and non-DELIVERY items', async () => {
    const q = await setup().svc.quote(
      'MAIN',
      { mode: 'PICKUP', items: [pbm(), { productId: 'wings', qty: 1 }, { productId: 'whisky', qty: 1 }, { productId: 'brownie', qty: 1 }, { productId: 'combo-pos', qty: 1 }] },
      IP,
    );
    expect(q.lineErrors).toEqual([
      { index: 1, code: 'ITEM_86' },
      { index: 2, code: 'ITEM_UNAVAILABLE' },
      { index: 3, code: 'ITEM_UNAVAILABLE' },
      { index: 4, code: 'ITEM_UNAVAILABLE' },
    ]);
  });
});

describe('OTP', () => {
  it('sends a 6-digit code by WhatsApp and gives a token after verifying it', async () => {
    const c = setup();
    expect(await c.svc.otpStart('MAIN', { phone: PHONE }, IP)).toEqual({ ttlSec: 300 });
    expect(c.messenger.sendOtp).toHaveBeenCalledWith('t1', E164, { outlet: 'Pegs & Bottles', code: expect.stringMatching(/^\d{6}$/) });
    const code = (c.messenger.sendOtp.mock.calls[0] as any)[2].code;
    const { orderToken } = await c.svc.otpVerify('MAIN', { phone: PHONE, code }, IP);
    expect(c.tokens.verify(orderToken)).toEqual({ kind: 'online-order', phone: E164, outletId: 'o1', tenantId: 't1' });
  });

  it('rejects a bad phone, a wrong code and a used code; five wrong tries burn the code', async () => {
    const c = setup();
    expect((await codeOf(c.svc.otpStart('MAIN', { phone: '123' }, IP))).code).toBe('PHONE_INVALID');
    await c.svc.otpStart('MAIN', { phone: PHONE }, IP);
    const code = (c.messenger.sendOtp.mock.calls[0] as any)[2].code as string;
    const wrong = code === '000000' ? '111111' : '000000';
    expect((await codeOf(c.svc.otpVerify('MAIN', { phone: PHONE, code: wrong }, IP))).code).toBe('OTP_INVALID');
    await c.svc.otpVerify('MAIN', { phone: PHONE, code }, IP);
    expect((await codeOf(c.svc.otpVerify('MAIN', { phone: PHONE, code }, IP))).code).toBe('OTP_EXPIRED');

    await c.svc.otpStart('MAIN', { phone: '9000000001' }, IP);
    const real = (c.messenger.sendOtp.mock.calls[c.messenger.sendOtp.mock.calls.length - 1] as any)[2].code as string;
    for (let i = 0; i < 5; i++) await codeOf(c.svc.otpVerify('MAIN', { phone: '9000000001', code: wrong }, IP));
    expect((await codeOf(c.svc.otpVerify('MAIN', { phone: '9000000001', code: real }, IP))).code).toBe('OTP_EXPIRED');
  });

  it('expires after 5 minutes', async () => {
    const c = setup();
    await c.svc.otpStart('MAIN', { phone: PHONE }, IP);
    const code = (c.messenger.sendOtp.mock.calls[0] as any)[2].code as string;
    c.otps.now = () => NOW.getTime() + 301_000;
    expect((await codeOf(c.svc.otpVerify('MAIN', { phone: PHONE, code }, IP))).code).toBe('OTP_EXPIRED');
  });

  it('stores the code hashed, never as text', async () => {
    const c = setup();
    await c.svc.otpStart('MAIN', { phone: PHONE }, IP);
    const code = (c.messenger.sendOtp.mock.calls[0] as any)[2].code as string;
    const dump = JSON.stringify([...(c.otps as any).entries.values()]);
    expect(dump).not.toContain(code);
  });

  it('allows 3 codes per phone per 15 minutes, then 429 RATE_LIMITED until the window passes', async () => {
    const c = setup();
    for (let i = 0; i < 3; i++) await c.svc.otpStart('MAIN', { phone: PHONE }, `2.2.2.${i}`);
    expect(await codeOf(c.svc.otpStart('MAIN', { phone: '+91 98765 43210' }, '2.2.2.9'))).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
    c.limiter.now = () => NOW.getTime() + 16 * 60_000;
    await expect(c.svc.otpStart('MAIN', { phone: PHONE }, '2.2.2.9')).resolves.toEqual({ ttlSec: 300 });
  });

  it('allows 20 codes per IP per hour, then 429', async () => {
    const c = setup();
    for (let i = 0; i < 20; i++) await c.svc.otpStart('MAIN', { phone: `90000000${String(i).padStart(2, '0')}` }, IP);
    expect(await codeOf(c.svc.otpStart('MAIN', { phone: '9111111111' }, IP))).toMatchObject({ status: 429, code: 'RATE_LIMITED' });
    c.limiter.now = () => NOW.getTime() + 61 * 60_000;
    await expect(c.svc.otpStart('MAIN', { phone: '9111111111' }, IP)).resolves.toBeDefined();
  });
});

describe('place', () => {
  it('creates the OnlineOrder: OWN, no eco tax, SELF delivery, W- number, tracking token', async () => {
    const c = setup();
    const token = await login(c);
    const r = await c.svc.place('MAIN', delivery({ note: 'Ring the bell', slot: null }), `Bearer ${token}`, IP);
    expect(r).toEqual({ publicToken: expect.stringMatching(/^[A-Za-z0-9_-]{20,}$/), displayNumber: 'W-0001' });
    const o = c.repo.orders[0];
    expect(o).toMatchObject({
      tenantId: 't1', outletId: 'o1', channelId: 'ch-own', kind: 'OWN', externalId: 'W-0001', displayNumber: 'W-0001', status: 'PLACED',
      fulfilment: 'DELIVERY', deliveredBy: 'SELF', paymentMode: 'CASH_ON_DELIVERY', ecoTax: false, needsAttention: false,
      customerName: 'Meera Iyer', customerPhone: E164, customerId: 'cust1', instructions: 'Ring the bell', scheduledFor: null, publicToken: r.publicToken,
      address: { line1: '14 Gandhi Nagar', line2: null, landmark: null, pincode: '641004', city: null, lat: null, lng: null },
    });
    expect([o.subtotal, o.packaging, o.deliveryFee, o.tax, o.total].map((x: Prisma.Decimal) => x.toFixed(2))).toEqual(['680.00', '20.00', '40.00', '37.00', '777.00']);
    expect(o.lines).toEqual([
      { ref: 'pbm', productId: 'pbm', variantId: null, name: 'Paneer Butter Masala', qty: 2, unitPrice: '340.00', total: '680.00', modifiers: [], note: null, unmatchedReason: null },
    ]);
    expect(c.repo.events).toEqual([expect.objectContaining({ onlineOrderId: o.id, kind: 'PLACED', toStatus: 'PLACED' })]);
  });

  it('numbers orders in sequence, announces them, and runs auto-accept through the hook', async () => {
    const c = setup();
    const token = await login(c);
    await c.svc.place('MAIN', delivery(), `Bearer ${token}`, IP);
    const second = await c.svc.place('MAIN', { ...delivery(), mode: 'PICKUP', paymentMode: 'PAY_AT_PICKUP' }, `bearer ${token}`, IP);
    expect(second.displayNumber).toBe('W-0002');
    expect(c.realtime.publish).toHaveBeenCalledWith([expect.objectContaining({ scope: 'outlet', outletId: 'o1', event: 'online.order', payload: { id: 'on1', status: 'PLACED', displayNumber: 'W-0001', kind: 'OWN' } })]);
    expect(c.notices.notify).toHaveBeenCalledWith(expect.objectContaining({ permissionKey: 'online.orders', outletId: 'o1', data: { onlineOrderId: 'on1' } }));
    expect(c.onPlaced).toHaveBeenCalledWith('on1');
    // no phone number in the staff notification
    expect(JSON.stringify(c.notices.notify.mock.calls)).not.toContain('9876543210');
  });

  it('links the CRM customer and records marketing consent only when ticked', async () => {
    const c = setup();
    const token = await login(c);
    await c.svc.place('MAIN', delivery(), `Bearer ${token}`, IP);
    expect(c.crm.findOrCreateByPhone).toHaveBeenCalledWith({}, { tenantId: 't1', name: 'Meera Iyer', phoneE164: E164, source: 'GUEST_QR' });
    expect(c.repo.consentGranted).toEqual([]);
    await c.svc.place('MAIN', delivery({ marketingConsent: false }), `Bearer ${token}`, IP);
    expect(c.repo.consentGranted).toEqual([]);
    await c.svc.place('MAIN', delivery({ marketingConsent: true }), `Bearer ${token}`, IP);
    expect(c.repo.consentGranted).toEqual(['cust1']);
  });

  it('keeps variants, modifiers and a scheduled slot on the order', async () => {
    const c = setup();
    c.repo.channel = ownChannel({ scheduleDays: 1 });
    const token = await login(c);
    const slot = (((await c.svc.menu('MAIN', IP)) as any).slots as string[])[2];
    await c.svc.place(
      'MAIN',
      delivery({ slot, items: [{ productId: 'dosa', variantId: 'dosa-l', qty: 2, modifierOptionIds: ['ex-cheese'] }, { productId: 'thali', qty: 1, modifierOptionIds: ['rice-j'] }] }),
      `Bearer ${token}`,
      IP,
    );
    const o = c.repo.orders[0];
    expect(o.scheduledFor).toEqual(new Date(slot));
    expect(o.lines[0]).toMatchObject({ ref: 'dosa:dosa-l', variantId: 'dosa-l', name: 'Dosa (Masala)', qty: 2, unitPrice: '140.00', total: '340.00', modifiers: [{ ref: 'ex-cheese', modifierOptionId: 'ex-cheese', name: 'Cheese', price: '30.00', qty: 1 }] });
    expect(o.lines[1].total).toBe('265.00');
    expect(o.subtotal.toFixed(2)).toBe('605.00');
  });

  it('re-quotes and refuses on any error with QUOTE_INVALID and the details', async () => {
    const c = setup();
    const token = await login(c);
    const bad = await codeOf(c.svc.place('MAIN', delivery({ address: { line1: 'x', pincode: '641035' } }), `Bearer ${token}`, IP));
    expect(bad).toMatchObject({ status: 409, code: 'QUOTE_INVALID', details: { errors: ['PINCODE'], lineErrors: [] } });
    const lines = await codeOf(c.svc.place('MAIN', delivery({ items: [pbm(), { productId: 'wings', qty: 1 }] }), `Bearer ${token}`, IP));
    expect(lines).toMatchObject({ code: 'QUOTE_INVALID', details: { lineErrors: [{ index: 1, code: 'ITEM_86' }] } });
    const min = await codeOf(c.svc.place('MAIN', delivery({ items: [{ productId: 'peanuts', qty: 1 }] }), `Bearer ${token}`, IP));
    expect(min).toMatchObject({ code: 'QUOTE_INVALID', details: { errors: ['MIN_ORDER'] } });
    expect(c.repo.orders).toHaveLength(0);
  });

  it('needs a valid order token for this outlet', async () => {
    const c = setup();
    expect(await codeOf(c.svc.place('MAIN', delivery(), undefined, IP))).toMatchObject({ status: 401, code: 'ORDER_TOKEN_INVALID' });
    expect((await codeOf(c.svc.place('MAIN', delivery(), 'Bearer nonsense', IP))).code).toBe('ORDER_TOKEN_INVALID');
    const other = c.tokens.sign({ phone: E164, outletId: 'other', tenantId: 't1' });
    expect((await codeOf(c.svc.place('MAIN', delivery(), `Bearer ${other}`, IP))).code).toBe('ORDER_TOKEN_INVALID');
  });

  it('refuses when closed or paused', async () => {
    const c = setup();
    const token = await login(c);
    c.svc.now = () => NIGHT;
    expect(await codeOf(c.svc.place('MAIN', delivery(), `Bearer ${token}`, IP))).toMatchObject({
      status: 409, code: 'ONLINE_ORDERING_CLOSED', details: { reason: 'CLOSED', opensAt: '11:00' },
    });
    c.svc.now = () => NOW;
    c.repo.channel = ownChannel({ pausedUntil: new Date(NOW.getTime() + 60_000) });
    expect(await codeOf(c.svc.place('MAIN', delivery(), `Bearer ${token}`, IP))).toMatchObject({ code: 'ONLINE_ORDERING_CLOSED', details: { reason: 'PAUSED' } });
    expect(c.repo.orders).toHaveLength(0);
  });

  it('checks name, address, payment mode and slot', async () => {
    const c = setup();
    const token = await login(c);
    const auth = `Bearer ${token}`;
    expect((await codeOf(c.svc.place('MAIN', delivery({ name: '  ' }), auth, IP))).code).toBe('NAME_REQUIRED');
    expect((await codeOf(c.svc.place('MAIN', delivery({ address: undefined }), auth, IP))).code).toBe('ADDRESS_REQUIRED');
    expect((await codeOf(c.svc.place('MAIN', delivery({ address: { line1: 'x', pincode: '64100' } }), auth, IP))).code).toBe('PINCODE_INVALID');
    expect((await codeOf(c.svc.place('MAIN', delivery({ paymentMode: 'PAY_AT_PICKUP' }), auth, IP))).code).toBe('PAYMENT_MODE_INVALID');
    expect((await codeOf(c.svc.place('MAIN', delivery({ mode: 'PICKUP', paymentMode: 'CASH_ON_DELIVERY' }), auth, IP))).code).toBe('PAYMENT_MODE_INVALID');
    expect((await codeOf(c.svc.place('MAIN', delivery({ slot: '2026-12-05T15:00:00.000Z' }), auth, IP))).code).toBe('SLOT_UNAVAILABLE'); // ASAP only
    expect(c.repo.orders).toHaveLength(0);
  });

  it('does not need an address for pickup', async () => {
    const c = setup();
    const token = await login(c);
    await c.svc.place('MAIN', { mode: 'PICKUP', name: 'Ravi', items: [pbm()], paymentMode: 'PAY_AT_PICKUP' } as any, `Bearer ${token}`, IP);
    expect(c.repo.orders[0]).toMatchObject({ fulfilment: 'PICKUP', paymentMode: 'PAY_AT_PICKUP' });
    expect(c.repo.orders[0].deliveryFee.toFixed(2)).toBe('0.00');
  });
});

describe('track and cancel', () => {
  async function placed() {
    const c = setup();
    const token = await login(c);
    const r = await c.svc.place('MAIN', delivery(), `Bearer ${token}`, IP);
    return { c, r };
  }

  it('shows the tracking shape', async () => {
    const { c, r } = await placed();
    const t: any = await c.svc.track(r.publicToken, IP);
    expect(t).toEqual({
      displayNumber: 'W-0001',
      status: 'PLACED',
      fulfilment: 'DELIVERY',
      items: [{ name: 'Paneer Butter Masala', qty: 2, unitPrice: '340.00', total: '680.00', modifiers: [] }],
      totals: { subtotal: '680.00', packaging: '20.00', deliveryFee: '40.00', tax: '37.00', total: '777.00' },
      paymentMode: 'CASH_ON_DELIVERY',
      slot: null,
      readyBy: null,
      rider: null,
      outlet: { name: 'Pegs & Bottles', phone: '+914222000000' },
      timeline: [{ status: 'PLACED', at: NOW.toISOString() }],
      canCancel: true,
      cancelReason: null,
    });
    expect(JSON.stringify(t)).not.toContain('9876543210');
  });

  it('adds status events to the timeline, the rider name and the ready-by time', async () => {
    const { c, r } = await placed();
    const o = c.repo.orders[0];
    const later = new Date(NOW.getTime() + 600_000);
    Object.assign(o, { status: 'DISPATCHED', riderName: 'Ravi', riderPhone: '+919800000010', readyBy: later });
    c.repo.events.push({ onlineOrderId: o.id, kind: 'STATUS', toStatus: 'ACKNOWLEDGED', createdAt: later }, { onlineOrderId: o.id, kind: 'STATUS', toStatus: 'DISPATCHED', createdAt: later });
    const t: any = await c.svc.track(r.publicToken, IP);
    expect(t.rider).toEqual({ name: 'Ravi' });
    expect(t.readyBy).toBe(later.toISOString());
    expect(t.timeline.map((x: any) => x.status)).toEqual(['PLACED', 'ACKNOWLEDGED', 'DISPATCHED']);
    expect(t.canCancel).toBe(false);
    expect(JSON.stringify(t)).not.toContain('9800000010');
  });

  it('404s for an unknown tracking link', async () => {
    expect(await codeOf(setup().svc.track('missing', IP))).toMatchObject({ status: 404, code: 'ORDER_NOT_FOUND' });
  });

  it('cancels while PLACED: CANCELLED by the customer, event, realtime and a WhatsApp notice; twice is fine', async () => {
    const { c, r } = await placed();
    const t: any = await c.svc.cancel(r.publicToken, IP);
    expect(t).toMatchObject({ status: 'CANCELLED', canCancel: false, cancelReason: 'You cancelled this order.' });
    expect(c.repo.orders[0]).toMatchObject({ status: 'CANCELLED', cancelledBy: 'CUSTOMER' });
    expect(c.repo.events[c.repo.events.length - 1]).toMatchObject({ kind: 'STATUS', fromStatus: 'PLACED', toStatus: 'CANCELLED' });
    expect(c.notify).toHaveBeenCalledWith(expect.objectContaining({ id: 'on1' }), 'CANCELLED');
    expect(c.realtime.publish).toHaveBeenLastCalledWith([expect.objectContaining({ event: 'online.order', payload: expect.objectContaining({ status: 'CANCELLED' }) })]);
    c.notify.mockClear();
    expect(((await c.svc.cancel(r.publicToken, IP)) as any).status).toBe('CANCELLED');
    expect(c.notify).not.toHaveBeenCalled();
  });

  it('refuses once the restaurant has accepted', async () => {
    const { c, r } = await placed();
    c.repo.orders[0].status = 'ACKNOWLEDGED';
    expect(await codeOf(c.svc.cancel(r.publicToken, IP))).toMatchObject({ status: 409, code: 'ORDER_NOT_CANCELLABLE', details: { status: 'ACKNOWLEDGED' } });
  });

  it('shows a restaurant cancel in plain words', async () => {
    const { c, r } = await placed();
    Object.assign(c.repo.orders[0], { status: 'CANCELLED', cancelledBy: 'RESTAURANT', cancelReason: 'item_out_of_stock' });
    expect(((await c.svc.track(r.publicToken, IP)) as any).cancelReason).toBe('We could not take this order because an item in your order is out of stock.');
  });
});
