import { OnlineHooks } from '../online-hooks';
import { OnlineIngestService } from './online-ingest.service';
import { OnlineWebhookService } from './online-webhook.service';
import { classifyBody, parseCallback, parseOrderRelay, parseRiderUpdate, parseStatusChange } from './urbanpiper-payload';
import { UrbanPiperWebhookController } from './urbanpiper-webhook.controller';
import { ProductFacts, WebhooksRepository } from './webhooks.repository';

const TENANT = 't1';
const CHANNEL: any = {
  id: 'c-swiggy', tenantId: TENANT, outletId: 'o1', kind: 'SWIGGY', provider: 'URBANPIPER', enabled: true, storeRefId: 'MAIN', autoAccept: false, autoAcceptUserId: null,
};
const ZOMATO: any = { ...CHANNEL, id: 'c-zomato', kind: 'ZOMATO', storeRefId: 'MAIN' };

const product = (id: string, over: Partial<ProductFacts> = {}): ProductFacts => ({
  id, isActive: true, deletedAt: null, channels: ['POS', 'QR', 'DELIVERY'], taxClass: null, category: { taxClass: { isLiquor: false } }, variants: [], modifierGroups: [], ...over,
});

class FakeRepo {
  channels: any[] = [CHANNEL, ZOMATO];
  orders: any[] = [];
  events: any[] = [];
  notifications: any[] = [];
  riderWrites: any[] = [];
  products_: ProductFacts[] = [
    product('p-biryani'),
    product('p-pbm'),
    product('p-whisky', { category: { taxClass: { isLiquor: true } } }),
    product('p-wings', { channels: ['POS'] }),
    product('p-lassi', { variants: [{ id: 'v-small' }, { id: 'v-large' }], modifierGroups: [{ groupId: 'g1' }] }),
    product('p-hidden'),
    product('p-inactive', { isActive: false }),
  ];
  outletListed: Record<string, boolean> = { 'p-hidden': false };
  unlisted: { productId: string; variantId: string }[] = [{ productId: 'p-lassi', variantId: 'v-large' }];
  options_ = [
    { id: 'opt-raita', groupId: 'g1', isActive: true },
    { id: 'opt-foreign', groupId: 'g-other', isActive: true },
  ];
  failCreateWith: unknown = null;
  seq = 0;

  credentialByToken = async (_p: string, token: string) => (token === 'good-token' ? { tenantId: TENANT } : null);
  findChannelByStore = async (tenantId: string, storeRef: string, kind: string, providers: string[]) =>
    this.channels.find((c) => c.tenantId === tenantId && c.kind === kind && providers.includes(c.provider) && c.storeRefId === storeRef) ?? null;
  findOrderByExternal = async (channelId: string, externalId: string) => this.orders.find((o) => o.channelId === channelId && o.externalId === externalId) ?? null;
  findOrderForStatus = async (tenantId: string, ref: string) =>
    this.orders.find((o) => o.tenantId === tenantId && o.kind !== 'OWN' && (o.externalId === ref || o.platformOrderId === ref)) ?? null;
  products = async (ids: string[]) => this.products_.filter((p) => ids.includes(p.id));
  outletRows = async (_o: string, ids: string[]) => ids.filter((id) => id in this.outletListed).map((id) => ({ productId: id, listed: this.outletListed[id] }));
  unlistedChannelItems = async (_c: string, ids: string[]) => this.unlisted.filter((u) => ids.includes(u.productId));
  options = async (ids: string[]) => this.options_.filter((o) => ids.includes(o.id));
  createOrder = async (data: any) => {
    if (this.failCreateWith) throw this.failCreateWith;
    const order = { ...data, id: `ord${++this.seq}`, createdAt: new Date() };
    this.orders.push(order);
    return order;
  };
  createNotification = async (n: any) => void this.notifications.push(n);
  addEvent = async (onlineOrderId: string, kind: string, message: string) => void this.events.push({ onlineOrderId, kind, message });
  updateRider = async (id: string, data: any) => void this.riderWrites.push({ id, ...data });
}

/** An UrbanPiper order relay in the shape of their public docs. */
function relay(over: { id?: string; items?: any[]; charges?: any[]; discounts?: any[]; channel?: string; store?: string | null; deliveryType?: string; orderType?: string } = {}) {
  return {
    customer: { name: 'Priya', phone: '+919800000099', address: { line_1: '12 Race Course Rd', line_2: 'Near park', landmark: 'Temple', city: 'Coimbatore', pin: '641002', latitude: 11.0, longitude: 76.9 } },
    order: {
      details: {
        id: over.id ?? '90001234',
        channel: over.channel ?? 'swiggy',
        order_type: over.orderType ?? 'delivery',
        instructions: 'less spicy',
        charges: over.charges ?? [{ title: 'Packaging', value: 30 }],
        ext_platforms: [
          {
            name: over.channel ?? 'swiggy',
            id: '7714821',
            kind: 'swiggy',
            delivery_type: over.deliveryType ?? 'partner',
            extras: { order_otp: '4521' },
            discounts: over.discounts ?? [{ is_merchant_discount: true, value: 50 }],
          },
        ],
      },
      items: over.items ?? [
        { merchant_id: 'p-biryani', title: 'Chicken Biryani', quantity: 2, price: 420, total: 840 },
        { merchant_id: 'p-pbm', title: 'Paneer Butter Masala', quantity: 1, price: 375, total: 375 },
      ],
      payment: [{ option: 'payment_online', amount: 1195 }],
      store: { id: 1, merchant_ref_id: over.store === undefined ? 'MAIN' : over.store },
    },
  };
}

function setup(opts: { bindTransitions?: boolean; autoAccept?: boolean } = {}) {
  const repo = new FakeRepo();
  if (opts.autoAccept) repo.channels[0] = { ...CHANNEL, autoAccept: true, autoAcceptUserId: 'u9' };
  const realtime = { publish: jest.fn() };
  const hooks = new OnlineHooks();
  const placed = jest.fn(async () => undefined);
  hooks.bindOnPlaced(placed);
  const transitions = {
    platformDispatched: jest.fn(async () => undefined),
    platformCompleted: jest.fn(async () => undefined),
    platformCancelled: jest.fn(async () => undefined),
    riderUpdate: jest.fn(async () => undefined),
  };
  if (opts.bindTransitions !== false) hooks.bindTransitions(transitions);
  const sync = { applyCallback: jest.fn(async () => 1) };
  const ingest = new OnlineIngestService(repo as unknown as WebhooksRepository, realtime as never, hooks);
  const webhooks = new OnlineWebhookService(repo as unknown as WebhooksRepository, ingest, sync as never, hooks, realtime as never);
  const post = (body: unknown) => webhooks.handle(TENANT, body, { providers: ['URBANPIPER'] });
  return { repo, realtime, hooks, placed, transitions, sync, ingest, webhooks, post };
}

describe('ingest: the exit-test basket', () => {
  it('maps 2 x Biryani 420 + 1 x PBM 375 + packaging 30 - merchant discount 50 to 1,195', async () => {
    const s = setup();
    const res = await s.post(relay());
    const order = s.repo.orders[0];
    expect(res).toEqual({ order_ref_id: order.id });
    expect(order).toMatchObject({
      tenantId: TENANT, outletId: 'o1', channelId: 'c-swiggy', kind: 'SWIGGY', externalId: '90001234', platformOrderId: '7714821',
      displayNumber: 'SWG-4821', status: 'PLACED', fulfilment: 'DELIVERY', deliveredBy: 'PARTNER', paymentMode: 'PREPAID_PLATFORM',
      ecoTax: true, otp: '4521', instructions: 'less spicy', needsAttention: false, customerName: 'Priya',
    });
    expect(order.subtotal.toFixed(2)).toBe('1215.00');
    expect(order.packaging.toFixed(2)).toBe('30.00');
    expect(order.discount.toFixed(2)).toBe('50.00');
    expect(order.platformDiscount.toFixed(2)).toBe('0.00');
    expect(order.tax.toFixed(2)).toBe('0.00');
    expect(order.total.toFixed(2)).toBe('1195.00');
    expect(order.lines).toHaveLength(2);
    expect(order.lines[0]).toMatchObject({ ref: 'p-biryani', productId: 'p-biryani', variantId: null, qty: 2, unitPrice: '420.00', total: '840.00', unmatchedReason: null });
    expect(order.lines[1]).toMatchObject({ productId: 'p-pbm', qty: 1, unitPrice: '375.00', total: '375.00' });
    expect(order.address).toEqual({ line1: '12 Race Course Rd', line2: 'Near park', landmark: 'Temple', pincode: '641002', city: 'Coimbatore', lat: 11, lng: 76.9 });
    expect(order.events.create).toEqual([expect.objectContaining({ kind: 'PLACED' })]);
    expect(order.rawPayload.order.details.id).toBe('90001234');
  });

  it('announces on realtime and notifies online.orders holders', async () => {
    const s = setup();
    await s.post(relay());
    expect(s.realtime.publish).toHaveBeenCalledTimes(1);
    expect(s.realtime.publish.mock.calls[0][0]).toEqual([
      { scope: 'outlet', outletId: 'o1', event: 'online.order', payload: { id: 'ord1', status: 'PLACED', displayNumber: 'SWG-4821', kind: 'SWIGGY' } },
    ]);
    expect(s.repo.notifications).toEqual([expect.objectContaining({ tenantId: TENANT, outletId: 'o1', title: 'New Swiggy order SWG-4821' })]);
  });

  it('is idempotent: the same payload five times is one order', async () => {
    const s = setup();
    const first = await s.post(relay());
    for (let i = 0; i < 4; i++) expect(await s.post(relay())).toEqual(first);
    expect(s.repo.orders).toHaveLength(1);
    expect(s.realtime.publish).toHaveBeenCalledTimes(1);
    expect(s.repo.notifications).toHaveLength(1);
  });

  it('survives a race on the unique key by returning the stored order', async () => {
    const s = setup();
    s.repo.failCreateWith = Object.assign(new Error('unique'), { code: 'P2002' });
    const real = s.repo.findOrderByExternal;
    let calls = 0;
    s.repo.findOrderByExternal = async (c: string, e: string) => (calls++ === 0 ? null : { id: 'ordX', displayNumber: 'SWG-4821', needsAttention: false });
    expect(await s.post(relay())).toEqual({ order_ref_id: 'ordX' });
    s.repo.findOrderByExternal = real;
  });

  it('rethrows other storage errors so the platform retries', async () => {
    const s = setup();
    s.repo.failCreateWith = new Error('db down');
    await expect(s.post(relay())).rejects.toThrow('db down');
  });

  it('auto-accept: calls onPlaced only when the channel has it and every line matched', async () => {
    const s = setup({ autoAccept: true });
    await s.post(relay());
    expect(s.placed).toHaveBeenCalledWith('ord1');
    await s.post(relay({ id: 'x2', items: [{ merchant_id: 'ghost', title: 'Ghost', quantity: 1, price: 100 }] }));
    expect(s.placed).toHaveBeenCalledTimes(1);
    const off = setup();
    await off.post(relay());
    expect(off.placed).not.toHaveBeenCalled();
  });

  it('delivery_type other than partner is SELF; pickup orders are PICKUP; Zomato gets ZOM-', async () => {
    const s = setup();
    await s.post(relay({ id: 'a', deliveryType: 'self', orderType: 'pickup' }));
    await s.post(relay({ id: 'b', channel: 'zomato' }));
    expect(s.repo.orders[0]).toMatchObject({ deliveredBy: 'SELF', fulfilment: 'PICKUP' });
    expect(s.repo.orders[1]).toMatchObject({ kind: 'ZOMATO', channelId: 'c-zomato', displayNumber: 'ZOM-4821' });
  });

  it('splits discounts into merchant and platform funded and sums item-level charges', async () => {
    const s = setup();
    await s.post(
      relay({
        discounts: [{ is_merchant_discount: true, value: 50 }, { is_merchant_discount: false, value: 30 }, { is_merchant_discount: 'true', value: 10 }],
        items: [{ merchant_id: 'p-pbm', title: 'PBM', quantity: 1, price: 375, charges: [{ title: 'pack', value: 5 }] }],
      }),
    );
    const o = s.repo.orders[0];
    expect(o.discount.toFixed(2)).toBe('60.00');
    expect(o.platformDiscount.toFixed(2)).toBe('30.00');
    expect(o.packaging.toFixed(2)).toBe('35.00');
    expect(o.total.toFixed(2)).toBe('350.00'); // 375 + 35 - 60
  });

  it('accepts strings for numbers and tolerates missing fields', async () => {
    const s = setup();
    const body: any = relay({ items: [{ merchant_id: 'p-pbm', quantity: '2', price: '375.50' }] });
    delete body.customer;
    delete body.order.details.instructions;
    await s.post(body);
    const o = s.repo.orders[0];
    expect(o.lines[0]).toMatchObject({ qty: 2, unitPrice: '375.50', total: '751.00', name: 'Item' });
    expect(o.customerName).toBeNull();
    expect(o.address).toBeUndefined();
  });
});

describe('ingest: matching', () => {
  const one = async (item: any) => {
    const s = setup();
    await s.post(relay({ items: [item], charges: [], discounts: [] }));
    return s.repo.orders[0];
  };

  it('an unknown item ref is UNKNOWN_ITEM and the order needs attention', async () => {
    const o = await one({ merchant_id: 'no-such-product', title: 'Mystery', quantity: 1, price: 150 });
    expect(o.needsAttention).toBe(true);
    expect(o.lines[0]).toMatchObject({ productId: null, unmatchedReason: 'UNKNOWN_ITEM', name: 'Mystery', unitPrice: '150.00' });
    expect(o.total.toFixed(2)).toBe('150.00');
  });

  it('a missing ref, an inactive product and a variant of nothing are UNKNOWN_ITEM', async () => {
    expect((await one({ title: 'No ref', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('UNKNOWN_ITEM');
    expect((await one({ merchant_id: 'p-inactive', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('UNKNOWN_ITEM');
    expect((await one({ merchant_id: 'p-biryani:v-ghost', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('UNKNOWN_ITEM');
    expect((await one({ merchant_id: 'p-lassi', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('UNKNOWN_ITEM');
  });

  it('liquor is LIQUOR, never matched', async () => {
    const o = await one({ merchant_id: 'p-whisky', title: 'Whisky', quantity: 1, price: 400 });
    expect(o.lines[0]).toMatchObject({ productId: null, unmatchedReason: 'LIQUOR' });
    expect(o.needsAttention).toBe(true);
  });

  it('a product not on DELIVERY, hidden at the outlet or unlisted for the channel is NOT_ON_CHANNEL', async () => {
    expect((await one({ merchant_id: 'p-wings', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('NOT_ON_CHANNEL');
    expect((await one({ merchant_id: 'p-hidden', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('NOT_ON_CHANNEL');
    expect((await one({ merchant_id: 'p-lassi:v-large', quantity: 1, price: 10 })).lines[0].unmatchedReason).toBe('NOT_ON_CHANNEL');
  });

  it('a variant ref matches the variant', async () => {
    const o = await one({ merchant_id: 'p-lassi:v-small', title: 'Lassi (S)', quantity: 2, price: 60 });
    expect(o.lines[0]).toMatchObject({ productId: 'p-lassi', variantId: 'v-small', unmatchedReason: null, total: '120.00' });
    expect(o.needsAttention).toBe(false);
  });

  it('a known option maps to its ModifierOption id and adds to the line total', async () => {
    const o = await one({ merchant_id: 'p-lassi:v-small', quantity: 2, price: 60, options_to_add: [{ merchant_id: 'opt-raita', title: 'Extra', price: 10, quantity: 1 }] });
    expect(o.lines[0].modifiers).toEqual([{ ref: 'opt-raita', modifierOptionId: 'opt-raita', name: 'Extra', price: '10.00', qty: 1 }]);
    expect(o.lines[0].total).toBe('140.00'); // 2 x (60 + 10)
    expect(o.lines[0].unmatchedReason).toBeNull();
  });

  it('an unknown option, or one from a group the product does not have, is UNKNOWN_OPTION', async () => {
    const a = await one({ merchant_id: 'p-lassi:v-small', quantity: 1, price: 60, options_to_add: [{ merchant_id: 'opt-ghost', title: 'Ghost', price: 5 }] });
    expect(a.lines[0]).toMatchObject({ unmatchedReason: 'UNKNOWN_OPTION', productId: null });
    expect(a.lines[0].modifiers[0].modifierOptionId).toBeNull();
    const b = await one({ merchant_id: 'p-lassi:v-small', quantity: 1, price: 60, options_to_add: [{ merchant_id: 'opt-foreign', title: 'Other', price: 5 }] });
    expect(b.lines[0].unmatchedReason).toBe('UNKNOWN_OPTION');
  });

  it('a size sent as an option (a variant ref of the same product) is folded into the line', async () => {
    const o = await one({ merchant_id: 'p-lassi', title: 'Lassi', quantity: 1, price: 40, options_to_add: [{ merchant_id: 'p-lassi:v-small', title: 'Small', price: 20, quantity: 1 }] });
    expect(o.lines[0]).toMatchObject({ productId: 'p-lassi', variantId: 'v-small', unitPrice: '60.00', total: '60.00', unmatchedReason: null, modifiers: [] });
  });

  it('item notes are kept on the line', async () => {
    const o = await one({ merchant_id: 'p-pbm', quantity: 1, price: 375, instructions: 'no onion' });
    expect(o.lines[0].note).toBe('no onion');
  });
});

describe('webhook routing', () => {
  it('ignores unknown platforms, unknown stores and unparseable orders with a 200 body', async () => {
    const s = setup();
    expect(await s.post(relay({ channel: 'dunzo' }))).toEqual({ received: true, ignored: 'UNKNOWN_PLATFORM' });
    expect(await s.post(relay({ store: 'OTHER' }))).toEqual({ received: true, ignored: 'CHANNEL_NOT_FOUND' });
    expect(await s.post(relay({ store: null }))).toEqual({ received: true, ignored: 'CHANNEL_NOT_FOUND' });
    expect(await s.post({ hello: 'world' })).toEqual({ received: true, ignored: 'UNKNOWN_BODY' });
    expect(await s.post('nonsense')).toEqual({ received: true, ignored: 'UNKNOWN_BODY' });
    expect(await s.post(null)).toEqual({ received: true, ignored: 'UNKNOWN_BODY' });
    expect(s.repo.orders).toHaveLength(0);
  });

  it('classifies bodies', () => {
    expect(classifyBody(relay())).toBe('ORDER');
    expect(classifyBody({ new_state: 'Completed', order_id: '1' })).toBe('STATUS');
    expect(classifyBody({ order_id: '1', delivery_info: {} })).toBe('RIDER');
    expect(classifyBody({ reference_id: 'r' })).toBe('CALLBACK');
    expect(classifyBody({})).toBe('UNKNOWN');
    expect(parseOrderRelay({ order: { details: {} } })).toBeNull();
  });
});

describe('status webhook', () => {
  async function withOrder(status: string, over: { bind?: boolean } = {}) {
    const s = setup({ bindTransitions: over.bind });
    await s.post(relay());
    s.repo.orders[0].status = status;
    return s;
  }
  const state = (new_state: string, extra: object = {}) => ({ new_state, prev_state: 'Acknowledged', order_id: '90001234', store_id: 'MAIN', additional_info: {}, ...extra });

  it('Completed completes an accepted order', async () => {
    const s = await withOrder('DISPATCHED');
    expect(await s.post(state('Completed'))).toEqual({ received: true });
    expect(s.transitions.platformCompleted).toHaveBeenCalledWith('ord1');
  });

  it('Cancelled and customer_cancelled cancel with the right party and reason, whatever our state', async () => {
    const a = await withOrder('PLACED');
    await a.post(state('Cancelled', { reason_code: 'rider_not_available' }));
    expect(a.transitions.platformCancelled).toHaveBeenCalledWith('ord1', 'PLATFORM', 'rider_not_available');
    const b = await withOrder('FOOD_READY');
    await b.post(state('customer_cancelled'));
    expect(b.transitions.platformCancelled).toHaveBeenCalledWith('ord1', 'CUSTOMER', undefined);
    const c = await withOrder('ACKNOWLEDGED');
    await c.post(state('Customer Cancelled'));
    expect(c.transitions.platformCancelled).toHaveBeenCalledWith('ord1', 'CUSTOMER', undefined);
  });

  it('Dispatched dispatches an acknowledged or ready order, with the rider if sent', async () => {
    const s = await withOrder('FOOD_READY');
    await s.post(state('Dispatched', { additional_info: { delivery_person_details: { name: 'Ravi', phone: '9800000010' } } }));
    expect(s.transitions.platformDispatched).toHaveBeenCalledWith('ord1', { name: 'Ravi', phone: '9800000010', status: null });
    const placed = await withOrder('PLACED');
    await placed.post(state('Dispatched'));
    expect(placed.transitions.platformDispatched).not.toHaveBeenCalled();
  });

  it('Completed before accept is noted, not applied', async () => {
    const s = await withOrder('PLACED');
    await s.post(state('Completed'));
    expect(s.transitions.platformCompleted).not.toHaveBeenCalled();
    expect(s.repo.events).toEqual([expect.objectContaining({ kind: 'NOTE', onlineOrderId: 'ord1' })]);
  });

  it('ignores echoes, finished orders and unknown orders', async () => {
    const s = await withOrder('ACKNOWLEDGED');
    await s.post(state('Food Ready'));
    await s.post(state('Acknowledged'));
    await s.post({ ...state('Completed'), order_id: 'unknown' });
    s.repo.orders[0].status = 'COMPLETED';
    await s.post(state('Cancelled'));
    expect(s.transitions.platformCompleted).not.toHaveBeenCalled();
    expect(s.transitions.platformCancelled).not.toHaveBeenCalled();
    expect(s.repo.events).toHaveLength(0);
  });

  it('finds the order by the platform order id too', async () => {
    const s = await withOrder('ACKNOWLEDGED');
    await s.post({ ...state('Completed'), order_id: '7714821' });
    expect(s.transitions.platformCompleted).toHaveBeenCalledWith('ord1');
  });

  it('without bound transitions it leaves a note; a failing transition is noted and still answers 200', async () => {
    const unbound = await withOrder('ACKNOWLEDGED', { bind: false });
    expect(await unbound.post(state('Completed'))).toEqual({ received: true });
    expect(unbound.repo.events[0]).toMatchObject({ kind: 'NOTE' });
    const failing = await withOrder('ACKNOWLEDGED');
    failing.transitions.platformCompleted.mockRejectedValueOnce(new Error('POS order is not settled'));
    expect(await failing.post(state('Completed'))).toEqual({ received: true });
    expect(failing.repo.events[0].message).toContain('POS order is not settled');
  });

  it('parses status bodies tolerantly', () => {
    expect(parseStatusChange({ new_state: 'Completed' })).toBeNull();
    expect(parseStatusChange({ order_id: 55, new_state: 'Cancelled', additional_info: { reason_code: 'store_closed' } })).toMatchObject({ orderId: '55', reasonCode: 'store_closed' });
  });
});

describe('rider webhook', () => {
  const rider = (over: object = {}) => ({
    order_id: '90001234',
    delivery_info: { current_state: 'arrived_at_store', delivery_person_details: { name: 'Ravi', phone: '9800000010' } },
    ...over,
  });

  it('hands the rider to the lifecycle service', async () => {
    const s = setup();
    await s.post(relay());
    s.repo.orders[0].status = 'ACKNOWLEDGED';
    expect(await s.post(rider())).toEqual({ received: true });
    expect(s.transitions.riderUpdate).toHaveBeenCalledWith('ord1', { name: 'Ravi', phone: '9800000010', status: 'arrived_at_store' });
  });

  it('without bound transitions it writes rider name, phone and status plus an event', async () => {
    const s = setup({ bindTransitions: false });
    await s.post(relay());
    s.repo.orders[0].status = 'ACKNOWLEDGED';
    s.realtime.publish.mockClear();
    await s.post(rider());
    expect(s.repo.riderWrites).toEqual([{ id: 'ord1', riderName: 'Ravi', riderPhone: '9800000010', riderStatus: 'arrived_at_store' }]);
    expect(s.repo.events).toEqual([{ onlineOrderId: 'ord1', kind: 'RIDER', message: 'Rider: Ravi · arrived_at_store' }]);
    expect(s.realtime.publish).toHaveBeenCalledTimes(1);
  });

  it('skips finished and unknown orders; parses alternative shapes', async () => {
    const s = setup();
    await s.post(relay());
    s.repo.orders[0].status = 'CANCELLED';
    await s.post(rider());
    await s.post(rider({ order_id: 'ghost' }));
    expect(s.transitions.riderUpdate).not.toHaveBeenCalled();
    expect(parseRiderUpdate({ order_id: '1', rider_status: 'assigned', rider: { name: 'A', alternate_phone: '99' } })).toEqual({ orderId: '1', rider: { name: 'A', phone: '99', status: 'assigned' } });
    expect(parseRiderUpdate({ delivery_info: {} })).toBeNull();
  });
});

describe('callbacks', () => {
  it('a success callback confirms by reference id', async () => {
    const s = setup();
    const body = { reference_id: 'ref-9', status: 'success', platforms: [{ name: 'swiggy', status: 'success' }] };
    expect(await s.post(body)).toEqual({ received: true });
    expect(s.sync.applyCallback).toHaveBeenCalledWith(TENANT, 'ref-9', true, null, body);
  });

  it('a failure callback fails the job with the platform messages', async () => {
    const s = setup();
    const body = { reference_id: 'ref-8', platforms: [{ name: 'zomato', status: 'failed', message: 'item 12 missing image' }, { name: 'swiggy', status: 'success' }] };
    await s.post(body);
    expect(s.sync.applyCallback).toHaveBeenCalledWith(TENANT, 'ref-8', false, 'zomato: item 12 missing image', body);
    expect(parseCallback({ reference_id: 'r', errors: ['boom'] })).toEqual({ referenceId: 'r', ok: false, message: 'boom' });
    expect(parseCallback({ reference_id: 'r', status: 'error', message: 'nope' })).toMatchObject({ ok: false, message: 'nope' });
    expect(parseCallback({ status: 'ok' })).toBeNull();
  });
});

describe('UrbanPiperWebhookController', () => {
  it('404s an unknown token and resolves the tenant from a known one', async () => {
    const s = setup();
    const controller = new UrbanPiperWebhookController(s.repo as unknown as WebhooksRepository, s.webhooks);
    await expect(controller.receive('bad', relay())).rejects.toMatchObject({ response: expect.objectContaining({ code: 'WEBHOOK_NOT_FOUND' }) });
    expect(await controller.receive('good-token', relay())).toEqual({ order_ref_id: 'ord1' });
    expect(s.repo.orders[0].tenantId).toBe(TENANT);
  });
});
