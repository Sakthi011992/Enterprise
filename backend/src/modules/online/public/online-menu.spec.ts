import { buildCatalogue, groupByCategory, quoteCart, resolveCart, asHours, CatalogueInput } from './online-menu';
import { D, FakeOnlineRepo, ownChannel } from './online-public-test-kit';

async function catalogue(over: Partial<CatalogueInput> = {}, mutate?: (r: FakeOnlineRepo) => void) {
  const repo = new FakeOnlineRepo();
  mutate?.(repo);
  const data = await repo.catalogueData('o1', 'ch-own');
  return buildCatalogue({ ...data, markupPercent: D(0), rounding: 'NONE', globalTaxRate: null, ...over });
}

describe('buildCatalogue', () => {
  it('lists only food on DELIVERY that the outlet and channel list; liquor, unlisted and non-DELIVERY never', async () => {
    const ids = (await catalogue()).map((i) => i.productId).sort();
    expect(ids).toEqual(['biryani', 'dosa', 'peanuts', 'pbm', 'thali', 'wings'].sort());
    expect(ids).not.toContain('whisky'); // liquor by category tax class
    expect(ids).not.toContain('beer'); // liquor by the product's own class
    expect(ids).not.toContain('brownie'); // unlisted at the outlet
    expect(ids).not.toContain('tikka'); // unlisted on the channel
    expect(ids).not.toContain('combo-pos'); // not on DELIVERY
  });

  it('shows 86d items as unavailable and the rest as available', async () => {
    const items = await catalogue();
    expect(items.find((i) => i.productId === 'wings')?.available).toBe(false);
    expect(items.find((i) => i.productId === 'pbm')?.available).toBe(true);
  });

  it('prices at outlet price + markup rounded (380 -> 420, 340 -> 375 at +10 % NEAREST_5)', async () => {
    const items = await catalogue({ markupPercent: D(10), rounding: 'NEAREST_5' });
    expect(items.find((i) => i.productId === 'biryani')?.price.toFixed(2)).toBe('420.00');
    expect(items.find((i) => i.productId === 'pbm')?.price.toFixed(2)).toBe('375.00');
  });

  it('uses the outlet price override, and the channel override over both', async () => {
    const items = await catalogue({}, (r) => {
      r.productOutlets.push({ productId: 'pbm', price: D(360), listed: true, is86: false });
      r.channelItems.push({ productId: 'biryani', variantId: '', price: D(399), listed: true });
    });
    expect(items.find((i) => i.productId === 'pbm')?.price.toFixed(2)).toBe('360.00');
    expect(items.find((i) => i.productId === 'biryani')?.price.toFixed(2)).toBe('399.00');
  });

  it('keeps only modifier groups shown on DELIVERY, and prices variants (default variant on the card)', async () => {
    const dosa = (await catalogue()).find((i) => i.productId === 'dosa')!;
    expect(dosa.modifierGroups.map((g) => g.id)).toEqual(['g-extra']);
    expect(dosa.variants.map((v) => [v.variantId, v.price.toFixed(2)])).toEqual([['dosa-s', '100.00'], ['dosa-l', '140.00']]);
    expect(dosa.price.toFixed(2)).toBe('100.00');
  });

  it('applies variant outlet prices and hides variants unlisted on the channel; drops a product with none left', async () => {
    const items = await catalogue({}, (r) => {
      r.variantPrices.push({ variantId: 'dosa-l', price: D(150) });
      r.channelItems.push({ productId: 'dosa', variantId: 'dosa-s', price: null, listed: false });
    });
    const dosa = items.find((i) => i.productId === 'dosa')!;
    expect(dosa.variants.map((v) => [v.variantId, v.price.toFixed(2)])).toEqual([['dosa-l', '150.00']]);
    const none = await catalogue({}, (r) => {
      r.channelItems.push({ productId: 'dosa', variantId: 'dosa-s', price: null, listed: false }, { productId: 'dosa', variantId: 'dosa-l', price: null, listed: false });
    });
    expect(none.find((i) => i.productId === 'dosa')).toBeUndefined();
  });

  it('takes the GST rate from the class, else the product percentage, else the global rate', async () => {
    const items = await catalogue({ globalTaxRate: D(12) }, (r) => {
      const p = r.products.find((x) => x.row.id === 'peanuts')!.row;
      p.category = { ...p.category!, taxClass: null };
      p.taxPercentage = D(18);
      const t = r.products.find((x) => x.row.id === 'thali')!.row;
      t.category = { ...t.category!, taxClass: null };
    });
    expect(items.find((i) => i.productId === 'pbm')?.taxRate.toFixed(2)).toBe('5.00');
    expect(items.find((i) => i.productId === 'peanuts')?.taxRate.toFixed(2)).toBe('18.00');
    expect(items.find((i) => i.productId === 'thali')?.taxRate.toFixed(2)).toBe('12.00');
  });

  it('groups by category in menu order', async () => {
    const cats = groupByCategory(await catalogue());
    expect(cats.map((c) => c.name)).toEqual(['Starters', 'Mains']);
    expect(cats[1].items.map((i) => i.name)).toEqual(['Chicken Biryani', 'Dosa', 'Paneer Butter Masala', 'Thali']);
  });
});

describe('resolveCart', () => {
  it('flags unknown, 86d, variant and option problems per line', async () => {
    const cat = await catalogue();
    const { lines, lineErrors } = resolveCart(
      [
        { productId: 'nope', qty: 1 },
        { productId: 'wings', qty: 1 },
        { productId: 'dosa', qty: 1 },
        { productId: 'dosa', variantId: 'x', qty: 1 },
        { productId: 'pbm', variantId: 'dosa-s', qty: 1 },
        { productId: 'dosa', variantId: 'dosa-s', qty: 1, modifierOptionIds: ['ex-x'] },
        { productId: 'dosa', variantId: 'dosa-s', qty: 1, modifierOptionIds: ['ex-cheese', 'ex-ghee', 'ex-cheese'] },
        { productId: 'thali', qty: 1 },
        { productId: 'thali', qty: 1, modifierOptionIds: ['rice-w', 'rice-j'] },
        { productId: 'pbm', qty: 2 },
      ],
      cat,
    );
    expect(lineErrors).toEqual([
      { index: 0, code: 'ITEM_UNAVAILABLE' },
      { index: 1, code: 'ITEM_86' },
      { index: 2, code: 'VARIANT_REQUIRED' },
      { index: 3, code: 'VARIANT_INVALID' },
      { index: 4, code: 'VARIANT_INVALID' },
      { index: 5, code: 'OPTION_INVALID' },
      { index: 6, code: 'OPTION_INVALID' },
      { index: 7, code: 'OPTION_REQUIRED' },
      { index: 8, code: 'OPTION_TOO_MANY' },
    ]);
    expect(lines).toHaveLength(1);
  });

  it('prices variants and modifiers into the line', async () => {
    const cat = await catalogue();
    const { lines, lineErrors } = resolveCart([{ productId: 'dosa', variantId: 'dosa-l', qty: 2, modifierOptionIds: ['ex-cheese'] }], cat);
    expect(lineErrors).toEqual([]);
    expect(lines[0].unitPrice.toFixed(2)).toBe('140.00');
    expect(lines[0].variantName).toBe('Masala');
    expect(lines[0].modifiers.map((m) => m.price.toFixed(2))).toEqual(['30.00']);
  });
});

describe('quoteCart (exit test numbers)', () => {
  const channel = (over: Record<string, unknown> = {}) => {
    const c = ownChannel(over);
    return {
      pickupEnabled: c.pickupEnabled, deliveryEnabled: c.deliveryEnabled, deliveryPincodes: c.deliveryPincodes,
      deliveryFee: c.deliveryFee, freeDeliveryAbove: c.freeDeliveryAbove, minOrder: c.minOrder, packagingCharge: c.packagingCharge,
    };
  };
  const cartOf = async (productId: string, qty: number) => resolveCart([{ productId, qty }], await catalogue()).lines;

  it('680 + packaging 20 + delivery 40 = 740, GST 37, total 777', async () => {
    const q = quoteCart(await cartOf('pbm', 2), 'DELIVERY', '641004', channel(), null);
    expect([q.quote.subtotal, q.quote.packaging, q.quote.deliveryFee, q.quote.tax, q.quote.total].map((x) => x.toFixed(2))).toEqual(['680.00', '20.00', '40.00', '37.00', '777.00']);
    expect(q.errors).toEqual([]);
  });

  it('delivery is free from 1,000', async () => {
    const q = quoteCart(await cartOf('pbm', 3), 'DELIVERY', '641002', channel(), null);
    expect(q.quote.deliveryFee.toFixed(2)).toBe('0.00');
    expect(q.quote.total.toFixed(2)).toBe('1092.00'); // (1020 + 20) x 1.05
  });

  it('refuses a small order, an unserved pincode and a disabled mode', async () => {
    expect(quoteCart(await cartOf('peanuts', 1), 'PICKUP', null, channel(), null).errors).toEqual(['MIN_ORDER']);
    expect(quoteCart(await cartOf('pbm', 2), 'DELIVERY', '641035', channel(), null).errors).toEqual(['PINCODE']);
    expect(quoteCart(await cartOf('pbm', 2), 'DELIVERY', '641004', channel({ deliveryEnabled: false }), null).errors).toEqual(['DELIVERY_OFF']);
    expect(quoteCart(await cartOf('pbm', 2), 'PICKUP', null, channel({ pickupEnabled: false }), null).errors).toEqual(['PICKUP_OFF']);
  });

  it('an empty cart is an error; GST follows the highest rate in the cart', async () => {
    expect(quoteCart([], 'PICKUP', null, channel({ minOrder: D(0) }), null).errors).toEqual(['EMPTY_CART']);
    const lines = await cartOf('pbm', 2);
    lines[0] = { ...lines[0], taxRate: D(18) };
    expect(quoteCart(lines, 'PICKUP', null, channel(), null).quote.tax.toFixed(2)).toBe('126.00'); // (680 + 20) x 18 %
  });
});

describe('asHours', () => {
  it('drops malformed entries and non-arrays', () => {
    expect(asHours(null)).toBeNull();
    expect(asHours({})).toBeNull();
    expect(asHours([{ day: 1, open: '11:00', close: '23:30' }, { day: 9, open: '11:00', close: '23:30' }, { day: 2, open: '25:00', close: '23:30' }, null])).toEqual([
      { day: 1, open: '11:00', close: '23:30' },
    ]);
  });
});
