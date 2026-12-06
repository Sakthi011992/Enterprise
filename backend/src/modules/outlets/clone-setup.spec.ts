import { Prisma } from '@prisma/client';
import { buildClonePlan, CloneSetupPart, SourceSetup } from './clone-setup';

const D = (v: string | number) => new Prisma.Decimal(v);

function source(): SourceSetup {
  return {
    timezone: 'Asia/Kolkata',
    settings: { serviceChargePercent: D(5), serviceChargeTypes: ['DINE_IN'], roundingMode: 'NEAREST_1', orderPrefix: 'A', countryCode: 'IN' },
    areas: [
      { id: 'a1', name: 'Hall', sortOrder: 0, priceMarkupPercent: D(0), isSmoking: false },
      { id: 'a2', name: 'Rooftop', sortOrder: 1, priceMarkupPercent: D(10), isSmoking: true },
    ],
    tables: [
      { areaId: 'a1', name: 'T1', seats: 4, shape: 'SQUARE', posX: 1, posY: 2 },
      { areaId: 'a2', name: 'R1', seats: 2, shape: 'ROUND', posX: 3, posY: 4 },
      { areaId: 'gone', name: 'X', seats: 2, shape: 'ROUND', posX: 0, posY: 0 },
    ],
    printers: [
      { id: 'pr1', name: 'Bar BOT', connection: 'LAN', host: '10.0.0.5', port: 9100, paperWidth: 80, copies: 1, language: 'en', isReceipt: false },
      { id: 'pr2', name: 'Receipt', connection: 'LAN', host: '10.0.0.6', port: 9100, paperWidth: 80, copies: 1, language: 'en', isReceipt: true },
    ],
    routes: [
      { station: 'BAR', printerId: 'pr1', fallbackPrinterId: 'pr2' },
      { station: 'KITCHEN', printerId: 'other', fallbackPrinterId: null },
    ],
    locations: [
      { id: 'l1', name: 'Bar', kind: 'BAR', stations: ['BAR'], isDefaultSales: false, sortOrder: 0 },
      { id: 'l2', name: 'Kitchen', kind: 'KITCHEN', stations: ['KITCHEN'], isDefaultSales: true, sortOrder: 1 },
    ],
    levels: [
      { locationId: 'l1', stockItemId: 's1', parLevel: D(12) },
      { locationId: 'l9', stockItemId: 's2', parLevel: D(3) },
    ],
    productOutlets: [{ productId: 'p1', price: D(385), listed: true }, { productId: 'p2', price: null, listed: false }],
    variantPrices: [{ variantId: 'v1', price: D(495) }],
    comboOutlets: [{ comboId: 'c1', price: null, listed: false }],
    priceRules: [{ name: 'Happy hour', percentOff: D(30), categoryIds: ['c1'], productIds: [], days: [1, 2], startTime: '17:00', endTime: '20:00', isActive: true }],
    hrConfig: { overtime: true },
    stations: [{ name: 'Main bar' }],
    shiftTemplates: [{ name: 'Evening', startTime: '16:00', endTime: '00:00', breakMinutes: 30, color: 'accent' }],
  };
}

let n = 0;
const ctx = () => ({ tenantId: 't1', targetId: 'new', newId: () => `id${++n}` });
const all = new Set<CloneSetupPart>([
  'settings', 'tax', 'floor', 'printers', 'stockLocations', 'menu', 'priceRules', 'hrConfig', 'stations', 'shiftTemplates',
]);

describe('buildClonePlan', () => {
  beforeEach(() => {
    n = 0;
  });

  it('copies nothing for an empty selection', () => {
    const plan = buildClonePlan(source(), ctx(), new Set());
    expect(plan.cloned).toEqual({});
    expect(plan.areas).toHaveLength(0);
    expect(plan.settings).toEqual({});
  });

  it('copies areas and tables with fresh ids, remapped areas and the same names', () => {
    const plan = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['floor']));
    expect(plan.areas.map((a) => [a.name, a.outletId, a.tenantId])).toEqual([['Hall', 'new', 't1'], ['Rooftop', 'new', 't1']]);
    expect(plan.areas[0].id).not.toBe('a1');
    expect(plan.tables.map((t) => t.name)).toEqual(['T1', 'R1']); // the orphan table is dropped
    expect(plan.tables[0].areaId).toBe(plan.areas[0].id);
    expect(plan.tables[1].areaId).toBe(plan.areas[1].id);
    expect(plan.areas[1].priceMarkupPercent).toEqual(D(10));
    expect(plan.cloned).toEqual({ floor: 2, areas: 2 });
  });

  it('copies printers offline and remaps station routes to the new printers', () => {
    const plan = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['printers']));
    expect(plan.printers.every((p) => p.lastStatus === 'OFFLINE' && p.lastSeenAt === null)).toBe(true);
    expect(plan.routes[0]).toMatchObject({ station: 'BAR', printerId: plan.printers[0].id, fallbackPrinterId: plan.printers[1].id });
    expect(plan.routes[1].printerId).toBeNull(); // pointed at a printer that is not in the copy
    expect(plan.cloned.printers).toBe(2);
  });

  it('copies stock locations with on-hand 0 and the source par', () => {
    const plan = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['stockLocations']));
    expect(plan.locations.map((l) => l.name)).toEqual(['Bar', 'Kitchen']);
    expect(plan.levels).toHaveLength(1);
    expect(plan.levels[0]).toMatchObject({ locationId: plan.locations[0].id, stockItemId: 's1' });
    expect(plan.levels[0].onHand).toEqual(D(0));
    expect(plan.levels[0].parLevel).toEqual(D(12));
  });

  it('copies menu rows with is86 false', () => {
    const plan = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['menu']));
    expect(plan.productOutlets).toEqual([
      { productId: 'p1', outletId: 'new', tenantId: 't1', price: D(385), listed: true, is86: false, auto86: false },
      { productId: 'p2', outletId: 'new', tenantId: 't1', price: null, listed: false, is86: false, auto86: false },
    ]);
    expect(plan.variantPrices[0]).toMatchObject({ variantId: 'v1', outletId: 'new' });
    expect(plan.comboOutlets[0]).toMatchObject({ comboId: 'c1', listed: false });
    expect(plan.cloned.menu).toBe(4);
  });

  it('splits settings and tax between the two parts', () => {
    const settings = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['settings']));
    expect(settings.settings).toEqual({ orderPrefix: 'A', countryCode: 'IN' });
    const tax = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['tax']));
    expect(tax.settings).toEqual({ serviceChargePercent: D(5), serviceChargeTypes: ['DINE_IN'], roundingMode: 'NEAREST_1' });
  });

  it('copies price rules, HR config, stations and shift templates for the new outlet', () => {
    const plan = buildClonePlan(source(), ctx(), new Set<CloneSetupPart>(['priceRules', 'hrConfig', 'stations', 'shiftTemplates']));
    expect(plan.priceRules[0]).toMatchObject({ outletId: 'new', name: 'Happy hour' });
    expect(plan.hrConfig).toEqual({ outletId: 'new', tenantId: 't1', config: { overtime: true } });
    expect(plan.stations[0]).toMatchObject({ outletId: 'new', name: 'Main bar', active: true });
    expect(plan.shiftTemplates[0]).toMatchObject({ outletId: 'new', name: 'Evening' });
    expect(plan.cloned).toEqual({ priceRules: 1, hrConfig: 1, stations: 1, shiftTemplates: 1 });
  });

  it('reports 0 for a selected part that has nothing to copy', () => {
    const empty: SourceSetup = { ...source(), settings: null, hrConfig: null, areas: [], tables: [] };
    const plan = buildClonePlan(empty, ctx(), all);
    expect(plan.cloned.settings).toBe(0);
    expect(plan.cloned.hrConfig).toBe(0);
    expect(plan.cloned.floor).toBe(0);
  });
});
