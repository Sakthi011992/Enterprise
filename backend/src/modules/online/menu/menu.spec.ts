import { Prisma } from '@prisma/client';
import { OnlineHooks } from '../online-hooks';
import { ChannelMenuRepository } from './channel-menu.repository';
import { ChannelMenuService } from './channel-menu.service';
import { buildMenuPayload, chunk, isLiquorProduct, menuProblems } from './menu-rules';

const D = (v: string | number) => new Prisma.Decimal(v);
const auth: any = { userId: 'u1', tenantId: 't1', outletId: 'o1', permissions: {} };

const SWIGGY: any = { id: 'c-swiggy', tenantId: 't1', outletId: 'o1', kind: 'SWIGGY', provider: 'MOCK', enabled: true, storeRefId: 'MAIN', priceMarkupPercent: D(10), priceRounding: 'NEAREST_5' };
const ZOMATO: any = { ...SWIGGY, id: 'c-zomato', kind: 'ZOMATO', priceMarkupPercent: D(0), priceRounding: 'NONE' };
const OWN: any = { ...SWIGGY, id: 'c-own', kind: 'OWN', provider: 'NONE', storeRefId: null };

const CAT_MAINS = { id: 'cat-mains', name: 'Mains', sortOrder: 1, taxClass: { isLiquor: false } };
const CAT_BAR = { id: 'cat-bar', name: 'Bar', sortOrder: 9, taxClass: { isLiquor: true } };

function product(id: string, name: string, price: number, over: any = {}) {
  return {
    id, name, description: null, price: D(price), imageUrl: `/img/${id}.jpg`, categoryId: CAT_MAINS.id, foodType: 'VEG', sortOrder: 0, channels: ['POS', 'DELIVERY'],
    taxClass: null, category: CAT_MAINS, variants: [], images: [], modifierGroups: [], ...over,
  };
}

class FakeRepo {
  channels: any[] = [SWIGGY, ZOMATO, OWN];
  products_: any[] = [
    product('p-biryani', 'Chicken Biryani', 380, { foodType: 'NON_VEG' }),
    product('p-pbm', 'Paneer Butter Masala', 340),
    product('p-brownie', 'Chocolate Brownie', 180, { imageUrl: null, foodType: 'EGG' }),
    product('p-whisky', 'Whisky', 400, { category: CAT_BAR, categoryId: CAT_BAR.id, foodType: null }),
  ];
  outletRows_: any[] = [];
  variantPrices: any[] = [];
  items: any[] = [];
  groups_: any[] = [];
  published: { channelId: string; at: Date }[] = [];
  txCount = 0;

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => {
    this.txCount++;
    return fn({});
  };
  findChannel = async (id: string, outletId: string) => this.channels.find((c) => c.id === id && c.outletId === outletId) ?? null;
  outletCode = async () => ({ code: 'MAIN' });
  deliveryProducts = async () => this.products_.filter((p) => p.channels.includes('DELIVERY'));
  productsByIds = async (ids: string[]) => this.products_.filter((p) => ids.includes(p.id));
  productsForChanges = async (ids: string[]) => this.products_.filter((p) => ids.includes(p.id)).map((p) => ({ id: p.id, variants: p.variants.map((v: any) => ({ id: v.id })) }));
  outletRows = async (outletId: string, ids: string[]) => this.outletRows_.filter((r) => r.outletId === outletId && ids.includes(r.productId));
  variantOutletPrices = async (_o: string, ids: string[]) => this.variantPrices.filter((r) => ids.includes(r.variantId));
  channelItems = async (channelId: string) => this.items.filter((i) => i.channelId === channelId);
  groups = async (ids: string[]) => this.groups_.filter((g) => ids.includes(g.id));
  findChannelItem = async (_tx: unknown, channelId: string, productId: string, variantId: string) =>
    this.items.find((i) => i.channelId === channelId && i.productId === productId && i.variantId === variantId) ?? null;
  upsertChannelItem = async (_tx: unknown, row: any) => {
    const i = this.items.findIndex((x) => x.channelId === row.channelId && x.productId === row.productId && x.variantId === row.variantId);
    if (i >= 0) this.items[i] = row;
    else this.items.push(row);
  };
  deleteChannelItem = async (_tx: unknown, channelId: string, productId: string, variantId: string) => {
    this.items = this.items.filter((x) => !(x.channelId === channelId && x.productId === productId && x.variantId === variantId));
  };
  markPublished = async (_tx: unknown, channelId: string, at: Date) => void this.published.push({ channelId, at });
  aggregatorChannels = async (outletId: string) =>
    this.channels.filter((c) => c.outletId === outletId && c.enabled && c.kind !== 'OWN' && ['URBANPIPER', 'MOCK'].includes(c.provider));
  unlistedItems = async (channelIds: string[], productIds: string[]) =>
    this.items.filter((i) => channelIds.includes(i.channelId) && productIds.includes(i.productId) && i.listed === false);
}

function setup() {
  const repo = new FakeRepo();
  const jobs: any[] = [];
  const sync = {
    enqueue: jest.fn(async (_tx: unknown, input: any) => {
      const job = { id: `job${jobs.length + 1}`, ...input };
      jobs.push(job);
      return job;
    }),
  };
  const audit = { record: jest.fn(async () => undefined) };
  const hooks = new OnlineHooks();
  const svc = new ChannelMenuService(repo as unknown as ChannelMenuRepository, sync as never, audit as never, hooks);
  svc.onModuleInit();
  return { repo, svc, sync, jobs, audit, hooks };
}

const codeOf = async (p: Promise<unknown>) => {
  try {
    await p;
  } catch (e) {
    const x = e as { getStatus?: () => number; getResponse?: () => any };
    return { status: x.getStatus?.(), code: x.getResponse?.()?.code, details: x.getResponse?.()?.details };
  }
  throw new Error('expected the call to fail');
};

describe('menu rules', () => {
  it('liquor follows the product tax class, then the category', () => {
    expect(isLiquorProduct({ taxClass: null, category: { taxClass: { isLiquor: true } } })).toBe(true);
    expect(isLiquorProduct({ taxClass: { isLiquor: false }, category: { taxClass: { isLiquor: true } } })).toBe(false);
    expect(isLiquorProduct({ taxClass: { isLiquor: true }, category: null })).toBe(true);
    expect(isLiquorProduct({})).toBe(false);
  });

  it('lists every problem', () => {
    expect(menuProblems({ hasImage: true, foodType: 'VEG', categoryId: 'c', liquor: false })).toEqual([]);
    expect(menuProblems({ hasImage: false, foodType: null, categoryId: null, liquor: true })).toEqual(['NO_IMAGE', 'NO_FOOD_TYPE', 'NO_CATEGORY', 'LIQUOR']);
    expect(menuProblems({ hasImage: true, foodType: 'JUNK', categoryId: 'c', liquor: false })).toEqual(['NO_FOOD_TYPE']);
  });

  it('chunks refs', () => {
    expect(chunk([1, 2, 3, 4, 5], 2)).toEqual([[1, 2], [3, 4], [5]]);
    expect(chunk([], 400)).toEqual([]);
  });

  it('builds a payload with only the groups in use and absolute image urls', () => {
    const payload = buildMenuPayload(
      'MAIN',
      [
        { productId: 'p1', variantId: null, title: 'Biryani', description: 'Spicy', category: { id: 'c1', name: 'Mains', sortOrder: 2 }, channelPrice: D(420), foodType: 'NON_VEG', imageUrl: '/uploads/b.jpg', available: true, sortOrder: 0, groupIds: ['g1', 'g-unused'] },
        { productId: 'p2', variantId: 'v1', title: 'Lassi (S)', description: null, category: { id: 'c0', name: 'Drinks', sortOrder: 1 }, channelPrice: D(60), foodType: 'VEG', imageUrl: 'https://cdn/x.jpg', available: false, sortOrder: 1, groupIds: [] },
      ],
      [
        { id: 'g1', name: 'Extras', minSelect: 0, maxSelect: 2, options: [{ id: 'o1', name: 'Raita', price: D(20) }] },
        { id: 'g2', name: 'Unused', minSelect: 0, maxSelect: 1, options: [{ id: 'o2', name: 'Nothing', price: D(0) }] },
      ],
      'https://api.test/',
    );
    expect(payload.categories.map((c) => c.name)).toEqual(['Drinks', 'Mains']);
    expect(payload.items[0]).toMatchObject({ refId: 'p1', price: '420.00', imageUrl: 'https://api.test/uploads/b.jpg', optionGroupRefIds: ['g1'], categoryRefId: 'c1' });
    expect(payload.items[1]).toMatchObject({ refId: 'p2:v1', available: false, imageUrl: 'https://cdn/x.jpg' });
    expect(payload.optionGroups).toEqual([{ refId: 'g1', title: 'Extras', minSelect: 0, maxSelect: 2, itemRefIds: ['p1'] }]);
    expect(payload.options).toEqual([{ refId: 'o1', title: 'Raita', price: '20.00', groupRefIds: ['g1'] }]);
  });
});

describe('GET menu: prices, flags, problems', () => {
  it('lists the exit-test prices: Biryani 380 to 420, PBM 340 to 375 (+10 %, nearest 5)', async () => {
    const { svc } = setup();
    const menu = await svc.getMenu('c-swiggy', auth);
    const by = (name: string) => menu.items.find((i) => i.name === name)!;
    expect(by('Chicken Biryani')).toMatchObject({ outletPrice: '380.00', channelPrice: '420.00', override: null, listed: true, foodType: 'NON_VEG', hasImage: true, problems: [], category: 'Mains', variantId: null });
    expect(by('Paneer Butter Masala')).toMatchObject({ outletPrice: '340.00', channelPrice: '375.00' });
  });

  it('flags the brownie as missing an image, and never lists liquor', async () => {
    const { svc } = setup();
    const menu = await svc.getMenu('c-swiggy', auth);
    const brownie = menu.items.find((i) => i.name === 'Chocolate Brownie')!;
    expect(brownie.problems).toEqual(['NO_IMAGE']);
    expect(brownie.listed).toBe(true);
    const whisky = menu.items.find((i) => i.name === 'Whisky')!;
    expect(whisky).toMatchObject({ listed: false, problems: ['NO_FOOD_TYPE', 'LIQUOR'] });
    expect(menu.summary).toEqual({ listed: 3, problems: 1 }); // liquor is not listed and not a blocking problem
  });

  it('counts a ProductImage row as an image', async () => {
    const { svc, repo } = setup();
    repo.products_[2].images = [{ id: 'img1' }];
    const menu = await svc.getMenu('c-swiggy', auth);
    expect(menu.items.find((i) => i.name === 'Chocolate Brownie')!.hasImage).toBe(true);
    expect(menu.summary.problems).toBe(0);
  });

  it('uses the outlet price, then the channel override (which wins over the markup)', async () => {
    const { svc, repo } = setup();
    repo.outletRows_ = [{ outletId: 'o1', productId: 'p-biryani', price: D(400), listed: true, is86: false }];
    repo.items = [{ channelId: 'c-swiggy', productId: 'p-pbm', variantId: '', price: D(399), listed: true }];
    const menu = await svc.getMenu('c-swiggy', auth);
    expect(menu.items.find((i) => i.name === 'Chicken Biryani')).toMatchObject({ outletPrice: '400.00', channelPrice: '440.00', override: null });
    expect(menu.items.find((i) => i.name === 'Paneer Butter Masala')).toMatchObject({ outletPrice: '340.00', channelPrice: '399.00', override: '399.00' });
    // Zomato has no markup and no override: the outlet price.
    const zomato = await svc.getMenu('c-zomato', auth);
    expect(zomato.items.find((i) => i.name === 'Paneer Butter Masala')!.channelPrice).toBe('340.00');
  });

  it('one row per active variant at its outlet price; a product the outlet does not list is left out', async () => {
    const { svc, repo } = setup();
    repo.products_.push(product('p-lassi', 'Lassi', 60, { variants: [{ id: 'v-s', name: 'Small', price: D(60) }, { id: 'v-l', name: 'Large', price: D(90) }] }));
    repo.variantPrices = [{ variantId: 'v-l', price: D(100) }];
    repo.outletRows_ = [{ outletId: 'o1', productId: 'p-pbm', price: null, listed: false, is86: false }];
    repo.items = [{ channelId: 'c-swiggy', productId: 'p-lassi', variantId: 'v-s', price: null, listed: false }];
    const menu = await svc.getMenu('c-swiggy', auth);
    expect(menu.items.find((i) => i.name === 'Paneer Butter Masala')).toBeUndefined();
    expect(menu.items.find((i) => i.name === 'Lassi (Small)')).toMatchObject({ variantId: 'v-s', outletPrice: '60.00', channelPrice: '65.00', listed: false });
    expect(menu.items.find((i) => i.name === 'Lassi (Large)')).toMatchObject({ variantId: 'v-l', outletPrice: '100.00', channelPrice: '110.00', listed: true });
    expect(menu.items.find((i) => i.name === 'Lassi')).toBeUndefined();
  });

  it('flags products without a category or food type, and leaves out products not on DELIVERY', async () => {
    const { svc, repo } = setup();
    repo.products_.push(product('p-x', 'Mystery', 100, { categoryId: null, category: null, foodType: null }), product('p-pos', 'POS only', 50, { channels: ['POS'] }));
    const menu = await svc.getMenu('c-swiggy', auth);
    expect(menu.items.find((i) => i.name === 'Mystery')!.problems).toEqual(['NO_FOOD_TYPE', 'NO_CATEGORY']);
    expect(menu.items.find((i) => i.name === 'POS only')).toBeUndefined();
  });

  it('404s another outlet channel', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.getMenu('c-swiggy', { ...auth, outletId: 'other' }))).code).toBe('CHANNEL_NOT_FOUND');
  });
});

describe('PUT menu', () => {
  it('sets an override and unlists; clears back to no row', async () => {
    const { svc, repo } = setup();
    expect(await svc.putMenu('c-swiggy', { changes: [{ productId: 'p-biryani', price: '425' }, { productId: 'p-pbm', listed: false }] }, auth)).toEqual({ updated: 2 });
    expect(repo.items).toEqual([
      expect.objectContaining({ tenantId: 't1', channelId: 'c-swiggy', productId: 'p-biryani', variantId: '', listed: true }),
      expect.objectContaining({ productId: 'p-pbm', price: null, listed: false }),
    ]);
    expect(repo.items[0].price.toFixed(2)).toBe('425.00');
    await svc.putMenu('c-swiggy', { changes: [{ productId: 'p-biryani', price: null }, { productId: 'p-pbm', listed: true }] }, auth);
    expect(repo.items).toEqual([]);
  });

  it('keeps the other field when only one is sent; the last change per item wins', async () => {
    const { svc, repo } = setup();
    await svc.putMenu('c-swiggy', { changes: [{ productId: 'p-pbm', price: '350', listed: false }] }, auth);
    await svc.putMenu('c-swiggy', { changes: [{ productId: 'p-pbm', listed: true }] }, auth);
    expect(repo.items[0].price.toFixed(2)).toBe('350.00');
    expect(repo.items[0].listed).toBe(true);
    await svc.putMenu('c-swiggy', { changes: [{ productId: 'p-pbm', price: '360' }, { productId: 'p-pbm', price: '370' }] }, auth);
    expect(repo.items[0].price.toFixed(2)).toBe('370.00');
  });

  it('validates products and variants', async () => {
    const { svc, repo } = setup();
    repo.products_.push(product('p-lassi', 'Lassi', 60, { variants: [{ id: 'v-s', name: 'Small', price: D(60) }] }));
    expect((await codeOf(svc.putMenu('c-swiggy', { changes: [{ productId: 'ghost', listed: false }] }, auth))).code).toBe('PRODUCT_NOT_FOUND');
    expect((await codeOf(svc.putMenu('c-swiggy', { changes: [{ productId: 'p-lassi', variantId: 'v-zzz', listed: false }] }, auth))).code).toBe('VARIANT_NOT_FOUND');
    expect((await codeOf(svc.putMenu('c-swiggy', { changes: [{ productId: 'p-lassi', listed: false }] }, auth))).code).toBe('VARIANT_REQUIRED');
    await svc.putMenu('c-swiggy', { changes: [{ productId: 'p-lassi', variantId: 'v-s', listed: false }] }, auth);
    expect(repo.items[0]).toMatchObject({ productId: 'p-lassi', variantId: 'v-s', listed: false });
  });
});

describe('publish', () => {
  it('refuses with MENU_HAS_PROBLEMS and lists the problem items', async () => {
    const { svc, jobs } = setup();
    const err = await codeOf(svc.publish('c-swiggy', {}, auth));
    expect(err).toMatchObject({ status: 409, code: 'MENU_HAS_PROBLEMS' });
    expect(err.details.items).toEqual([{ productId: 'p-brownie', variantId: null, name: 'Chocolate Brownie', problems: ['NO_IMAGE'] }]);
    expect(jobs).toHaveLength(0);
  });

  it('force publishes without the problem items and never includes liquor', async () => {
    const { svc, jobs, repo, audit } = setup();
    const now = new Date('2026-12-20T10:00:00Z');
    const res = await svc.publish('c-swiggy', { force: true }, auth, now);
    expect(res).toEqual({ jobId: 'job1', published: 2, skipped: [{ productId: 'p-brownie', variantId: null, name: 'Chocolate Brownie', problems: ['NO_IMAGE'] }] });
    expect(jobs).toHaveLength(1);
    const job = jobs[0];
    expect(job).toMatchObject({ channelId: 'c-swiggy', kind: 'MENU_PUBLISH', tenantId: 't1', outletId: 'o1' });
    expect(job.payload.storeRefId).toBe('MAIN');
    expect(job.payload.items.map((i: any) => [i.refId, i.price, i.title])).toEqual([
      ['p-biryani', '420.00', 'Chicken Biryani'],
      ['p-pbm', '375.00', 'Paneer Butter Masala'],
    ]);
    expect(JSON.stringify(job.payload)).not.toContain('Whisky');
    expect(repo.published).toEqual([{ channelId: 'c-swiggy', at: now }]);
    expect(audit.record).toHaveBeenCalledTimes(1);
  });

  it('publishes everything when there are no problems, and marks 86d items unavailable', async () => {
    const { svc, jobs, repo } = setup();
    repo.products_[2].imageUrl = '/img/brownie.jpg';
    repo.outletRows_ = [{ outletId: 'o1', productId: 'p-pbm', price: null, listed: true, is86: true }];
    const res = await svc.publish('c-swiggy', {}, auth);
    expect(res).toMatchObject({ published: 3, skipped: [] });
    expect(jobs[0].payload.items.find((i: any) => i.refId === 'p-pbm').available).toBe(false);
    expect(jobs[0].payload.items.find((i: any) => i.refId === 'p-biryani').available).toBe(true);
  });

  it('includes modifier groups shown on delivery with marked-up option prices', async () => {
    const { svc, jobs, repo } = setup();
    repo.products_[2].imageUrl = '/img/brownie.jpg';
    repo.products_[0].modifierGroups = [{ groupId: 'g1' }];
    repo.groups_ = [{ id: 'g1', name: 'Extras', minSelect: 0, maxSelect: 2, options: [{ id: 'opt1', name: 'Raita', priceDelta: D(20) }] }];
    await svc.publish('c-swiggy', {}, auth);
    expect(jobs[0].payload.optionGroups).toEqual([{ refId: 'g1', title: 'Extras', minSelect: 0, maxSelect: 2, itemRefIds: ['p-biryani'] }]);
    expect(jobs[0].payload.options).toEqual([{ refId: 'opt1', title: 'Raita', price: '20.00', groupRefIds: ['g1'] }]); // 22 rounds to the nearest 5 = 20
  });

  it('refuses own ordering and an empty menu', async () => {
    const { svc, repo } = setup();
    expect((await codeOf(svc.publish('c-own', {}, auth))).code).toBe('CHANNEL_NOT_PUBLISHABLE');
    repo.products_ = [];
    expect((await codeOf(svc.publish('c-swiggy', { force: true }, auth))).code).toBe('MENU_EMPTY');
  });
});

describe('86 toggles', () => {
  it('queues an ITEM_TOGGLE disable for Swiggy and Zomato, not for own ordering', async () => {
    const { svc, jobs } = setup();
    await svc.toggleForAvailability('o1', ['p-pbm'], false);
    expect(jobs.map((j) => [j.channelId, j.kind, j.payload])).toEqual([
      ['c-swiggy', 'ITEM_TOGGLE', { storeRefId: 'MAIN', itemRefs: ['p-pbm'], optionRefs: [], enable: false }],
      ['c-zomato', 'ITEM_TOGGLE', { storeRefId: 'MAIN', itemRefs: ['p-pbm'], optionRefs: [], enable: false }],
    ]);
    expect(jobs[0]).toMatchObject({ tenantId: 't1', outletId: 'o1' });
  });

  it('back in stock queues enable', async () => {
    const { svc, jobs } = setup();
    await svc.toggleForAvailability('o1', ['p-pbm'], true);
    expect(jobs.map((j) => j.payload.enable)).toEqual([true, true]);
  });

  it('runs through the OnlineHooks binding', async () => {
    const { hooks, jobs } = setup();
    await hooks.onAvailabilityChanged('o1', ['p-biryani'], false);
    expect(jobs).toHaveLength(2);
  });

  it('skips disabled channels, other outlets, non-DELIVERY and liquor products, and unlisted items', async () => {
    const { svc, jobs, repo } = setup();
    repo.channels[1] = { ...ZOMATO, enabled: false };
    repo.products_.push(product('p-pos', 'POS only', 50, { channels: ['POS'] }));
    await svc.toggleForAvailability('o2', ['p-pbm'], false);
    expect(jobs).toHaveLength(0);
    await svc.toggleForAvailability('o1', ['p-whisky', 'p-pos'], false);
    expect(jobs).toHaveLength(0);
    repo.items = [{ channelId: 'c-swiggy', productId: 'p-pbm', variantId: '', price: null, listed: false }];
    await svc.toggleForAvailability('o1', ['p-pbm'], false);
    expect(jobs).toHaveLength(0); // Swiggy does not list it and Zomato is disabled
  });

  it('toggles every active variant of a product', async () => {
    const { svc, jobs, repo } = setup();
    repo.products_.push(product('p-lassi', 'Lassi', 60, { variants: [{ id: 'v-s', name: 'Small', price: D(60) }, { id: 'v-l', name: 'Large', price: D(90) }] }));
    repo.items = [{ channelId: 'c-swiggy', productId: 'p-lassi', variantId: 'v-l', price: null, listed: false }];
    await svc.toggleForAvailability('o1', ['p-lassi'], false);
    expect(jobs.find((j) => j.channelId === 'c-swiggy')!.payload.itemRefs).toEqual(['p-lassi:v-s']);
    expect(jobs.find((j) => j.channelId === 'c-zomato')!.payload.itemRefs).toEqual(['p-lassi:v-s', 'p-lassi:v-l']);
  });

  it('splits more than 400 refs into several jobs', async () => {
    const { svc, jobs, repo } = setup();
    repo.channels = [SWIGGY];
    repo.products_ = Array.from({ length: 850 }, (_, i) => product(`p${i}`, `Item ${i}`, 10));
    await svc.toggleForAvailability('o1', repo.products_.map((p) => p.id), false);
    expect(jobs.map((j) => j.payload.itemRefs.length)).toEqual([400, 400, 50]);
  });
});
