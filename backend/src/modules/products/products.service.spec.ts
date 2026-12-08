import { ProductsService } from './products.service';
import type { AuthUser } from '../../common/decorators/current-user.decorator';

const auth = { userId: 'u1', tenantId: 't1', outletId: 'roof', permissions: {} } as unknown as AuthUser;

function setup(rows: { productId: string; is86: boolean; listed?: boolean }[] = []) {
  const product = { id: 'p1', name: 'Chicken Wings', price: '280.00', variants: [] };
  const events: unknown[][] = [];
  const state = new Map(rows.map((r) => [r.productId, { is86: r.is86, listed: r.listed ?? true }]));
  const repo = {
    findOne: jest.fn(async (id: string) => (id === 'p1' ? product : null)),
    findAll: jest.fn(async () => [[{ id: 'p1', name: 'Chicken Wings' }, { id: 'p2', name: 'Mojito' }], 2] as const),
    findOutletRows: jest.fn(async (_o: string, ids: string[]) =>
      ids.filter((i) => state.has(i)).map((i) => ({ productId: i, is86: state.get(i)!.is86 })),
    ),
    findOutletRow: jest.fn(async (id: string) => state.get(id) ?? null),
    setOutlet86: jest.fn(async (id: string, _o: string, _t: string, is86: boolean) => {
      state.set(id, { is86, listed: true });
    }),
    createOutletNotification: jest.fn(async () => undefined),
    findActiveCategory: jest.fn(async () => ({ id: 'c1' })),
    findActiveTaxClass: jest.fn(async () => ({ id: 'tc1' })),
    countOutlets: jest.fn(async (ids: string[]) => ids.filter((i) => i !== 'ghost').length),
    create: jest.fn(async () => ({ id: 'new' })),
  };
  const realtime = { publish: jest.fn((e: unknown[]) => events.push(e)) };
  const service = new ProductsService(repo as never, {} as never, {} as never, realtime as never);
  return { service, repo, realtime, events };
}

describe('ProductsService per-outlet 86', () => {
  it('86s the product at the current outlet only, notifies and publishes menu.item86', async () => {
    const { service, repo, realtime } = setup();
    const out = await service.set86('p1', { is86: true }, auth);
    expect(repo.setOutlet86).toHaveBeenCalledWith('p1', 'roof', 't1', true);
    expect(out.is86).toBe(true);
    expect(realtime.publish).toHaveBeenCalledTimes(1);
    expect(JSON.stringify(realtime.publish.mock.calls[0][0])).toContain('menu.item86');
    expect(repo.createOutletNotification).toHaveBeenCalledWith(
      expect.objectContaining({ outletId: 'roof', title: 'Chicken Wings is out of stock' }),
    );
  });

  it('does not publish again when the flag does not change', async () => {
    const { service, realtime, repo } = setup([{ productId: 'p1', is86: true }]);
    await service.set86('p1', { is86: true }, auth);
    expect(realtime.publish).not.toHaveBeenCalled();
    expect(repo.createOutletNotification).not.toHaveBeenCalled();
  });

  it('announces the product back in stock', async () => {
    const { service, repo } = setup([{ productId: 'p1', is86: true }]);
    const out = await service.set86('p1', { is86: false }, auth);
    expect(out.is86).toBe(false);
    expect(repo.createOutletNotification).toHaveBeenCalledWith(expect.objectContaining({ title: 'Chicken Wings is back in stock' }));
  });

  it('404s an unknown product', async () => {
    const { service } = setup();
    await expect(service.set86('nope', { is86: true }, auth)).rejects.toThrow('Product not found');
  });
});

describe('ProductsService list and create', () => {
  it('lists is86 for the current outlet', async () => {
    const { service, repo } = setup([{ productId: 'p1', is86: true }]);
    const res = await service.findAll({ skip: 0, limit: 20, page: 1 } as never, auth);
    expect(repo.findOutletRows).toHaveBeenCalledWith('roof', ['p1', 'p2']);
    expect(res.data.map((p) => [p.id, p.is86])).toEqual([['p1', true], ['p2', false]]);
  });

  it('findOne returns the outlet is86', async () => {
    const { service } = setup([{ productId: 'p1', is86: true }]);
    expect((await service.findOne('p1', auth)).is86).toBe(true);
  });

  it('create passes notListedAt outlets (deduplicated) to the repository', async () => {
    const { service, repo } = setup();
    await service.create({ name: 'Whisky', price: 400, notListedAt: ['pol', 'pol', 'ck'] }, auth);
    expect(repo.create).toHaveBeenCalledWith(expect.objectContaining({ name: 'Whisky' }), { tenantId: 't1', outletIds: ['pol', 'ck'] });
  });

  it('create refuses an unknown outlet in notListedAt', async () => {
    const { service } = setup();
    await expect(service.create({ name: 'x', price: 1, notListedAt: ['ghost'] }, auth)).rejects.toMatchObject({
      response: { code: 'OUTLET_NOT_FOUND' },
    });
  });
});

describe('ProductsService online channels (phase 10)', () => {
  it('create stores channels (deduplicated) and foodType only when given', async () => {
    const { service, repo } = setup();
    await service.create({ name: 'Biryani', price: 380, channels: ['POS', 'DELIVERY', 'POS'], foodType: 'NON_VEG' }, auth);
    expect(repo.create).toHaveBeenCalledWith(expect.objectContaining({ channels: ['POS', 'DELIVERY'], foodType: 'NON_VEG' }), expect.anything());
    repo.create.mockClear();
    await service.create({ name: 'Plain', price: 10 }, auth);
    const data = (repo.create.mock.calls as unknown as unknown[][])[0][0] as Record<string, unknown>;
    expect('channels' in data).toBe(false);
    expect('foodType' in data).toBe(false);
  });

  it('update passes channels and foodType through, and null clears the food type', async () => {
    const { service, repo } = setup();
    const update = jest.fn(async () => ({ id: 'p1' }));
    (repo as unknown as { update: typeof update }).update = update;
    await service.update('p1', { channels: ['QR', 'DELIVERY'], foodType: null });
    expect(update).toHaveBeenCalledWith('p1', { channels: ['QR', 'DELIVERY'], foodType: null });
  });

  it('86 tells the online channels (item toggles) only when the flag changed', async () => {
    const repo = setup().repo;
    const online = { onlineAvailability: jest.fn(async () => undefined) };
    const hooks = { onAvailabilityChanged: online.onlineAvailability };
    const realtime = { publish: jest.fn() };
    const service = new ProductsService(repo as never, {} as never, {} as never, realtime as never, hooks as never);
    await service.set86('p1', { is86: true }, auth);
    expect(online.onlineAvailability).toHaveBeenCalledWith('roof', ['p1'], false);
    // Already 86: no change, no call.
    (repo.findOutletRow as jest.Mock).mockResolvedValueOnce({ is86: true, listed: true });
    online.onlineAvailability.mockClear();
    await service.set86('p1', { is86: true }, auth);
    expect(online.onlineAvailability).not.toHaveBeenCalled();
    (repo.findOutletRow as jest.Mock).mockResolvedValueOnce({ is86: true, listed: true });
    await service.set86('p1', { is86: false }, auth);
    expect(online.onlineAvailability).toHaveBeenCalledWith('roof', ['p1'], true);
  });
});
