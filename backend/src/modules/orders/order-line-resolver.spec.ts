import { Prisma } from '@prisma/client';
import { OrderLineResolver, LineContext } from './order-line-resolver';

const D = (v: string | number) => new Prisma.Decimal(v);
const TX = {} as Prisma.TransactionClient;

interface OutletRow {
  productId: string;
  outletId: string;
  price: Prisma.Decimal | null;
  listed: boolean;
  is86: boolean;
}

/** In-memory stand-in for the OrdersRepository reads the resolver uses. */
function setup(opts: {
  outletRows?: OutletRow[];
  variantPrices?: { variantId: string; outletId: string; price: Prisma.Decimal }[];
  comboRows?: { comboId: string; outletId: string; price: Prisma.Decimal | null; listed: boolean }[];
} = {}) {
  const products = new Map([
    ['p-mojito', { id: 'p-mojito', name: 'Classic Mojito', price: D(350), categoryId: null, taxClassId: null, taxPercentage: null, isActive: true, deletedAt: null }],
    ['p-wings', { id: 'p-wings', name: 'Chicken Wings', price: D(280), categoryId: null, taxClassId: null, taxPercentage: null, isActive: true, deletedAt: null }],
  ]);
  const repo = {
    findProduct: async (_tx: unknown, id: string) => products.get(id) ?? null,
    findProductsFull: async (_tx: unknown, ids: string[]) => ids.map((i) => products.get(i)).filter(Boolean),
    findVariant: async (_tx: unknown, id: string, productId: string) =>
      id === 'v-large' && productId === 'p-mojito' ? { id, name: 'Large', price: D(450) } : null,
    findCategory: async () => null,
    findTaxClass: async () => null,
    productModifierGroupIds: async () => [] as string[],
    modifierGroupsWithOptions: async () => [] as never[],
    findCombo: async (_tx: unknown, id: string) =>
      id === 'cb1'
        ? { id, name: 'Combo', price: D(500), taxClassId: null, days: [0, 1, 2, 3, 4, 5, 6], startTime: null, endTime: null, items: [{ productId: 'p-mojito' }, { productId: 'p-wings' }] }
        : null,
    findProductOutlet: async (_tx: unknown, productId: string, outletId: string) =>
      (opts.outletRows ?? []).find((r) => r.productId === productId && r.outletId === outletId) ?? null,
    findProductOutlets: async (_tx: unknown, ids: string[], outletId: string) =>
      (opts.outletRows ?? []).filter((r) => ids.includes(r.productId) && r.outletId === outletId),
    findVariantOutletPrice: async (_tx: unknown, variantId: string, outletId: string) =>
      (opts.variantPrices ?? []).find((r) => r.variantId === variantId && r.outletId === outletId) ?? null,
    findComboOutlet: async (_tx: unknown, comboId: string, outletId: string) =>
      (opts.comboRows ?? []).find((r) => r.comboId === comboId && r.outletId === outletId) ?? null,
  };
  const tax = { resolveRate: (_p: unknown, g: Prisma.Decimal) => g };
  const resolver = new OrderLineResolver(repo as never, tax as never);
  const ctx = (outletId: string | null): LineContext => ({
    outletId,
    timezone: 'Asia/Kolkata',
    now: new Date('2026-11-25T12:30:00Z'),
    globalTax: D(0),
    rules: [],
    areaMarkupPercent: D(0),
  });
  return { resolver, ctx };
}

const row = (over: Partial<OutletRow>): OutletRow => ({ productId: 'p-mojito', outletId: 'roof', price: null, listed: true, is86: false, ...over });
const item = (over: Record<string, unknown> = {}) => ({ productId: 'p-mojito', quantity: 1, ...over }) as never;

describe('OrderLineResolver per-outlet menu', () => {
  it('uses the base price when the outlet has no row', async () => {
    const { resolver, ctx } = setup();
    const line = await resolver.resolve(TX, item(), ctx('main'));
    expect(line.unitPrice.toFixed(2)).toBe('350.00');
  });

  it('uses the outlet price (Rooftop 385, Main 350)', async () => {
    const { resolver, ctx } = setup({ outletRows: [row({ price: D(385) })] });
    expect((await resolver.resolve(TX, item(), ctx('roof'))).unitPrice.toFixed(2)).toBe('385.00');
    expect((await resolver.resolve(TX, item(), ctx('main'))).unitPrice.toFixed(2)).toBe('350.00');
  });

  it('uses the outlet price of a variant, falling back to the variant base price', async () => {
    const { resolver, ctx } = setup({ variantPrices: [{ variantId: 'v-large', outletId: 'roof', price: D(495) }] });
    expect((await resolver.resolve(TX, item({ variantId: 'v-large' }), ctx('roof'))).unitPrice.toFixed(2)).toBe('495.00');
    expect((await resolver.resolve(TX, item({ variantId: 'v-large' }), ctx('main'))).unitPrice.toFixed(2)).toBe('450.00');
  });

  it('refuses a product that is not listed at the outlet with ITEM_UNAVAILABLE', async () => {
    const { resolver, ctx } = setup({ outletRows: [row({ outletId: 'pol', listed: false })] });
    await expect(resolver.resolve(TX, item(), ctx('pol'))).rejects.toMatchObject({ response: { code: 'ITEM_UNAVAILABLE' } });
    await expect(resolver.resolve(TX, item(), ctx('main'))).resolves.toBeDefined();
  });

  it('refuses a product that is 86 at the outlet with ITEM_86, only there', async () => {
    const { resolver, ctx } = setup({ outletRows: [row({ productId: 'p-wings', is86: true })] });
    await expect(resolver.resolve(TX, item({ productId: 'p-wings' }), ctx('roof'))).rejects.toMatchObject({ response: { code: 'ITEM_86' } });
    await expect(resolver.resolve(TX, item({ productId: 'p-wings' }), ctx('main'))).resolves.toBeDefined();
  });

  it('prices a combo with the outlet override', async () => {
    const { resolver, ctx } = setup({ comboRows: [{ comboId: 'cb1', outletId: 'roof', price: D(550), listed: true }] });
    expect((await resolver.resolve(TX, { comboId: 'cb1', quantity: 1 } as never, ctx('roof'))).unitPrice.toFixed(2)).toBe('550.00');
    expect((await resolver.resolve(TX, { comboId: 'cb1', quantity: 1 } as never, ctx('main'))).unitPrice.toFixed(2)).toBe('500.00');
  });

  it('refuses a combo that is not listed at the outlet with COMBO_UNAVAILABLE', async () => {
    const { resolver, ctx } = setup({ comboRows: [{ comboId: 'cb1', outletId: 'pol', price: null, listed: false }] });
    await expect(resolver.resolve(TX, { comboId: 'cb1', quantity: 1 } as never, ctx('pol'))).rejects.toMatchObject({ response: { code: 'COMBO_UNAVAILABLE' } });
  });

  it('refuses a combo with a part that is unlisted or 86 at the outlet', async () => {
    const { resolver, ctx } = setup({
      outletRows: [row({ outletId: 'pol', listed: false }), row({ productId: 'p-wings', outletId: 'roof', is86: true })],
    });
    await expect(resolver.resolve(TX, { comboId: 'cb1', quantity: 1 } as never, ctx('pol'))).rejects.toMatchObject({ response: { code: 'COMBO_UNAVAILABLE' } });
    await expect(resolver.resolve(TX, { comboId: 'cb1', quantity: 1 } as never, ctx('roof'))).rejects.toMatchObject({ response: { code: 'COMBO_UNAVAILABLE' } });
    await expect(resolver.resolve(TX, { comboId: 'cb1', quantity: 1 } as never, ctx('main'))).resolves.toBeDefined();
  });
});
