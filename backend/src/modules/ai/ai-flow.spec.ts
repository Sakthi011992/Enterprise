import { HttpException } from '@nestjs/common';
import { buildMenuWorkbook, EXPECTED, EXPECTED_APPLIED, EXPECTED_CATEGORIES, UPDATE_NAMES } from '../../../test/fixtures/ai/menu-fixture';
import { PermissionsService } from '../personas/permissions.service';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { AiCreditsService, LimitPort } from './ai-credits.service';
import { AiFilesService } from './ai-files.service';
import { AiMappingService } from './ai-mapping.service';
import { AiRepository } from './ai.repository';
import { AiSessionsService } from './ai-sessions.service';
import { ChangeSetApplyService } from './change-set-apply.service';
import { ChangeSetsService } from './change-sets.service';
import { MockAiProvider } from './provider/mock.provider';
import { parseXlsx, previewOf } from './sheet-parser';
import { AiChecklistService } from './ai-checklist.service';

/** In-memory world: the fakes mirror the real filters (deletedAt, isActive, tenant name matching). */
interface P { id: string; name: string; price: number; categoryId: string | null; taxClassId: string | null; foodType: string | null; description: string | null; isActive: boolean; deletedAt: Date | null; updatedAt: Date; variants: V[] }
interface V { id: string; name: string; price: number; isDefault: boolean; sortOrder: number; isActive: boolean }
interface Cat { id: string; name: string; isActive: boolean; updatedAt: Date }

let clock = 1_800_000_000_000;
const tick = () => new Date((clock += 1000));
let seq = 0;
const uid = (p: string) => `${p}-${++seq}`;

const SEEDED: [string, number][] = [
  ['House Whisky', 150], ['Single Malt 12Y', 450], ['Premium Lager 650 ml', 300], ['Classic Mojito', 350], ['Old Fashioned', 420], ['House Red Wine', 380],
  ['Virgin Mojito', 220], ['Cola', 60], ['Chicken Wings (8 pc)', 380], ['Masala Peanuts', 90], ['Chicken Biryani', 320], ['Paneer Butter Masala', 280],
  ['Chocolate Brownie', 180], ['Paneer Tikka', 300], ['Coffee', 100], ['Pizza', 400], ['Water Bottle', 30],
];

class World {
  products: P[] = [];
  cats: Cat[] = [{ id: 'cat-spirits', name: 'Spirits', isActive: true, updatedAt: tick() }];
  taxClasses = [
    { id: 'tc5', name: 'GST 5% (restaurant)', code: 'GST5' },
    { id: 'tc20', name: 'VAT 20% (liquor)', code: 'VAT_LIQUOR' },
    { id: 'tc18', name: 'GST 18%', code: 'GST18' },
  ];
  ordered = new Set<string>();
  changeSets: Record<string, unknown>[] = [];
  items: Record<string, unknown>[] = [];
  audits: unknown[] = [];
  profiles: { id: string; mapping: unknown; kind: string; headerSignature: string }[] = [];
  rules: Record<string, unknown>[] = [];
  users: { id: string; username: string; deleted: boolean }[] = [];
  tokens: { userId: string; tokenHash: string; expiresAt: Date }[] = [];
  constructor() {
    for (const [name, price] of SEEDED) {
      this.products.push({ id: uid('p'), name, price: price + this.products.length * 7 + 0.5, categoryId: 'cat-spirits', taxClassId: null, foodType: null, description: null, isActive: true, deletedAt: null, updatedAt: tick(), variants: [] });
    }
    this.products[0].variants = [{ id: 'v-old', name: '60 ml', price: 100, isDefault: true, sortOrder: 0, isActive: true }];
  }
  live() {
    return this.products.filter((p) => p.deletedAt === null);
  }
}

function fakeRepo(w: World, file: { id: string; name: string; mime: string; sheets: unknown; storageKey: string; size: number }) {
  const repo = {
    findFile: async (id: string) => (id === file.id ? file : null),
    findFiles: async (ids: string[]) => (ids.includes(file.id) ? [file] : []),
    findProfile: async (kind: string, sig: string) => w.profiles.find((p) => p.kind === kind && p.headerSignature === sig) ?? null,
    upsertProfile: async (d: { kind: string; headerSignature: string; mapping: unknown }) => {
      const row = { id: uid('prof'), ...d };
      w.profiles.push(row);
      return { ...row, name: 'x' };
    },
    activeCategories: async () => w.cats.filter((c) => c.isActive).map((c) => ({ id: c.id, name: c.name })),
    activeTaxClasses: async () => w.taxClasses,
    products: async () => w.live().map((p) => ({ id: p.id, name: p.name })),
    personas: async () => [{ id: 'per-cashier', key: 'cashier', name: 'Cashier' }],
    activeOutlets: async () => [{ id: 'o1', name: 'Main' }],
    userNamesAndEmails: async () => ({ usernames: ['admin'], emails: [] as string[] }),
    stockItems: async () => [],
    vendors: async () => [],
    createChangeSet: async (d: { items: Record<string, unknown>[] } & Record<string, unknown>) => {
      const { items, ...rest } = d;
      const cs = { id: uid('cs'), status: 'DRAFT', createdAt: tick(), appliedAt: null, undoneAt: null, ...rest };
      w.changeSets.push(cs);
      for (const i of items) w.items.push({ id: uid('it'), changeSetId: cs.id, before: null, createdId: null, error: null, ...i });
      return cs;
    },
    listChangeSets: async () => w.changeSets,
    findChangeSet: async (id: string) => w.changeSets.find((c) => c.id === id) ?? null,
    updateChangeSet: async (id: string, data: Record<string, unknown>) => Object.assign(w.changeSets.find((c) => c.id === id)!, data),
    setStatus: async (id: string, status: string, extra: Record<string, unknown> = {}) => Object.assign(w.changeSets.find((c) => c.id === id)!, { status, ...extra }),
    allItems: async (csId: string) =>
      w.items.filter((i) => i.changeSetId === csId).sort((a, b) => ((a.row as number | null) ?? Infinity) - ((b.row as number | null) ?? Infinity)).map((i) => ({ ...i })),
    findItem: async (csId: string, id: string) => w.items.find((i) => i.id === id && i.changeSetId === csId) ?? null,
    updateItemsBatch: async (ups: { id: string; data: Record<string, unknown> }[]) => {
      for (const u of ups) Object.assign(w.items.find((i) => i.id === u.id)!, u.data);
      return [];
    },
    audit: async (r: unknown) => w.audits.push(r),
    productSnapshot: async (id: string) => {
      const p = w.live().find((x) => x.id === id);
      return p ? { ...p, variants: p.variants.map((v) => ({ ...v })) } : null;
    },
    productIdsWithOrders: async (ids: string[]) => new Set(ids.filter((i) => w.ordered.has(i))),
    updatedAtMap: async (entity: string, ids: string[]) => {
      const m = new Map<string, Date>();
      if (entity === 'product') for (const p of w.products) if (ids.includes(p.id) && p.deletedAt === null) m.set(p.id, p.updatedAt);
      if (entity === 'category') for (const c of w.cats) if (ids.includes(c.id)) m.set(c.id, c.updatedAt);
      return m;
    },
    findStockItem: async () => null,
    findVendor: async () => null,
    creditsUsed: async () => 3,
    checklistCounts: async () => ({ products: 1, taxClasses: 1, users: 1, tables: 0, printers: 0, paymentMethods: 1, logos: 0 }),
  };
  return repo as unknown as AiRepository;
}

function fakeProducts(w: World) {
  return {
    create: async (dto: { name: string; price: number; categoryId?: string; taxClassId?: string; foodType?: string; description?: string }) => {
      const p: P = { id: uid('p'), name: dto.name, price: dto.price, categoryId: dto.categoryId ?? null, taxClassId: dto.taxClassId ?? null, foodType: dto.foodType ?? null, description: dto.description ?? null, isActive: true, deletedAt: null, updatedAt: tick(), variants: [] };
      w.products.push(p);
      return p;
    },
    update: async (id: string, dto: Partial<P>) => {
      const p = w.live().find((x) => x.id === id);
      if (!p) throw new Error('nf');
      const before = p.price; // read before mutate (fakes update in place)
      void before;
      for (const k of ['price', 'description', 'taxClassId', 'categoryId', 'foodType'] as const) if (dto[k] !== undefined) (p as unknown as Record<string, unknown>)[k] = dto[k];
      p.updatedAt = tick();
      return p;
    },
    setVariants: async (id: string, dto: { items: { id?: string; name: string; price: number; isDefault?: boolean; sortOrder?: number }[] }) => {
      const p = w.live().find((x) => x.id === id)!;
      const keep = new Set(dto.items.map((i) => i.id).filter(Boolean));
      for (const v of p.variants) if (!keep.has(v.id)) v.isActive = false;
      dto.items.forEach((it, i) => {
        const cur = it.id ? p.variants.find((v) => v.id === it.id) : undefined;
        if (cur) Object.assign(cur, { name: it.name, price: it.price, isDefault: !!it.isDefault, sortOrder: it.sortOrder ?? i, isActive: true });
        else p.variants.push({ id: uid('v'), name: it.name, price: it.price, isDefault: !!it.isDefault, sortOrder: it.sortOrder ?? i, isActive: true });
      });
      return p.variants;
    },
    setStatus: async (id: string, isActive: boolean) => {
      w.live().find((x) => x.id === id)!.isActive = isActive;
    },
    remove: async (id: string) => {
      const p = w.live().find((x) => x.id === id)!;
      p.deletedAt = tick();
      p.isActive = false;
    },
  };
}

const auth = (perms: Record<string, 'EDIT' | 'VIEW'>): AuthUser => ({
  userId: 'u1', username: 'sakthi', tenantId: 't1', outletId: 'o1', personaId: 'per-admin', personaKey: 'admin', role: 'ADMIN',
  permissions: Object.fromEntries(Object.entries(perms).map(([k, level]) => [k, { level, limit: null }])),
});
const ADMIN = auth({ 'ai.use': 'EDIT', 'menu.central': 'EDIT', 'menu.edit': 'EDIT', 'admin.users': 'EDIT', 'stock.purchaseOrders': 'EDIT' });

function setup(limits?: LimitPort) {
  const w = new World();
  const file = { id: 'file-1', name: 'menu-2026.xlsx', mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', sheets: null as unknown, storageKey: 'k', size: 1 };
  let buffer: Buffer = Buffer.alloc(0);
  const repo = fakeRepo(w, file);
  const blobs = { read: async () => buffer, store: async () => ({ blobPath: 'k', contentHash: 'h', sizeBytes: 1 }), delete: async () => undefined };
  const files = new AiFilesService(repo, blobs as never);
  const credits = new AiCreditsService(new MockAiProvider(), limits as never, repo);
  const sets = new ChangeSetsService(repo, files, credits);
  const mappings = new AiMappingService(repo, files, credits);
  const created: unknown[] = [];
  const users = {
    create: async (dto: { username: string; password: string }) => {
      const u = { id: uid('user'), username: dto.username, outlets: [] as { personaId: string }[] };
      w.users.push({ id: u.id, username: u.username, deleted: false });
      created.push(dto);
      return u;
    },
    setOutlets: async () => undefined,
    remove: async (id: string) => {
      w.users.find((u) => u.id === id)!.deleted = true;
    },
  };
  const priceRules = {
    create: async (dto: Record<string, unknown>) => {
      const r = { id: uid('rule'), ...dto };
      w.rules.push(r);
      return r;
    },
    remove: async (id: string) => {
      w.rules = w.rules.filter((r) => r.id !== id);
    },
  };
  const categories = {
    create: async (dto: { name: string }) => {
      const c: Cat = { id: uid('cat'), name: dto.name, isActive: true, updatedAt: tick() };
      w.cats.push(c);
      return c;
    },
    remove: async (id: string) => {
      w.cats.find((c) => c.id === id)!.isActive = false;
    },
  };
  const apply = new ChangeSetApplyService(
    repo,
    sets,
    new PermissionsService({} as never),
    fakeProducts(w) as never,
    categories as never,
    users as never,
    {} as never,
    priceRules as never,
    {} as never,
    { createResetToken: async (userId: string, tokenHash: string, expiresAt: Date) => w.tokens.push({ userId, tokenHash, expiresAt }) } as never,
    { get: (_k: string, d: string) => d } as never,
  );
  return {
    w, repo, file, files, credits, sets, mappings, apply, created,
    load: async () => {
      buffer = await buildMenuWorkbook();
      file.sheets = (await parseXlsx(buffer)).map(previewOf);
    },
  };
}

const MENU_MAPPING = (cols: { header: string; target: string | null }[]) => Object.fromEntries(cols.filter((c) => c.target).map((c) => [c.header, c.target as string]));

describe('AI menu import, end to end with the Mock provider (exit test 9)', () => {
  it('maps, builds 172/10/4, applies 182 skipping issues, and undo restores the menu', async () => {
    const s = setup();
    await s.load();
    const snapshot = () => JSON.stringify(s.w.live().filter((p) => p.isActive).map((p) => [p.name, p.price, p.variants.filter((v) => v.isActive).map((v) => [v.name, v.price])]).sort());
    const catsBefore = s.w.cats.filter((c) => c.isActive).length;
    const before = snapshot();

    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    const by = Object.fromEntries(sug.columns.map((c) => [c.header, c]));
    expect(by['Item Name']).toMatchObject({ target: 'item_name', confidence: 'HIGH' });
    expect(by['Btl Rate']).toMatchObject({ target: 'variant_price:bottle', confidence: 'CHECK' });
    expect(by['Item Name'].sample).toBeTruthy();
    expect(sug.credits).toBe(1);

    const cs = await s.sets.build({ kind: 'MENU', fileId: 'file-1', sheet: 'Menu', mapping: MENU_MAPPING(sug.columns) }, ADMIN);
    expect(cs.summary).toEqual({ new: EXPECTED.new, update: EXPECTED.update, needsInput: EXPECTED.needsInput });
    const page = await s.sets.get(cs.id, 'needs_input');
    expect(page.total).toBe(4);
    expect(page.items.map((i) => i.issues[0]).sort()).toEqual(['DUPLICATE', 'NOT_A_NUMBER', 'PRICE_MISSING', 'PRICE_MISSING']);
    expect((page.summary as { newCategories: number }).newCategories).toBe(EXPECTED_CATEGORIES);

    await expect(s.apply.apply(cs.id, { skipIssues: false }, ADMIN, tick)).rejects.toMatchObject({ response: { code: 'CHANGE_SET_HAS_ISSUES' } });

    const applied = await s.apply.apply(cs.id, { skipIssues: true }, ADMIN, tick);
    expect(applied.summary).toEqual({ applied: EXPECTED_APPLIED, failed: 0, skipped: 4 });
    expect(applied.status).toBe('PARTIALLY_APPLIED');
    expect(applied.categoriesCreated).toBeGreaterThanOrEqual(EXPECTED_CATEGORIES - 1);
    expect(s.w.live()).toHaveLength(SEEDED.length + EXPECTED.new);
    for (const n of UPDATE_NAMES) expect(s.w.live().find((p) => p.name === n)!.price % 1).toBe(0);
    const spirit = s.w.live().find((p) => p.name === 'Royal Stag')!;
    expect(spirit.variants.map((v) => [v.name, v.price])).toEqual([['30 ml', 150], ['60 ml', 280], ['Bottle', 2600]]);
    expect(spirit.variants[0].isDefault).toBe(true);
    expect(spirit.price).toBe(150);
    expect(s.w.audits).toHaveLength(1);
    expect(JSON.stringify(s.w.audits[0])).toContain('via AI by sakthi');

    const undone = await s.apply.undo(cs.id, ADMIN, tick);
    expect(undone.status).toBe('UNDONE');
    expect(undone.failed).toBe(0);
    expect(snapshot()).toBe(before);
    expect(s.w.cats.filter((c) => c.isActive)).toHaveLength(catsBefore);
    await expect(s.apply.undo(cs.id, ADMIN, tick)).rejects.toMatchObject({ response: { code: 'CHANGE_SET_NOT_APPLIED' } });
  });

  it('deactivates instead of deleting products that have orders, and refuses undo after later edits', async () => {
    const s = setup();
    await s.load();
    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    const cs = await s.sets.build({ kind: 'MENU', fileId: 'file-1', mapping: MENU_MAPPING(sug.columns) }, ADMIN);
    await s.apply.apply(cs.id, { skipIssues: true }, ADMIN, tick);
    const jack = s.w.live().find((p) => p.name === 'Jack Daniels')!;
    s.w.ordered.add(jack.id);
    const edited = s.w.live().find((p) => p.name === 'Absolut')!;
    edited.updatedAt = tick();
    await expect(s.apply.undo(cs.id, ADMIN, tick)).rejects.toMatchObject({ response: { code: 'CHANGE_SET_MODIFIED' } });
    edited.updatedAt = new Date(clock - 10_000_000);
    const res = await s.apply.undo(cs.id, ADMIN, tick);
    expect(res.deactivated).toBe(1);
    expect(s.w.live().find((p) => p.name === 'Jack Daniels')!.isActive).toBe(false);
  });

  it('enforces the entity permission on apply with a 403 naming it', async () => {
    const s = setup();
    await s.load();
    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    const cs = await s.sets.build({ kind: 'MENU', fileId: 'file-1', mapping: MENU_MAPPING(sug.columns) }, ADMIN);
    const viewer = auth({ 'ai.use': 'EDIT', 'menu.central': 'VIEW', 'menu.edit': 'EDIT' });
    let caught: unknown;
    try {
      await s.apply.apply(cs.id, { skipIssues: true }, viewer, tick);
    } catch (e) {
      caught = e;
    }
    expect(caught).toBeInstanceOf(HttpException);
    expect((caught as HttpException).getStatus()).toBe(403);
    expect((caught as HttpException).getResponse()).toMatchObject({ code: 'PERMISSION_DENIED', details: { permission: 'menu.central', required: 'EDIT' } });
    expect(s.w.live()).toHaveLength(SEEDED.length);
  });

  it('PATCH revalidates: fixing a price clears the issue, skipping removes the row from the counts', async () => {
    const s = setup();
    await s.load();
    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    const cs = await s.sets.build({ kind: 'MENU', fileId: 'file-1', mapping: MENU_MAPPING(sug.columns) }, ADMIN);
    const page = await s.sets.get(cs.id, 'needs_input');
    const noPrice = page.items.find((i) => i.issues[0] === 'PRICE_MISSING')!;
    const r = await s.sets.patchItem(cs.id, noPrice.id, { data: { price: 450 } }, ADMIN);
    expect(r.state).toBe('READY');
    expect(r.summary).toEqual({ new: 173, update: 10, needsInput: 3 });
    const dup = page.items.find((i) => i.issues[0] === 'DUPLICATE')!;
    const r2 = await s.sets.patchItem(cs.id, dup.id, { action: 'SKIP' }, ADMIN);
    expect(r2.summary.needsInput).toBe(2);
    const applied = await s.apply.apply(cs.id, { skipIssues: true }, ADMIN, tick);
    expect(applied.summary.applied).toBe(183);
  });

  it('unknown categories are issues when "create missing categories" is off, and apply can switch it on', async () => {
    const s = setup();
    await s.load();
    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    const cs = await s.sets.build({ kind: 'MENU', fileId: 'file-1', mapping: MENU_MAPPING(sug.columns), createMissingCategories: false }, ADMIN);
    expect(cs.summary.needsInput).toBeGreaterThan(EXPECTED.needsInput);
    const applied = await s.apply.apply(cs.id, { skipIssues: false, createMissingCategories: true }, ADMIN, tick).catch((e) => e);
    // the 4 real issues remain, so a strict apply is still refused
    expect((applied as HttpException).getResponse()).toMatchObject({ code: 'CHANGE_SET_HAS_ISSUES', details: { needsInput: 4 } });
    const ok = await s.apply.apply(cs.id, { skipIssues: true, createMissingCategories: true }, ADMIN, tick);
    expect(ok.summary.applied).toBe(EXPECTED_APPLIED);
  });

  it('a saved profile with the same header signature wins (all HIGH)', async () => {
    const s = setup();
    await s.load();
    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    const headers = sug.columns.map((c) => c.header);
    await s.mappings.saveProfile({ kind: 'MENU', name: 'Hop menu', headers, mapping: MENU_MAPPING(sug.columns) }, ADMIN);
    const again = await s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    expect(again.profileId).not.toBeNull();
    expect(again.credits).toBe(0);
    expect(again.columns.every((c) => c.confidence === 'HIGH')).toBe(true);
    await expect(s.mappings.saveProfile({ kind: 'MENU', name: 'x', headers, mapping: { Rate: 'bogus' } }, ADMIN)).rejects.toMatchObject({ response: { code: 'MAPPING_TARGET_INVALID' } });
  });
});

describe('credits', () => {
  it('402 AI_CREDITS_EXHAUSTED when nothing remains, and the Mock costs 1 credit per call', async () => {
    const meter = jest.fn(async () => undefined);
    const s = setup({ remaining: async () => 0, meter });
    await s.load();
    await expect(s.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN)).rejects.toMatchObject({ status: 402, response: { code: 'AI_CREDITS_EXHAUSTED' } });
    expect(meter).not.toHaveBeenCalled();

    const meter2 = jest.fn(async () => undefined);
    const s2 = setup({ remaining: async () => 5, meter: meter2 });
    await s2.load();
    await s2.mappings.suggest({ fileId: 'file-1', kind: 'MENU' }, ADMIN);
    expect(meter2).toHaveBeenCalledWith('t1', 'ai_credits', 1);
    expect(await s2.credits.usage('t1', new Date('2026-12-09T00:00:00Z'))).toEqual({ used: 3, limit: 8, remaining: 5 });
  });
});

describe('price rule from words', () => {
  it('proposes through the session, builds a READY rule and applies it with the service', async () => {
    const s = setup();
    s.w.cats.push({ id: 'cat-beer', name: 'Beer', isActive: true, updatedAt: tick() });
    const messages: Record<string, unknown>[] = [];
    const repo = Object.assign(Object.create(s.repo as object), {
      findSession: async () => ({ id: 'ses', title: null }),
      createMessage: async (d: Record<string, unknown>) => {
        const m = { id: uid('m'), ...d };
        messages.push(m);
        return m;
      },
      listMessages: async () => messages,
      touchSession: async () => undefined,
    }) as AiRepository;
    const sessions = new AiSessionsService(repo, s.files, s.credits, s.sets);
    const out = await sessions.postMessage('ses', { text: 'Happy hour Mon–Thu 5–8 pm 30 % off beer' }, ADMIN);
    expect(out.messages).toHaveLength(2);
    expect(out.changeSets).toHaveLength(1);
    expect(out.changeSets[0].kind).toBe('PRICE_RULE');
    expect(out.changeSets[0].summary).toEqual({ new: 1, update: 0, needsInput: 0 });
    const applied = await s.apply.apply(out.changeSets[0].id, { skipIssues: false }, ADMIN, tick);
    expect(applied.status).toBe('APPLIED');
    expect(s.w.rules[0]).toMatchObject({ name: 'Happy hour', percentOff: 30, categoryIds: ['cat-beer'], days: [1, 2, 3, 4], startTime: '17:00', endTime: '20:00', outletId: 'o1', isActive: true });
    await s.apply.undo(out.changeSets[0].id, ADMIN, tick);
    expect(s.w.rules).toHaveLength(0);
  });

  it('flags a rule whose target is unknown', async () => {
    const s = setup();
    const cs = await s.sets.build({ kind: 'PRICE_RULE', rule: { percentOff: 10, categoryNames: ['unicorns'], days: [1], startTime: '17:00', endTime: '20:00' } }, ADMIN);
    expect(cs.summary.needsInput).toBe(1);
  });
});

describe('staff import', () => {
  it('flags OVER_LIMIT beyond the plan and returns invite links, never passwords', async () => {
    const limits: LimitPort = { remaining: async (_t, key) => (key === 'users' ? 2 : null), meter: async () => undefined };
    const s = setup(limits);
    s.file.name = 'staff.csv';
    s.file.mime = 'text/csv';
    const csv = 'Name,Phone,Role\nAsha K,9876543210,Cashier\nBala R,9876543211,Cashier\nChitra S,9876543212,Cashier\n';
    const { parseCsv } = await import('./sheet-parser');
    s.file.sheets = parseCsv(Buffer.from(csv)).map(previewOf);
    (s.files as unknown as { blobs: { read: () => Promise<Buffer> } }).blobs.read = async () => Buffer.from(csv);
    const sug = await s.mappings.suggest({ fileId: 'file-1', kind: 'STAFF' }, ADMIN);
    expect(sug.columns.find((c) => c.header === 'Role')!.target).toBe('persona');
    const cs = await s.sets.build({ kind: 'STAFF', fileId: 'file-1', mapping: MENU_MAPPING(sug.columns) }, ADMIN);
    expect(cs.summary).toEqual({ new: 2, update: 0, needsInput: 1 });
    const page = await s.sets.get(cs.id, 'needs_input');
    expect(page.items[0].issues).toEqual(['OVER_LIMIT']);
    const res = await s.apply.apply(cs.id, { skipIssues: true }, ADMIN, tick);
    expect(res.summary).toEqual({ applied: 2, failed: 0, skipped: 1 });
    expect(res.inviteLinks).toHaveLength(2);
    expect(res.inviteLinks[0].url).toMatch(/\/reset-password\?token=[A-Za-z0-9_-]{40,}$/);
    expect(s.w.tokens).toHaveLength(2);
    expect(s.w.tokens[0].tokenHash).toMatch(/^[0-9a-f]{64}$/);
    for (const dto of s.created as { password: string }[]) expect(dto.password.length).toBeGreaterThanOrEqual(20);
    expect(JSON.stringify(s.w.items)).not.toContain((s.created[0] as { password: string }).password);
    await s.apply.undo(cs.id, ADMIN, tick);
    expect(s.w.users.every((u) => u.deleted)).toBe(true);
  });
});

describe('checklist', () => {
  it('computes seven steps from counts', async () => {
    const s = setup();
    const c = await new AiChecklistService(s.repo).get(ADMIN);
    expect(c.total).toBe(7);
    expect(c.steps.filter((x) => x.done).map((x) => x.key)).toEqual(['menu', 'taxes', 'payment_methods']);
  });
});
