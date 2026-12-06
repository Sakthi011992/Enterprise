import { Prisma } from '@prisma/client';
import type { AuthUser } from '../../common/decorators/current-user.decorator';
import { MenuOutletsService } from './menu-outlets.service';

const D = (v: string | number) => new Prisma.Decimal(v);

const central = {
  userId: 'u1',
  tenantId: 't1',
  outletId: 'main',
  permissions: { 'menu.central': { level: 'EDIT', limit: null }, 'menu.edit': { level: 'EDIT', limit: null } },
} as unknown as AuthUser;
const outletAdmin = {
  userId: 'u2',
  tenantId: 't1',
  outletId: 'roof',
  permissions: { 'menu.edit': { level: 'EDIT', limit: null } },
} as unknown as AuthUser;

function setup(ownership: 'COMPANY_OWNED' | 'FRANCHISE' = 'COMPANY_OWNED') {
  const products = [
    {
      id: 'p-mojito',
      name: 'Classic Mojito',
      price: D(350),
      categoryId: 'c-cocktails',
      category: { name: 'Cocktails' },
      variants: [{ id: 'v-large', name: 'Large', price: D(450) }],
    },
    { id: 'p-wings', name: 'Chicken Wings', price: D(282), categoryId: 'c-bites', category: { name: 'Bites' }, variants: [] },
  ];
  const outlets = [
    { id: 'main', name: 'Main outlet', code: 'MAIN' },
    { id: 'roof', name: 'Rooftop bar', code: 'ROOF' },
  ];
  const writes: string[] = [];
  const audits: any[] = [];
  const events: any[][] = [];
  const repo = {
    transaction: jest.fn(async (fn: (tx: unknown) => unknown) => fn({})),
    outlets: jest.fn(async (ids: string[]) => outlets.filter((o) => ids.includes(o.id))),
    currentOutletOwnership: jest.fn(async () => ({ ownership })),
    products: jest.fn(async (f: { categoryIds?: string[]; productIds?: string[] } = {}) =>
      f.categoryIds?.length || f.productIds?.length
        ? products.filter((p: any) => f.categoryIds?.includes(p.categoryId) || f.productIds?.includes(p.id))
        : products,
    ),
    combos: jest.fn(async () => [{ id: 'cb1', name: 'Beer bucket', price: D(1200) }]),
    productRows: jest.fn(async (outletIds: string[]) => [
      { productId: 'p-mojito', outletId: 'roof', price: D(385), listed: true, is86: false },
      { productId: 'p-wings', outletId: 'roof', price: null, listed: true, is86: true },
    ].filter((r) => outletIds.includes(r.outletId))),
    variantRows: jest.fn(async (outletIds: string[]) => [{ variantId: 'v-large', outletId: 'roof', price: D(495) }].filter((r) => outletIds.includes(r.outletId))),
    comboRows: jest.fn(async (outletIds: string[]) => [{ comboId: 'cb1', outletId: 'roof', price: null, listed: false }].filter((r) => outletIds.includes(r.outletId))),
    countProducts: jest.fn(async (ids: string[]) => ids.filter((i) => i !== 'ghost').length),
    countVariants: jest.fn(async (_t: string, ids: string[]) => ids.length),
    countCombos: jest.fn(async (ids: string[]) => ids.length),
    upsertProduct: jest.fn(async (_tx: unknown, _t: string, id: string, outletId: string, patch: any) => {
      writes.push(`product:${id}@${outletId}:${patch.price === undefined ? '-' : patch.price === null ? 'null' : patch.price.toFixed(2)}:${patch.listed ?? '-'}`);
    }),
    upsertVariant: jest.fn(async (_tx: unknown, _t: string, id: string, outletId: string, price: Prisma.Decimal) => {
      writes.push(`variant:${id}@${outletId}:${price.toFixed(2)}`);
    }),
    clearVariant: jest.fn(async (_tx: unknown, id: string, outletId: string) => {
      writes.push(`variant:${id}@${outletId}:clear`);
    }),
    upsertCombo: jest.fn(async (_tx: unknown, _t: string, id: string, outletId: string, patch: any) => {
      writes.push(`combo:${id}@${outletId}:${patch.price === undefined ? '-' : patch.price}:${patch.listed ?? '-'}`);
    }),
  };
  const scope = { hoScope: jest.fn(async () => ['main', 'roof']) };
  const audit = { record: jest.fn(async (_tx: unknown, e: unknown) => audits.push(e)) };
  const realtime = { publish: jest.fn((e: any[]) => events.push(e)) };
  const service = new MenuOutletsService(repo as never, scope as never, audit as never, realtime as never);
  return { service, repo, writes, audits, events, scope };
}

describe('MenuOutletsService.matrix', () => {
  it('returns outlets, product rows with cells, size rows and combos', async () => {
    const { service } = setup();
    const m = await service.matrix(central, {});
    expect(m.outlets.map((o) => o.code)).toEqual(['MAIN', 'ROOF']);
    const mojito = m.rows.find((r) => r.productId === 'p-mojito')!;
    expect(mojito).toMatchObject({ basePrice: '350.00', categoryName: 'Cocktails' });
    expect(mojito.cells).toEqual([
      { outletId: 'main', price: null, listed: true, is86: false },
      { outletId: 'roof', price: '385.00', listed: true, is86: false },
    ]);
    expect(mojito.variants[0].cells).toEqual([
      { outletId: 'main', price: null },
      { outletId: 'roof', price: '495.00' },
    ]);
    expect(m.rows.find((r) => r.productId === 'p-wings')!.cells[1].is86).toBe(true);
    expect(m.combos[0].cells[1]).toEqual({ outletId: 'roof', price: null, listed: false });
  });

  it('narrows to the requested outlets inside the caller scope', async () => {
    const { service } = setup();
    const m = await service.matrix(central, { outletIds: 'roof,elsewhere' });
    expect(m.outlets.map((o) => o.id)).toEqual(['roof']);
  });

  it('shows a caller without menu.central only the current outlet', async () => {
    const { service, repo } = setup();
    await service.matrix(outletAdmin, {});
    expect(repo.outlets).toHaveBeenCalledWith(['roof']);
    await expect(service.matrix(outletAdmin, { outletIds: 'main' })).rejects.toMatchObject({ response: { code: 'OUTLET_SCOPE' } });
  });

  it('limits a franchise session to its own outlet even with menu.central', async () => {
    const { service, repo } = setup('FRANCHISE');
    await service.matrix(central, {});
    expect(repo.outlets).toHaveBeenCalledWith(['main']);
  });
});

describe('MenuOutletsService.apply', () => {
  it('writes price, listing and size prices, audits and emits menu.updated per outlet', async () => {
    const { service, writes, audits, events } = setup();
    const res = await service.apply(central, {
      changes: [
        { outletId: 'roof', productId: 'p-mojito', price: '390.00' },
        { outletId: 'roof', productId: 'p-mojito', listed: false },
        { outletId: 'roof', variantId: 'v-large', price: null },
        { outletId: 'main', comboId: 'cb1', price: '1300' },
      ],
    });
    expect(res).toEqual({ updated: 3 }); // the two product changes merge
    expect(writes).toEqual(['product:p-mojito@roof:390.00:false', 'variant:v-large@roof:clear', 'combo:cb1@main:1300:-']);
    expect(audits.map((a) => [a.action, a.entityId])).toEqual([
      ['menu.outletPrice', 'roof'],
      ['menu.outletPrice', 'main'],
    ]);
    expect(events[0].map((e: any) => [e.outletId, e.event])).toEqual([
      ['roof', 'menu.updated'],
      ['main', 'menu.updated'],
    ]);
  });

  it('clears an override with price null without touching listing', async () => {
    const { service, writes } = setup();
    await service.apply(central, { changes: [{ outletId: 'roof', productId: 'p-mojito', price: null }] });
    expect(writes).toEqual(['product:p-mojito@roof:null:-']);
  });

  it('refuses an outlet outside the caller scope with OUTLET_SCOPE (menu.edit callers: current outlet only)', async () => {
    const { service, writes } = setup();
    await expect(
      service.apply(outletAdmin, { changes: [{ outletId: 'main', productId: 'p-mojito', price: '1' }] }),
    ).rejects.toMatchObject({ response: { code: 'OUTLET_SCOPE' }, status: 403 });
    expect(writes).toHaveLength(0);
    await expect(
      service.apply(outletAdmin, { changes: [{ outletId: 'roof', productId: 'p-mojito', price: '399' }] }),
    ).resolves.toEqual({ updated: 1 });
  });

  it('needs exactly one target and something to change', async () => {
    const { service } = setup();
    await expect(service.apply(central, { changes: [{ outletId: 'roof', price: '1' }] })).rejects.toMatchObject({ response: { code: 'CHANGE_TARGET_INVALID' } });
    await expect(
      service.apply(central, { changes: [{ outletId: 'roof', productId: 'p-mojito', comboId: 'cb1', price: '1' }] }),
    ).rejects.toMatchObject({ response: { code: 'CHANGE_TARGET_INVALID' } });
    await expect(service.apply(central, { changes: [{ outletId: 'roof', productId: 'p-mojito' }] })).rejects.toMatchObject({ response: { code: 'CHANGE_INVALID' } });
    await expect(
      service.apply(central, { changes: [{ outletId: 'roof', variantId: 'v-large', listed: false }] }),
    ).rejects.toMatchObject({ response: { code: 'CHANGE_INVALID' } });
  });

  it('refuses unknown products', async () => {
    const { service } = setup();
    await expect(
      service.apply(central, { changes: [{ outletId: 'roof', productId: 'ghost', price: '1' }] }),
    ).rejects.toMatchObject({ response: { code: 'PRODUCT_NOT_FOUND' } });
  });
});

describe('MenuOutletsService.bulk', () => {
  it('previews +10 % rounded to 5 on the base price without writing (350 -> 385)', async () => {
    const { service, writes } = setup();
    const res = await service.bulk(central, { outletId: 'main', categoryIds: ['c-cocktails'], mode: 'PERCENT', percent: '10', rounding: 'NEAREST_5', dryRun: true });
    expect(res.changes.map((c) => [c.name, c.from, c.to])).toEqual([
      ['Classic Mojito', '350.00', '385.00'],
      ['Classic Mojito (Large)', '450.00', '495.00'],
    ]);
    expect(writes).toHaveLength(0);
  });

  it('skips rows that already have the target price', async () => {
    const { service } = setup();
    const res = await service.bulk(central, { outletId: 'roof', categoryIds: ['c-cocktails'], mode: 'PERCENT', percent: '10', rounding: 'NEAREST_5', dryRun: true });
    expect(res.changes.filter((c) => c.productId === 'p-mojito')).toHaveLength(0);
  });

  it('applies PERCENT to the base price, not to an earlier override', async () => {
    const { service, writes } = setup();
    const res = await service.bulk(central, { outletId: 'main', mode: 'PERCENT', percent: '10', rounding: 'NEAREST_5', dryRun: false });
    expect(res.changes.find((c) => c.productId === 'p-mojito' && !c.variantId)).toMatchObject({ from: '350.00', to: '385.00' });
    expect(res.changes.find((c) => c.productId === 'p-wings')).toMatchObject({ from: '282.00', to: '310.00' });
    expect(res.changes.find((c) => c.variantId === 'v-large')).toMatchObject({ from: '450.00', to: '495.00' });
    expect(writes).toEqual(['product:p-mojito@main:385.00:-', 'variant:v-large@main:495.00', 'product:p-wings@main:310.00:-']);
  });

  it('CLEAR lists and removes only existing overrides', async () => {
    const { service, writes } = setup();
    const res = await service.bulk(central, { outletId: 'roof', mode: 'CLEAR', dryRun: false });
    expect(res.changes.map((c) => [c.name, c.from, c.to])).toEqual([
      ['Classic Mojito', '385.00', null],
      ['Classic Mojito (Large)', '495.00', null],
    ]);
    expect(writes).toEqual(['product:p-mojito@roof:null:-', 'variant:v-large@roof:clear']);
  });

  it('PERCENT needs percent, and the outlet must be in scope', async () => {
    const { service } = setup();
    await expect(service.bulk(central, { outletId: 'roof', mode: 'PERCENT', dryRun: true })).rejects.toMatchObject({ response: { code: 'PERCENT_REQUIRED' } });
    await expect(service.bulk(outletAdmin, { outletId: 'main', mode: 'CLEAR', dryRun: true })).rejects.toMatchObject({ response: { code: 'OUTLET_SCOPE' } });
  });
});
