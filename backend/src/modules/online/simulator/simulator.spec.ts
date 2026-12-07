import { ChannelMenuService } from '../menu/channel-menu.service';
import { OnlineWebhookService } from '../webhooks/online-webhook.service';
import { SimulatorRepository } from './simulator.repository';
import { SimulatorService } from './simulator.service';

const auth: any = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} };
const MOCK_CH: any = { id: 'c-swiggy', tenantId: 't1', outletId: 'o1', kind: 'SWIGGY', provider: 'MOCK', storeRefId: 'MAIN' };
const UP_CH: any = { ...MOCK_CH, id: 'c-up', provider: 'URBANPIPER' };

const MENU = {
  items: [
    { productId: 'p-biryani', variantId: null, name: 'Chicken Biryani', channelPrice: '420.00', listed: true },
    { productId: 'p-pbm', variantId: null, name: 'Paneer Butter Masala', channelPrice: '375.00', listed: true },
    { productId: 'p-lassi', variantId: 'v-s', name: 'Lassi (Small)', channelPrice: '65.00', listed: true },
    { productId: 'p-whisky', variantId: null, name: 'Whisky', channelPrice: '440.00', listed: false },
  ],
  summary: { listed: 3, problems: 0 },
};

const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code };
  }
  throw new Error('expected the call to fail');
};

function setup(menu: any = MENU) {
  const channels: any[] = [MOCK_CH, UP_CH];
  const orders: any[] = [{ id: 'ord1', outletId: 'o1', channelId: 'c-swiggy', kind: 'SWIGGY', externalId: 'SIM123', status: 'ACKNOWLEDGED' }, { id: 'own1', outletId: 'o1', channelId: 'c-own', kind: 'OWN', externalId: 'W-1', status: 'PLACED' }, { id: 'ord-up', outletId: 'o1', channelId: 'c-up', kind: 'SWIGGY', externalId: 'X', status: 'PLACED' }];
  const repo = {
    findChannel: jest.fn(async (id: string, outletId: string) => channels.find((c) => c.id === id && c.outletId === outletId) ?? null),
    findChannelById: jest.fn(async (id: string) => channels.find((c) => c.id === id) ?? null),
    findOrder: jest.fn(async (id: string, outletId: string) => orders.find((o) => o.id === id && o.outletId === outletId) ?? null),
    outletCode: jest.fn(async () => ({ code: 'MAIN' })),
  };
  const webhooks = {
    ingestOrder: jest.fn(async () => ({ status: 'CREATED', onlineOrderId: 'ord9', displayNumber: 'SWG-0001', needsAttention: false })),
    handle: jest.fn(async () => ({ received: true })),
  };
  const menuSvc = { getMenu: jest.fn(async () => menu) };
  const svc = new SimulatorService(repo as unknown as SimulatorRepository, webhooks as unknown as OnlineWebhookService, menuSvc as unknown as ChannelMenuService);
  return { svc, repo, webhooks, menuSvc };
}

describe('SimulatorService.simulateOrder', () => {
  it('builds the exit-test basket by default and runs the real ingest', async () => {
    const { svc, webhooks } = setup();
    const res = await svc.simulateOrder({ channelId: 'c-swiggy' }, auth);
    expect(res).toEqual({ onlineOrderId: 'ord9', displayNumber: 'SWG-0001', needsAttention: false, duplicate: false });
    const [tenantId, body, opts] = (webhooks.ingestOrder as jest.Mock).mock.calls[0];
    expect(tenantId).toBe('t1');
    expect(opts).toEqual({ providers: ['MOCK'], channel: MOCK_CH });
    expect(body.order.items).toEqual([
      { merchant_id: 'p-biryani', title: 'Chicken Biryani', quantity: 2, price: 420, total: 840 },
      { merchant_id: 'p-pbm', title: 'Paneer Butter Masala', quantity: 1, price: 375, total: 375 },
    ]);
    const d = body.order.details;
    expect(d.channel).toBe('swiggy');
    expect(d.instructions).toBe('less spicy');
    expect(d.charges).toEqual([{ title: 'Packaging', value: 30 }]);
    expect(d.ext_platforms[0]).toMatchObject({ name: 'swiggy', delivery_type: 'partner', discounts: [{ is_merchant_discount: true, value: 50 }] });
    expect(d.ext_platforms[0].extras.order_otp).toMatch(/^\d{4}$/);
    expect(d.ext_platforms[0].id).toMatch(/^\d{8}$/);
    expect(body.order.store.merchant_ref_id).toBe('MAIN');
  });

  it('takes items, packaging, discount, instructions and delivery mode from the request; unknown refs get a placeholder', async () => {
    const { svc, webhooks } = setup();
    await svc.simulateOrder(
      { channelId: 'c-swiggy', items: [{ ref: 'p-lassi:v-s', qty: 3 }, { ref: 'ghost', qty: 1, price: 150 }, { ref: 'p-pbm', qty: 1, price: 300 }], packaging: 10, merchantDiscount: 0, instructions: 'no onion', deliveredBy: 'SELF' },
      auth,
    );
    const body = (webhooks.ingestOrder as jest.Mock).mock.calls[0][1];
    expect(body.order.items.map((i: any) => [i.merchant_id, i.title, i.quantity, i.price])).toEqual([
      ['p-lassi:v-s', 'Lassi (Small)', 3, 65],
      ['ghost', 'Unknown item', 1, 150],
      ['p-pbm', 'Paneer Butter Masala', 1, 300],
    ]);
    expect(body.order.details.instructions).toBe('no onion');
    expect(body.order.details.ext_platforms[0].delivery_type).toBe('self');
    expect(body.order.details.charges[0].value).toBe(10);
    expect(body.order.details.ext_platforms[0].discounts[0].value).toBe(0);
  });

  it('falls back to the first two listed items when the exit-test dishes are not on the menu', async () => {
    const { svc, webhooks } = setup({ items: [MENU.items[2], MENU.items[3], { productId: 'p-x', variantId: null, name: 'Soup', channelPrice: '90.00', listed: true }], summary: {} });
    await svc.simulateOrder({ channelId: 'c-swiggy' }, auth);
    const body = (webhooks.ingestOrder as jest.Mock).mock.calls[0][1];
    expect(body.order.items.map((i: any) => [i.merchant_id, i.quantity])).toEqual([['p-lassi:v-s', 2], ['p-x', 1]]);
  });

  it('refuses a channel that is not Mock with 403 SIMULATOR_DISABLED', async () => {
    const { svc, webhooks } = setup();
    expect(await codeOf(svc.simulateOrder({ channelId: 'c-up' }, auth))).toEqual({ status: 403, code: 'SIMULATOR_DISABLED' });
    expect(webhooks.ingestOrder).not.toHaveBeenCalled();
  });

  it('404s an unknown channel, 400s an empty menu and a rejected simulation', async () => {
    const { svc, webhooks } = setup();
    expect((await codeOf(svc.simulateOrder({ channelId: 'nope' }, auth))).code).toBe('CHANNEL_NOT_FOUND');
    const empty = setup({ items: [], summary: {} });
    expect((await codeOf(empty.svc.simulateOrder({ channelId: 'c-swiggy' }, auth))).code).toBe('SIMULATOR_NO_ITEMS');
    (webhooks.ingestOrder as jest.Mock).mockResolvedValueOnce({ status: 'IGNORED', reason: 'CHANNEL_NOT_FOUND' });
    expect((await codeOf(svc.simulateOrder({ channelId: 'c-swiggy' }, auth))).code).toBe('SIMULATION_FAILED');
  });

  it('reports a duplicate', async () => {
    const { svc, webhooks } = setup();
    (webhooks.ingestOrder as jest.Mock).mockResolvedValueOnce({ status: 'DUPLICATE', onlineOrderId: 'ord1', displayNumber: 'SWG-1', needsAttention: true });
    expect(await svc.simulateOrder({ channelId: 'c-swiggy' }, auth)).toMatchObject({ duplicate: true, needsAttention: true });
  });
});

describe('SimulatorService.simulateStatus', () => {
  it('sends the platform status through the real webhook handler', async () => {
    const { svc, webhooks } = setup();
    expect(await svc.simulateStatus({ onlineOrderId: 'ord1', status: 'Completed' }, auth)).toEqual({ applied: ['status'] });
    expect(webhooks.handle).toHaveBeenCalledTimes(1);
    const [tenantId, body] = (webhooks.handle as jest.Mock).mock.calls[0];
    expect(tenantId).toBe('t1');
    expect(body).toMatchObject({ order_id: 'SIM123', new_state: 'Completed', prev_state: 'ACKNOWLEDGED', store_id: 'MAIN' });
  });

  it('sends a rider update first, then the status', async () => {
    const { svc, webhooks } = setup();
    expect(await svc.simulateStatus({ onlineOrderId: 'ord1', riderStatus: 'arrived_at_store', riderName: 'Kumar', status: 'Dispatched' }, auth)).toEqual({ applied: ['rider', 'status'] });
    const calls = (webhooks.handle as jest.Mock).mock.calls;
    expect(calls[0][1]).toEqual({ order_id: 'SIM123', delivery_info: { current_state: 'arrived_at_store', delivery_person_details: { name: 'Kumar', phone: '9800000010' } } });
    expect(calls[1][1].new_state).toBe('Dispatched');
  });

  it('a rider status alone works and names the rider by default', async () => {
    const { svc, webhooks } = setup();
    await svc.simulateStatus({ onlineOrderId: 'ord1', riderStatus: 'arrived_at_store' }, auth);
    expect((webhooks.handle as jest.Mock).mock.calls[0][1].delivery_info.delivery_person_details.name).toBe('Ravi');
  });

  it('refuses non-Mock channels, own orders, other outlets and an empty request', async () => {
    const { svc, webhooks } = setup();
    expect(await codeOf(svc.simulateStatus({ onlineOrderId: 'ord-up', status: 'Completed' }, auth))).toEqual({ status: 403, code: 'SIMULATOR_DISABLED' });
    expect((await codeOf(svc.simulateStatus({ onlineOrderId: 'own1', status: 'Completed' }, auth))).code).toBe('ORDER_NOT_FOUND');
    expect((await codeOf(svc.simulateStatus({ onlineOrderId: 'ord1', status: 'Completed' }, { ...auth, outletId: 'o2' }))).code).toBe('ORDER_NOT_FOUND');
    expect((await codeOf(svc.simulateStatus({ onlineOrderId: 'ord1' }, auth))).code).toBe('SIMULATOR_NOTHING_TO_DO');
    expect(webhooks.handle).not.toHaveBeenCalled();
  });
});

