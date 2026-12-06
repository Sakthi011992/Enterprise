import { Prisma } from '@prisma/client';
import type { AuthUser } from '../../common/decorators/current-user.decorator';
import * as scopeGuard from '../../common/guards/franchise-scope.guard';
import { SourceSetup } from './clone-setup';
import { OutletsService } from './outlets.service';

const D = (v: string | number) => new Prisma.Decimal(v);

const admin = {
  userId: 'u-admin',
  tenantId: 't1',
  outletId: 'main',
  permissions: {
    'admin.settings': { level: 'EDIT', limit: null },
    'outlets.manage': { level: 'EDIT', limit: null },
  },
} as unknown as AuthUser;
const plainUser = { userId: 'u-chef', tenantId: 't1', outletId: 'main', permissions: {} } as unknown as AuthUser;

const franchiseTerms = {
  franchiseeName: 'Green Valley Hospitality LLP',
  startDate: '2026-11-01',
  royaltyPercent: 6,
  marketingFeePercent: 2,
  supplyMarkupPercent: 10,
};

function row(over: Record<string, unknown> = {}) {
  return {
    id: 'main',
    name: 'Main outlet',
    code: 'MAIN',
    address: null,
    timezone: 'Asia/Kolkata',
    isActive: true,
    kind: 'OUTLET',
    ownership: 'COMPANY_OWNED',
    legalName: null,
    gstin: null,
    stateCode: null,
    phone: null,
    outletSettings: { invoicePrefix: 'INV' },
    franchise: null,
    _count: { userOutlets: 4, devices: 2, diningTables: 12 },
    ...over,
  };
}

function setup(opts: { rows?: Record<string, any>; codeTaken?: boolean; prefixTaken?: boolean; journals?: boolean; source?: Partial<SourceSetup> } = {}) {
  const rows = new Map<string, any>(Object.entries(opts.rows ?? { main: row() }));
  const calls: string[] = [];
  const audits: any[] = [];
  const repo = {
    transaction: jest.fn(async (fn: (tx: unknown) => unknown) => fn({})),
    listForTenant: jest.fn(async () => [...rows.values()]),
    listAssignedTo: jest.fn(async () => [rows.get('main')]),
    findOne: jest.fn(async (id: string) => rows.get(id) ?? null),
    codeTaken: jest.fn(async () => opts.codeTaken ?? false),
    prefixTaken: jest.fn(async () => opts.prefixTaken ?? false),
    hasJournalEntries: jest.fn(async () => opts.journals ?? false),
    createOutlet: jest.fn(async (_tx: unknown, data: any) => {
      calls.push('createOutlet');
      rows.set(data.id, row({ id: data.id, name: data.name, code: data.code, kind: data.kind, ownership: data.ownership, gstin: data.gstin, stateCode: data.stateCode, legalName: data.legalName, outletSettings: { invoicePrefix: 'X' } }));
      return { id: data.id };
    }),
    updateOutlet: jest.fn(async () => undefined),
    upsertSettings: jest.fn(async () => {
      calls.push('upsertSettings');
    }),
    adminAssignments: jest.fn(async () => [
      { userId: 'u-admin', personaId: 'p-admin' },
      { userId: 'u-gopal', personaId: 'p-admin' },
    ]),
    createUserOutlets: jest.fn(async () => {
      calls.push('createUserOutlets');
    }),
    upsertFranchise: jest.fn(async () => {
      calls.push('upsertFranchise');
    }),
    deactivateFranchise: jest.fn(async () => undefined),
    readCloneSource: jest.fn(async () => ({
      timezone: 'Asia/Colombo',
      settings: { serviceChargePercent: D(5), serviceChargeTypes: ['DINE_IN'], roundingMode: 'NEAREST_1', orderPrefix: 'A', countryCode: 'IN' },
      areas: [{ id: 'a1', name: 'Hall', sortOrder: 0, priceMarkupPercent: D(0), isSmoking: false }],
      tables: [{ areaId: 'a1', name: 'T1', seats: 4, shape: 'SQUARE', posX: 0, posY: 0 }],
      printers: [], routes: [], locations: [], levels: [], productOutlets: [], variantPrices: [], comboOutlets: [], priceRules: [],
      hrConfig: null, stations: [], shiftTemplates: [],
      ...opts.source,
    })),
    writeClone: jest.fn(async () => {
      calls.push('writeClone');
    }),
  };
  const audit = { record: jest.fn(async (_tx: unknown, e: unknown) => audits.push(e)) };
  const service = new OutletsService(repo as never, audit as never);
  return { service, repo, calls, audits };
}

const base = { name: 'Rooftop bar', code: 'ROOF', invoicePrefix: 'RTB' };

describe('OutletsService.list', () => {
  it('returns every outlet with the new fields and counts for admin.settings VIEW', async () => {
    const { service, repo } = setup({ rows: { main: row({ franchise: { id: 'f1', franchiseeName: 'GV', contactName: null, phone: null, email: null, startDate: new Date('2026-11-01T00:00:00Z'), royaltyPercent: D(6), marketingFeePercent: D(2), supplyMarkupPercent: D(10), active: true } }) } });
    const out = await service.list(admin);
    expect(repo.listForTenant).toHaveBeenCalled();
    expect(out[0]).toMatchObject({
      kind: 'OUTLET',
      ownership: 'COMPANY_OWNED',
      invoicePrefix: 'INV',
      counts: { users: 4, tables: 12, devices: 2 },
      franchise: { franchiseeName: 'GV', startDate: '2026-11-01', royaltyPercent: '6.00', marketingFeePercent: '2.00', supplyMarkupPercent: '10.00' },
    });
  });

  it('shows only assigned outlets, without royalty terms, to someone with no admin access', async () => {
    const { service, repo } = setup({ rows: { main: row({ franchise: { id: 'f1', franchiseeName: 'GV', contactName: null, phone: null, email: null, startDate: new Date('2026-11-01T00:00:00Z'), royaltyPercent: D(6), marketingFeePercent: D(0), supplyMarkupPercent: D(0), active: true } }) } });
    const out = await service.list(plainUser);
    expect(repo.listAssignedTo).toHaveBeenCalledWith('u-chef', 't1');
    expect(out[0].franchise).toBeNull();
  });
});

describe('OutletsService.create', () => {
  it('creates the outlet, its prefix, admin access and the audit row in one transaction', async () => {
    const { service, repo, calls, audits } = setup();
    const res = await service.create({ ...base, kind: 'OUTLET' } as never, admin);
    expect(repo.transaction).toHaveBeenCalledTimes(1);
    expect(calls).toEqual(['createOutlet', 'upsertSettings', 'createUserOutlets', 'writeClone']);
    expect(repo.upsertSettings).toHaveBeenCalledWith(expect.anything(), expect.any(String), { invoicePrefix: 'RTB' });
    const rowsArg = (repo.createUserOutlets as jest.Mock).mock.calls[0][1];
    expect(rowsArg.map((r: any) => [r.userId, r.personaId])).toEqual([['u-admin', 'p-admin'], ['u-gopal', 'p-admin']]);
    expect(rowsArg.every((r: any) => r.outletId === res.outlet.id)).toBe(true);
    expect(audits[0]).toMatchObject({ action: 'outlet.create', entityId: res.outlet.id });
    expect(res.cloned).toEqual({});
  });

  it('refuses a taken invoice prefix with INVOICE_PREFIX_TAKEN and a taken code', async () => {
    await expect(setup({ prefixTaken: true }).service.create(base as never, admin)).rejects.toMatchObject({ status: 409, response: { code: 'INVOICE_PREFIX_TAKEN' } });
    await expect(setup({ codeTaken: true }).service.create(base as never, admin)).rejects.toMatchObject({ response: { code: 'OUTLET_CODE_TAKEN' } });
  });

  it('refuses an invalid GSTIN with GSTIN_INVALID (400) and derives the state code from a valid one', async () => {
    await expect(setup().service.create({ ...base, gstin: '12345' } as never, admin)).rejects.toMatchObject({ status: 400, response: { code: 'GSTIN_INVALID' } });
    const { service, repo } = setup();
    await service.create({ ...base, gstin: '33aaaaa0000a1z5' } as never, admin);
    expect((repo.createOutlet as jest.Mock).mock.calls[0][1]).toMatchObject({ gstin: '33AAAAA0000A1Z5', stateCode: '33' });
  });

  it('needs the agreement for a franchise (FRANCHISE_TERMS_REQUIRED) and stores it', async () => {
    await expect(setup().service.create({ ...base, ownership: 'FRANCHISE' } as never, admin)).rejects.toMatchObject({ status: 400, response: { code: 'FRANCHISE_TERMS_REQUIRED' } });
    const { service, calls } = setup();
    await service.create({ ...base, ownership: 'FRANCHISE', franchise: franchiseTerms } as never, admin);
    expect(calls).toContain('upsertFranchise');
  });

  it('ignores franchise terms on a company-owned outlet', async () => {
    const { service, calls } = setup();
    await service.create({ ...base, franchise: franchiseTerms } as never, admin);
    expect(calls).not.toContain('upsertFranchise');
  });

  it('copies the selected parts from the source and reports the counts', async () => {
    const { service, repo } = setup();
    const res = await service.create({ ...base, cloneFrom: { outletId: 'main', parts: ['settings', 'floor'] } } as never, admin);
    expect(res.cloned).toEqual({ settings: 1, floor: 1, areas: 1 });
    expect(repo.readCloneSource).toHaveBeenCalledWith(expect.anything(), 'main', new Set(['settings', 'floor']));
    // settings come over with the source's order prefix and country, the invoice prefix is the new one
    expect(repo.upsertSettings).toHaveBeenCalledWith(expect.anything(), expect.any(String), { orderPrefix: 'A', countryCode: 'IN', invoicePrefix: 'RTB' });
    // the source timezone is used when copying settings and none is given
    expect((repo.createOutlet as jest.Mock).mock.calls[0][1].timezone).toBe('Asia/Colombo');
    const plan = (repo.writeClone as jest.Mock).mock.calls[0][1];
    expect(plan.areas[0].outletId).toBe(res.outlet.id);
    expect(plan.tables[0].areaId).toBe(plan.areas[0].id);
  });

  it('404s when the outlet to copy from does not exist', async () => {
    await expect(setup().service.create({ ...base, cloneFrom: { outletId: 'ghost', parts: ['floor'] } } as never, admin)).rejects.toThrow('The outlet to copy from was not found');
  });
});

describe('OutletsService.update', () => {
  const clear = jest.spyOn(scopeGuard, 'clearOutletOwnershipCache');
  beforeEach(() => clear.mockClear());

  it('updates, audits and clears the ownership cache', async () => {
    const { service, repo, audits } = setup();
    await service.update('main', { name: 'Main' } as never, admin);
    expect(repo.updateOutlet).toHaveBeenCalledWith(expect.anything(), 'main', { name: 'Main' });
    expect(audits[0]).toMatchObject({ action: 'outlet.update', entityId: 'main' });
    expect(clear).toHaveBeenCalledWith('main');
  });

  it('locks ownership once the outlet has journal entries (OWNERSHIP_LOCKED 409)', async () => {
    const { service } = setup({ journals: true });
    await expect(service.update('main', { ownership: 'FRANCHISE', franchise: franchiseTerms } as never, admin)).rejects.toMatchObject({ status: 409, response: { code: 'OWNERSHIP_LOCKED' } });
    expect(clear).not.toHaveBeenCalled();
  });

  it('changes ownership to FRANCHISE only with terms, and keeps an unchanged ownership free of the lock', async () => {
    const { service } = setup();
    await expect(service.update('main', { ownership: 'FRANCHISE' } as never, admin)).rejects.toMatchObject({ response: { code: 'FRANCHISE_TERMS_REQUIRED' } });
    const locked = setup({ journals: true });
    await expect(locked.service.update('main', { ownership: 'COMPANY_OWNED', name: 'x' } as never, admin)).resolves.toBeDefined();
  });

  it('accepts a franchise switch when an agreement already exists', async () => {
    const existing = row({ franchise: { id: 'f1', franchiseeName: 'GV', contactName: null, phone: null, email: null, startDate: new Date('2026-11-01T00:00:00Z'), royaltyPercent: D(6), marketingFeePercent: D(0), supplyMarkupPercent: D(0), active: false } });
    const { service, repo } = setup({ rows: { main: existing } });
    await service.update('main', { ownership: 'FRANCHISE' } as never, admin);
    expect(repo.updateOutlet).toHaveBeenCalledWith(expect.anything(), 'main', { ownership: 'FRANCHISE' });
  });

  it('deactivates the agreement when a franchise becomes company-owned', async () => {
    const { service, repo } = setup({ rows: { main: row({ ownership: 'FRANCHISE' }) } });
    await service.update('main', { ownership: 'COMPANY_OWNED' } as never, admin);
    expect(repo.deactivateFranchise).toHaveBeenCalledWith(expect.anything(), 'main');
  });

  it('checks the prefix only when it changes, and refuses a taken one', async () => {
    const same = setup({ prefixTaken: true });
    await same.service.update('main', { invoicePrefix: 'INV' } as never, admin);
    expect(same.repo.prefixTaken).not.toHaveBeenCalled();
    const taken = setup({ prefixTaken: true });
    await expect(taken.service.update('main', { invoicePrefix: 'RTB' } as never, admin)).rejects.toMatchObject({ response: { code: 'INVOICE_PREFIX_TAKEN' } });
    const free = setup();
    await free.service.update('main', { invoicePrefix: 'RTB' } as never, admin);
    expect(free.repo.upsertSettings).toHaveBeenCalledWith(expect.anything(), 'main', { invoicePrefix: 'RTB' });
  });

  it('validates the GSTIN, sets the state code from it, and clears both on null', async () => {
    const { service, repo } = setup();
    await expect(service.update('main', { gstin: 'bad' } as never, admin)).rejects.toMatchObject({ response: { code: 'GSTIN_INVALID' } });
    await service.update('main', { gstin: '33AAAAA0000A1Z5' } as never, admin);
    expect((repo.updateOutlet as jest.Mock).mock.calls[0][2]).toMatchObject({ gstin: '33AAAAA0000A1Z5', stateCode: '33' });
    await service.update('main', { gstin: null } as never, admin);
    expect((repo.updateOutlet as jest.Mock).mock.calls[1][2]).toEqual({ gstin: null });
  });

  it('404s an unknown outlet', async () => {
    await expect(setup().service.update('ghost', {} as never, admin)).rejects.toThrow('Outlet not found');
  });
});

describe('OutletsService.putFranchise', () => {
  it('refuses a company-owned outlet', async () => {
    await expect(setup().service.putFranchise('main', franchiseTerms as never, admin)).rejects.toMatchObject({ status: 409, response: { code: 'OUTLET_NOT_FRANCHISE' } });
  });

  it('upserts the agreement of a franchise outlet and audits it', async () => {
    const fr = { id: 'f1', franchiseeName: 'Green Valley Hospitality LLP', contactName: null, phone: null, email: null, startDate: new Date('2026-11-01T00:00:00Z'), royaltyPercent: D(6), marketingFeePercent: D(2), supplyMarkupPercent: D(10), active: true };
    const { service, repo, audits } = setup({ rows: { pol: row({ id: 'pol', ownership: 'FRANCHISE', franchise: fr }) } });
    const out = await service.putFranchise('pol', franchiseTerms as never, admin);
    expect(repo.upsertFranchise).toHaveBeenCalledWith(expect.anything(), 't1', 'pol', expect.objectContaining({ franchiseeName: 'Green Valley Hospitality LLP' }));
    const written = (repo.upsertFranchise as jest.Mock).mock.calls[0][3];
    expect(written.royaltyPercent.toFixed(2)).toBe('6.00');
    expect(written.startDate.toISOString()).toBe('2026-11-01T00:00:00.000Z');
    expect(out).toMatchObject({ royaltyPercent: '6.00', marketingFeePercent: '2.00', supplyMarkupPercent: '10.00', startDate: '2026-11-01' });
    expect(audits[0]).toMatchObject({ action: 'outlet.franchise', entityId: 'pol' });
  });
});
