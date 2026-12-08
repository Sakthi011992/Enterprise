import { MenuPayload, normalizeOrderStatusPayload, ProviderContext } from './channel-provider';
import { MockChannelProvider } from './mock.provider';
import { ProviderRegistry } from './provider-registry';
import { FetchLike, UrbanPiperProvider } from './urbanpiper.provider';

const ctx: ProviderContext = {
  tenantId: 't1',
  outletId: 'o1',
  channelId: 'c1',
  kind: 'SWIGGY',
  storeRefId: 'MAIN',
  credentials: { username: 'acme', apiKey: 'sekret', bizId: 'biz-9' },
};

type Call = { url: string; init: { method: string; headers: Record<string, string>; body?: string } };

function fakeFetch(status: number, body: string): { fn: FetchLike; calls: Call[] } {
  const calls: Call[] = [];
  const fn: FetchLike = async (url, init) => {
    calls.push({ url, init });
    return { status, ok: status >= 200 && status < 300, text: async () => body };
  };
  return { fn, calls };
}

const env = { URBANPIPER_BASE_URL: 'https://up.test/' };

describe('UrbanPiperProvider request shapes', () => {
  it('pushes an order status with the apikey and biz headers', async () => {
    const { fn, calls } = fakeFetch(200, '{"status":"success"}');
    const p = new UrbanPiperProvider(env, fn);
    const res = await p.pushOrderStatus(ctx, {
      externalId: '4821',
      status: 'Acknowledged',
      prepMinutes: 25,
      message: 'ok',
    });
    expect(res).toMatchObject({ ok: true });
    expect(calls).toHaveLength(1);
    expect(calls[0].url).toBe('https://up.test/external/api/v1/orders/4821/status/');
    expect(calls[0].init.method).toBe('PUT');
    expect(calls[0].init.headers.Authorization).toBe('apikey acme:sekret');
    expect(calls[0].init.headers['X-UPR-Biz-Id']).toBe('biz-9');
    expect(JSON.parse(calls[0].init.body ?? '{}')).toEqual({
      new_status: 'Acknowledged',
      message: 'ok',
      extra: { prep_time_mins: 25 },
    });
  });

  it('sends reason_code and rider fields when given', async () => {
    const { fn, calls } = fakeFetch(200, '{}');
    const p = new UrbanPiperProvider(env, fn);
    await p.pushOrderStatus(ctx, { externalId: '9', status: 'Cancelled', reasonCode: 'item_out_of_stock' });
    await p.pushOrderStatus(ctx, { externalId: '9', status: 'Dispatched', riderName: 'Ravi', riderPhone: '9800000010' });
    expect(JSON.parse(calls[0].init.body ?? '{}')).toEqual({ new_status: 'Cancelled', reason_code: 'item_out_of_stock' });
    expect(JSON.parse(calls[1].init.body ?? '{}').extra).toEqual({ rider_name: 'Ravi', rider_phone: '9800000010' });
  });

  it('defaults the host and posts the menu to the inventory endpoint', async () => {
    const { fn, calls } = fakeFetch(200, '{"reference_id":"ref-1"}');
    const p = new UrbanPiperProvider({}, fn);
    const payload: MenuPayload = {
      storeRefId: 'MAIN',
      categories: [{ refId: 'c1', name: 'Mains', sortOrder: 1 }],
      items: [
        {
          refId: 'p1',
          title: 'Chicken Biryani',
          description: null,
          price: '420.00',
          categoryRefId: 'c1',
          foodType: 'NON_VEG',
          imageUrl: null,
          sortOrder: 0,
          available: true,
          optionGroupRefIds: ['g1'],
        },
      ],
      optionGroups: [{ refId: 'g1', title: 'Extras', minSelect: 0, maxSelect: 2, itemRefIds: ['p1'] }],
      options: [{ refId: 'o1', title: 'Raita', price: '20.00', groupRefIds: ['g1'] }],
    };
    const res = await p.publishMenu(ctx, payload);
    expect(res).toMatchObject({ ok: true, referenceId: 'ref-1' });
    expect(calls[0].url).toBe('https://pos-int.urbanpiper.com/external/api/v1/inventory/locations/MAIN/');
    expect(calls[0].init.method).toBe('POST');
    const body = JSON.parse(calls[0].init.body ?? '{}');
    expect(body.items[0]).toMatchObject({ ref_id: 'p1', price: 420, food_type: 2, category_ref_ids: ['c1'], available: true });
    expect(body.option_groups[0]).toMatchObject({ ref_id: 'g1', min_selectable: 0, max_selectable: 2, item_ref_ids: ['p1'] });
    expect(body.options[0]).toMatchObject({ ref_id: 'o1', price: 20, opt_grp_ref_ids: ['g1'] });
  });

  it('toggles items with enable/disable and turn_on_at', async () => {
    const { fn, calls } = fakeFetch(200, '{"reference":"r-7"}');
    const p = new UrbanPiperProvider(env, fn);
    const res = await p.toggleItems(ctx, { storeRefId: 'MAIN', itemRefs: ['a', 'b'], optionRefs: [], enable: false, turnOnAt: 1700000000000 });
    expect(res).toMatchObject({ ok: true, referenceId: 'r-7' });
    expect(calls[0].url).toBe('https://up.test/hub/api/v1/items/');
    expect(JSON.parse(calls[0].init.body ?? '{}')).toEqual({
      location_ref_id: 'MAIN',
      item_ref_ids: ['a', 'b'],
      option_ref_ids: [],
      action: 'disable',
      turn_on_at: 1700000000000,
    });
    await p.toggleItems(ctx, { storeRefId: 'MAIN', itemRefs: ['a'], optionRefs: [], enable: true });
    expect(JSON.parse(calls[1].init.body ?? '{}')).toEqual({ location_ref_id: 'MAIN', item_ref_ids: ['a'], option_ref_ids: [], action: 'enable' });
  });

  it('toggles the store', async () => {
    const { fn, calls } = fakeFetch(200, '{}');
    const p = new UrbanPiperProvider(env, fn);
    await p.toggleStore(ctx, { storeRefId: 'MAIN', enable: false });
    expect(calls[0].url).toBe('https://up.test/hub/api/v1/location/');
    expect(JSON.parse(calls[0].init.body ?? '{}')).toEqual({ location_ref_id: 'MAIN', action: 'disable' });
  });
});

describe('UrbanPiperProvider result handling', () => {
  const job = { externalId: '1', status: 'Completed' as const };

  it('2xx is ok and keeps the response', async () => {
    const p = new UrbanPiperProvider(env, fakeFetch(201, '{"status":"success"}').fn);
    expect(await p.pushOrderStatus(ctx, job)).toEqual({ ok: true, referenceId: undefined, response: { status: 'success' } });
  });

  it.each([429, 500, 502, 503])('%s retries', async (status) => {
    const p = new UrbanPiperProvider(env, fakeFetch(status, '{"message":"slow down"}').fn);
    const res = await p.pushOrderStatus(ctx, job);
    expect(res).toMatchObject({ ok: false, retry: true });
    expect(res.ok === false && res.error).toContain(`HTTP ${status}`);
  });

  it.each([400, 401, 404, 422])('%s does not retry', async (status) => {
    const p = new UrbanPiperProvider(env, fakeFetch(status, '{"message":"bad"}').fn);
    const res = await p.pushOrderStatus(ctx, job);
    expect(res).toMatchObject({ ok: false, retry: false });
    expect(res.ok === false && res.error).toBe(`HTTP ${status}: bad`);
  });

  it('err_order_already_in_status is success', async () => {
    const p = new UrbanPiperProvider(env, fakeFetch(400, '{"code":"err_order_already_in_status"}').fn);
    expect(await p.pushOrderStatus(ctx, job)).toMatchObject({ ok: true });
  });

  it('a network error retries', async () => {
    const fn: FetchLike = async () => {
      throw new Error('ECONNRESET');
    };
    const res = await new UrbanPiperProvider(env, fn).pushOrderStatus(ctx, job);
    expect(res).toMatchObject({ ok: false, retry: true });
    expect(res.ok === false && res.error).toContain('ECONNRESET');
  });

  it('missing credentials fail without a request', async () => {
    const { fn, calls } = fakeFetch(200, '{}');
    const res = await new UrbanPiperProvider(env, fn).pushOrderStatus({ ...ctx, credentials: null }, job);
    expect(res).toMatchObject({ ok: false, retry: false });
    expect(calls).toHaveLength(0);
  });

  it('a non-JSON error body is kept as text', async () => {
    const res = await new UrbanPiperProvider(env, fakeFetch(502, '<html>bad gateway</html>').fn).pushOrderStatus(ctx, job);
    expect(res).toMatchObject({ ok: false, retry: true, response: '<html>bad gateway</html>' });
  });
});

describe('MockChannelProvider', () => {
  it('always succeeds with a mock reference', async () => {
    const m = new MockChannelProvider();
    for (const res of [
      await m.pushOrderStatus(ctx, { externalId: '1', status: 'Acknowledged' }),
      await m.publishMenu(ctx, { storeRefId: 'MAIN', categories: [], items: [], optionGroups: [], options: [] }),
      await m.toggleItems(ctx, { storeRefId: 'MAIN', itemRefs: ['a'], optionRefs: [], enable: true }),
      await m.toggleStore(ctx, { storeRefId: 'MAIN', enable: false }),
    ]) {
      expect(res.ok).toBe(true);
      expect(res.ok && res.referenceId).toMatch(/^mock-/);
    }
  });
});

describe('ProviderRegistry', () => {
  it('returns drivers for URBANPIPER and MOCK only', () => {
    const r = new ProviderRegistry();
    expect(r.driverFor('URBANPIPER')?.provider).toBe('URBANPIPER');
    expect(r.driverFor('MOCK')?.provider).toBe('MOCK');
    expect(r.driverFor('NONE')).toBeNull();
  });
});

describe('normalizeOrderStatusPayload', () => {
  it('reads camelCase and snake_case', () => {
    expect(normalizeOrderStatusPayload({ externalId: '7', status: 'Acknowledged', prepMinutes: 25 })).toMatchObject({
      externalId: '7',
      status: 'Acknowledged',
      prepMinutes: 25,
    });
    expect(
      normalizeOrderStatusPayload({ new_status: 'Cancelled', reason_code: 'store_busy', prep_time_mins: '10' }, 'ext-1'),
    ).toMatchObject({ externalId: 'ext-1', status: 'Cancelled', reasonCode: 'store_busy', prepMinutes: 10 });
  });

  it('rejects unknown statuses and missing ids', () => {
    expect(normalizeOrderStatusPayload({ status: 'Teleported', externalId: '1' })).toBeNull();
    expect(normalizeOrderStatusPayload({ status: 'Completed' })).toBeNull();
    expect(normalizeOrderStatusPayload(null)).toBeNull();
  });
});
