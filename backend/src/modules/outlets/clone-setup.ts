import { OrderType, Prisma, PrinterConnection, RoundingMode, StockLocationKind, TableShape } from '@prisma/client';

/** The parts of an outlet's setup a new outlet can copy (PLAN 2.4). Devices, users, stock, orders and journals never are. */
export const CLONE_PARTS = [
  'settings',
  'tax',
  'floor',
  'printers',
  'stockLocations',
  'menu',
  'priceRules',
  'hrConfig',
  'stations',
  'shiftTemplates',
] as const;
export type CloneSetupPart = (typeof CLONE_PARTS)[number];

/** What the repository reads from the source outlet, only for the selected parts (the rest stay empty). */
export interface SourceSetup {
  timezone: string;
  settings: {
    serviceChargePercent: Prisma.Decimal;
    serviceChargeTypes: OrderType[];
    roundingMode: RoundingMode;
    orderPrefix: string;
    countryCode: string;
  } | null;
  areas: { id: string; name: string; sortOrder: number; priceMarkupPercent: Prisma.Decimal; isSmoking: boolean }[];
  tables: { areaId: string; name: string; seats: number; shape: TableShape; posX: number; posY: number }[];
  printers: {
    id: string;
    name: string;
    connection: PrinterConnection;
    host: string | null;
    port: number;
    paperWidth: number;
    copies: number;
    language: string;
    isReceipt: boolean;
  }[];
  routes: { station: string; printerId: string | null; fallbackPrinterId: string | null }[];
  locations: {
    id: string;
    name: string;
    kind: StockLocationKind;
    stations: string[];
    isDefaultSales: boolean;
    sortOrder: number;
  }[];
  levels: { locationId: string; stockItemId: string; parLevel: Prisma.Decimal }[];
  productOutlets: { productId: string; price: Prisma.Decimal | null; listed: boolean }[];
  variantPrices: { variantId: string; price: Prisma.Decimal }[];
  comboOutlets: { comboId: string; price: Prisma.Decimal | null; listed: boolean }[];
  priceRules: {
    name: string;
    percentOff: Prisma.Decimal;
    categoryIds: string[];
    productIds: string[];
    days: number[];
    startTime: string;
    endTime: string;
    isActive: boolean;
  }[];
  hrConfig: Prisma.InputJsonValue | null;
  stations: { name: string }[];
  shiftTemplates: { name: string; startTime: string; endTime: string; breakMinutes: number; color: string | null }[];
}

export interface ClonePlan {
  /** Fields merged into the new outlet's OutletSettings row (invoicePrefix is set by the caller). */
  settings: {
    serviceChargePercent?: Prisma.Decimal;
    serviceChargeTypes?: OrderType[];
    roundingMode?: RoundingMode;
    orderPrefix?: string;
    countryCode?: string;
  };
  areas: Prisma.AreaCreateManyInput[];
  tables: Prisma.DiningTableCreateManyInput[];
  printers: Prisma.PrinterCreateManyInput[];
  routes: Prisma.StationRouteCreateManyInput[];
  locations: Prisma.StockLocationCreateManyInput[];
  levels: Prisma.StockLevelCreateManyInput[];
  productOutlets: Prisma.ProductOutletCreateManyInput[];
  variantPrices: Prisma.VariantOutletPriceCreateManyInput[];
  comboOutlets: Prisma.ComboOutletCreateManyInput[];
  priceRules: Prisma.PriceRuleCreateManyInput[];
  hrConfig: Prisma.HrConfigUncheckedCreateInput | null;
  stations: Prisma.StationCreateManyInput[];
  shiftTemplates: Prisma.ShiftTemplateCreateManyInput[];
  /** Count per selected part, for the "Copied: ..." toast. `areas` is an extra key next to `floor` (tables). */
  cloned: Record<string, number>;
}

export interface CloneContext {
  tenantId: string;
  targetId: string;
  newId: () => string;
}

export function emptyClonePlan(): ClonePlan {
  return {
    settings: {},
    areas: [],
    tables: [],
    printers: [],
    routes: [],
    locations: [],
    levels: [],
    productOutlets: [],
    variantPrices: [],
    comboOutlets: [],
    priceRules: [],
    hrConfig: null,
    stations: [],
    shiftTemplates: [],
    cloned: {},
  };
}

const ZERO = new Prisma.Decimal(0);

/**
 * Pure: turns what was read from the source outlet into the rows to create for the new one. Ids are fresh, links are
 * remapped (tables to their copied area, routes to their copied printers, levels to their copied locations), printers
 * come over offline, stock levels at 0 on hand with the source par, and 86 flags are never copied.
 */
export function buildClonePlan(src: SourceSetup, ctx: CloneContext, parts: ReadonlySet<CloneSetupPart>): ClonePlan {
  const plan = emptyClonePlan();
  const { tenantId, targetId } = ctx;
  for (const part of parts) plan.cloned[part] = 0;

  if (parts.has('settings') && src.settings) {
    plan.settings.orderPrefix = src.settings.orderPrefix;
    plan.settings.countryCode = src.settings.countryCode;
    plan.cloned.settings = 1;
  }
  if (parts.has('tax') && src.settings) {
    plan.settings.serviceChargePercent = src.settings.serviceChargePercent;
    plan.settings.serviceChargeTypes = src.settings.serviceChargeTypes;
    plan.settings.roundingMode = src.settings.roundingMode;
    plan.cloned.tax = 1;
  }

  if (parts.has('floor')) {
    const areaIds = new Map<string, string>();
    for (const a of src.areas) {
      const id = ctx.newId();
      areaIds.set(a.id, id);
      plan.areas.push({
        id,
        tenantId,
        outletId: targetId,
        name: a.name,
        sortOrder: a.sortOrder,
        priceMarkupPercent: a.priceMarkupPercent,
        isSmoking: a.isSmoking,
        isActive: true,
      });
    }
    for (const t of src.tables) {
      const areaId = areaIds.get(t.areaId);
      if (!areaId) continue;
      plan.tables.push({
        id: ctx.newId(),
        tenantId,
        outletId: targetId,
        areaId,
        name: t.name,
        seats: t.seats,
        shape: t.shape,
        posX: t.posX,
        posY: t.posY,
        isActive: true,
      });
    }
    plan.cloned.floor = plan.tables.length;
    plan.cloned.areas = plan.areas.length;
  }

  if (parts.has('printers')) {
    const printerIds = new Map<string, string>();
    for (const p of src.printers) {
      const id = ctx.newId();
      printerIds.set(p.id, id);
      plan.printers.push({
        id,
        tenantId,
        outletId: targetId,
        name: p.name,
        connection: p.connection,
        host: p.host,
        port: p.port,
        paperWidth: p.paperWidth,
        copies: p.copies,
        language: p.language,
        isReceipt: p.isReceipt,
        isActive: true,
        lastStatus: 'OFFLINE',
        lastSeenAt: null,
      });
    }
    for (const r of src.routes) {
      plan.routes.push({
        id: ctx.newId(),
        tenantId,
        outletId: targetId,
        station: r.station,
        printerId: r.printerId ? (printerIds.get(r.printerId) ?? null) : null,
        fallbackPrinterId: r.fallbackPrinterId ? (printerIds.get(r.fallbackPrinterId) ?? null) : null,
      });
    }
    plan.cloned.printers = plan.printers.length;
  }

  if (parts.has('stockLocations')) {
    const locationIds = new Map<string, string>();
    for (const l of src.locations) {
      const id = ctx.newId();
      locationIds.set(l.id, id);
      plan.locations.push({
        id,
        tenantId,
        outletId: targetId,
        name: l.name,
        kind: l.kind,
        stations: l.stations,
        isDefaultSales: l.isDefaultSales,
        sortOrder: l.sortOrder,
        isActive: true,
      });
    }
    for (const lv of src.levels) {
      const locationId = locationIds.get(lv.locationId);
      if (!locationId) continue;
      plan.levels.push({ locationId, stockItemId: lv.stockItemId, onHand: ZERO, parLevel: lv.parLevel });
    }
    plan.cloned.stockLocations = plan.locations.length;
  }

  if (parts.has('menu')) {
    for (const r of src.productOutlets) {
      plan.productOutlets.push({
        productId: r.productId,
        outletId: targetId,
        tenantId,
        price: r.price,
        listed: r.listed,
        is86: false,
        auto86: false,
      });
    }
    for (const r of src.variantPrices) {
      plan.variantPrices.push({ variantId: r.variantId, outletId: targetId, tenantId, price: r.price });
    }
    for (const r of src.comboOutlets) {
      plan.comboOutlets.push({ comboId: r.comboId, outletId: targetId, tenantId, price: r.price, listed: r.listed });
    }
    plan.cloned.menu = plan.productOutlets.length + plan.variantPrices.length + plan.comboOutlets.length;
  }

  if (parts.has('priceRules')) {
    for (const r of src.priceRules) {
      plan.priceRules.push({
        tenantId,
        outletId: targetId,
        name: r.name,
        percentOff: r.percentOff,
        categoryIds: r.categoryIds,
        productIds: r.productIds,
        days: r.days,
        startTime: r.startTime,
        endTime: r.endTime,
        isActive: r.isActive,
      });
    }
    plan.cloned.priceRules = plan.priceRules.length;
  }

  if (parts.has('hrConfig') && src.hrConfig !== null) {
    plan.hrConfig = { outletId: targetId, tenantId, config: src.hrConfig };
    plan.cloned.hrConfig = 1;
  }

  if (parts.has('stations')) {
    for (const s of src.stations) plan.stations.push({ tenantId, outletId: targetId, name: s.name, active: true });
    plan.cloned.stations = plan.stations.length;
  }

  if (parts.has('shiftTemplates')) {
    for (const t of src.shiftTemplates) {
      plan.shiftTemplates.push({
        tenantId,
        outletId: targetId,
        name: t.name,
        startTime: t.startTime,
        endTime: t.endTime,
        breakMinutes: t.breakMinutes,
        color: t.color,
        active: true,
      });
    }
    plan.cloned.shiftTemplates = plan.shiftTemplates.length;
  }

  return plan;
}
