import { Prisma } from '@prisma/client';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { ProductionService } from './production.service';

const D = (v: number | string) => new Prisma.Decimal(v);
const tx = {} as any;
const auth = { userId: 'u1', tenantId: 't1', outletId: 'ck', username: 'selvi', permissions: {} } as unknown as AuthUser;

async function codeOf(p: Promise<unknown>): Promise<string | null> {
  try {
    await p;
    return null;
  } catch (e) {
    return (e as any).getResponse?.().code ?? `ERR:${(e as Error).message}`;
  }
}

function setup() {
  const items: Record<string, any> = {
    gravy: { id: 'gravy', name: 'Gravy base', baseUnit: 'G', isActive: true, isLiquor: false, avgCost: D('0.15') },
    onion: { id: 'onion', name: 'Onion', baseUnit: 'G', isActive: true, isLiquor: false, avgCost: D('0.10') },
    tomato: { id: 'tomato', name: 'Tomato', baseUnit: 'G', isActive: true, isLiquor: false, avgCost: D('0.20') },
    masala: { id: 'masala', name: 'Curry masala', baseUnit: 'G', isActive: true, isLiquor: false, avgCost: D('0.60') },
    rum: { id: 'rum', name: 'Rum', baseUnit: 'ML', isActive: true, isLiquor: true, avgCost: D(2) },
  };
  const state = {
    recipes: new Map<string, any>(),
    batches: [] as any[],
    posted: [] as any[],
    onHand: { onion: D(20000), tomato: D(20000), masala: D(5000) } as Record<string, Prisma.Decimal>,
    seq: 0,
  };
  state.recipes.set('r1', {
    id: 'r1', tenantId: 't1', outputStockItemId: 'gravy', outputQty: D(10000), note: null, active: true, createdAt: new Date(), updatedAt: new Date(),
    lines: [
      { id: 'rl1', recipeId: 'r1', stockItemId: 'onion', qty: D(6000) },
      { id: 'rl2', recipeId: 'r1', stockItemId: 'tomato', qty: D(3000) },
      { id: 'rl3', recipeId: 'r1', stockItemId: 'masala', qty: D(1000) },
    ],
  });
  const repo: any = {
    transaction: async (fn: any) => fn(tx),
    outletTimezone: async () => 'Asia/Kolkata',
    findItems: async (ids: string[]) => ids.map((i) => items[i]).filter(Boolean),
    findLocation: async (id: string) => ({ ck: { id: 'ck', outletId: 'ck', name: 'Production kitchen', isActive: true }, other: { id: 'other', outletId: 'roof', name: 'Kitchen', isActive: true } } as any)[id] ?? null,
    findLocationsByIds: async () => [{ id: 'ck', name: 'Production kitchen' }],
    findUsers: async () => [],
    listRecipes: async () => [...state.recipes.values()],
    findRecipe: async (id: string) => state.recipes.get(id) ?? null,
    findRecipeByOutput: async (out: string) => [...state.recipes.values()].find((r) => r.outputStockItemId === out) ?? null,
    createRecipe: async (_t: any, d: any) => {
      const r = { id: `r${++state.seq + 1}`, active: true, createdAt: new Date(), updatedAt: new Date(), lines: [], ...d };
      state.recipes.set(r.id, r);
      return r;
    },
    updateRecipe: async (_t: any, id: string, d: any) => Object.assign(state.recipes.get(id), d),
    replaceRecipeLines: async (_t: any, id: string, lines: any[]) => {
      state.recipes.get(id).lines = lines.map((l, n) => ({ id: `${id}-${n}`, recipeId: id, ...l }));
    },
    listBatches: async () => state.batches,
    findBatch: async (_o: string, id: string) => state.batches.find((b) => b.id === id) ?? null,
    createBatch: async (_t: any, d: any) => {
      const b = { id: `b${state.batches.length + 1}`, createdAt: new Date(), ...d };
      state.batches.push(b);
      return b;
    },
  };
  const docs: any = { next: async () => 1 };
  const ledger: any = {
    onHand: async (_t: any, _l: string, item: string) => state.onHand[item] ?? D(0),
    post: jest.fn(async (_t: any, _c: any, inputs: any[]) => { state.posted.push(...inputs); return []; }),
  };
  const realtime: any = { publish: jest.fn() };
  const audit: any = { record: jest.fn(async () => undefined) };
  return { svc: new ProductionService(repo, docs, ledger, realtime, audit), state, ledger };
}

describe('ProductionService.recordBatch (exit test step 3: 10 kg gravy base)', () => {
  it('consumes the recipe inputs and makes 10 kg costed from them', async () => {
    const { svc, state } = setup();
    const b = await svc.recordBatch({ recipeId: 'r1', locationId: 'ck', multiplier: 1 } as any, auth);
    expect(b.number).toBe('PB-0001');
    expect(b.outputQty).toBe('10000.000');
    // 6000 x 0.10 + 3000 x 0.20 + 1000 x 0.60 = 600 + 600 + 600 = 1,800
    expect(b.totalCost).toBe('1800.00');
    expect(b.unitCost).toBe('0.180000');
    expect(b.inputs.map((i) => [i.name, i.qty, i.cost])).toEqual([
      ['Onion', '6000.000', '600.00'],
      ['Tomato', '3000.000', '600.00'],
      ['Curry masala', '1000.000', '600.00'],
    ]);
    expect(state.posted.map((m) => [m.type, m.stockItemId, m.qty.toString(), m.refType])).toEqual([
      ['PRODUCTION_OUT', 'onion', '-6000', 'PRODUCTION'],
      ['PRODUCTION_OUT', 'tomato', '-3000', 'PRODUCTION'],
      ['PRODUCTION_OUT', 'masala', '-1000', 'PRODUCTION'],
      ['PRODUCTION_IN', 'gravy', '10000', 'PRODUCTION'],
    ]);
    expect(state.posted[3].unitCost.toString()).toBe('0.18');
  });

  it('scales by the multiplier and honours actual inputs', async () => {
    const s = setup();
    const b = await s.svc.recordBatch({ recipeId: 'r1', locationId: 'ck', multiplier: '0.5' } as any, auth);
    expect(b.outputQty).toBe('5000.000');
    expect(b.totalCost).toBe('900.00');
    const s2 = setup();
    const c = await s2.svc.recordBatch({ recipeId: 'r1', locationId: 'ck', multiplier: 1, inputs: [{ stockItemId: 'onion', qty: 7000 }, { stockItemId: 'tomato', qty: 3000 }] } as any, auth);
    expect(c.totalCost).toBe('1300.00'); // 700 + 600 over the full 10 kg
    expect(c.unitCost).toBe('0.130000');
    expect(c.inputs).toHaveLength(2);
  });

  it('refuses unknown or inactive recipes, bad locations, outside inputs, bad multipliers', async () => {
    const s = setup();
    const base = { recipeId: 'r1', locationId: 'ck', multiplier: 1 } as any;
    expect(await codeOf(s.svc.recordBatch({ ...base, recipeId: 'zz' }, auth))).toBe('RECIPE_NOT_FOUND');
    expect(await codeOf(s.svc.recordBatch({ ...base, locationId: 'other' }, auth))).toBe('LOCATION_INVALID');
    expect(await codeOf(s.svc.recordBatch({ ...base, multiplier: 0 }, auth))).toBe('VALIDATION_FAILED');
    expect(await codeOf(s.svc.recordBatch({ ...base, inputs: [{ stockItemId: 'rum', qty: 1 }] }, auth))).toBe('INPUT_NOT_IN_RECIPE');
    expect(await codeOf(s.svc.recordBatch({ ...base, inputs: [{ stockItemId: 'onion', qty: 0 }] }, auth))).toBe('EMPTY_BATCH');
    s.state.recipes.get('r1').active = false;
    expect(await codeOf(s.svc.recordBatch(base, auth))).toBe('RECIPE_INACTIVE');
  });

  it('refuses liquor inputs and short stock', async () => {
    const s = setup();
    s.state.recipes.get('r1').lines.push({ id: 'rl4', recipeId: 'r1', stockItemId: 'rum', qty: D(10) });
    expect(await codeOf(s.svc.recordBatch({ recipeId: 'r1', locationId: 'ck', multiplier: 1 } as any, auth))).toBe('PRODUCTION_LIQUOR');
    const t = setup();
    t.state.onHand.tomato = D(100);
    expect(await codeOf(t.svc.recordBatch({ recipeId: 'r1', locationId: 'ck', multiplier: 1 } as any, auth))).toBe('INSUFFICIENT_STOCK');
    expect(t.state.posted).toHaveLength(0);
  });
});

describe('ProductionService recipes', () => {
  const dto = { outputStockItemId: 'gravy', outputQty: 10000, lines: [{ stockItemId: 'onion', qty: 6000 }] } as any;

  it('lists recipes with the batch cost', async () => {
    const { svc } = setup();
    const r = (await svc.listRecipes()).data[0];
    expect(r.outputName).toBe('Gravy base');
    expect(r.batchCost).toBe('1800.00');
    expect(r.unitCost).toBe('0.180000');
  });

  it('creates, refuses duplicates, empty, self-input, liquor and unknown items', async () => {
    const s = setup();
    const burger = { ...dto, outputStockItemId: 'tomato', lines: [{ stockItemId: 'onion', qty: 5 }] };
    expect((await s.svc.createRecipe(burger, auth)).outputName).toBe('Tomato');
    expect(await codeOf(s.svc.createRecipe(dto, auth))).toBe('RECIPE_EXISTS');
    expect(await codeOf(s.svc.createRecipe({ ...burger, outputStockItemId: 'masala', lines: [] }, auth))).toBe('RECIPE_EMPTY');
    expect(await codeOf(s.svc.createRecipe({ ...burger, outputStockItemId: 'masala', lines: [{ stockItemId: 'masala', qty: 1 }] }, auth))).toBe('RECIPE_SELF_INPUT');
    expect(await codeOf(s.svc.createRecipe({ ...burger, outputStockItemId: 'masala', lines: [{ stockItemId: 'rum', qty: 1 }] }, auth))).toBe('PRODUCTION_LIQUOR');
    expect(await codeOf(s.svc.createRecipe({ ...burger, outputStockItemId: 'masala', lines: [{ stockItemId: 'ghost', qty: 1 }] }, auth))).toBe('INVALID_REFERENCE');
  });

  it('updates, deactivates (DELETE) and brings an inactive recipe back on create', async () => {
    const s = setup();
    const u = await s.svc.updateRecipe('r1', { ...dto, outputQty: 20000 }, auth);
    expect(u.outputQty).toBe('20000.000');
    expect(await codeOf(s.svc.updateRecipe('zz', dto, auth))).toBe('RECIPE_NOT_FOUND');
    expect(await s.svc.deactivateRecipe('r1', auth)).toEqual({ id: 'r1', active: false });
    expect(await codeOf(s.svc.deactivateRecipe('zz', auth))).toBe('RECIPE_NOT_FOUND');
    const again = await s.svc.createRecipe(dto, auth);
    expect([again.id, again.active]).toEqual(['r1', true]);
  });

  it('refuses moving a recipe onto an output that already has one', async () => {
    const s = setup();
    await s.svc.createRecipe({ ...dto, outputStockItemId: 'tomato', lines: [{ stockItemId: 'onion', qty: 5 }] }, auth);
    expect(await codeOf(s.svc.updateRecipe('r1', { ...dto, outputStockItemId: 'tomato' }, auth))).toBe('RECIPE_EXISTS');
  });

  it('reads batches', async () => {
    const s = setup();
    const b = await s.svc.recordBatch({ recipeId: 'r1', locationId: 'ck', multiplier: 1 } as any, auth);
    expect((await s.svc.getBatch(b.id, auth)).number).toBe('PB-0001');
    expect(await codeOf(s.svc.getBatch('zz', auth))).toBe('BATCH_NOT_FOUND');
    expect((await s.svc.listBatches({}, auth)).data).toHaveLength(1);
  });
});
