import { Injectable } from '@nestjs/common';
import { OutletKind, OutletOwnership, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { CloneSetupPart, ClonePlan, SourceSetup } from './clone-setup';

type Tx = Prisma.TransactionClient;

/** What every outlet response carries (PLAN 2.4): the base fields, the new Phase 9 fields, the prefix, the agreement and counts. */
export const OUTLET_SELECT = {
  id: true,
  name: true,
  code: true,
  address: true,
  timezone: true,
  isActive: true,
  kind: true,
  ownership: true,
  legalName: true,
  gstin: true,
  stateCode: true,
  phone: true,
  outletSettings: { select: { invoicePrefix: true } },
  franchise: true,
  _count: { select: { userOutlets: true, devices: true, diningTables: { where: { isActive: true } } } },
} satisfies Prisma.OutletSelect;

export type OutletRow = Prisma.OutletGetPayload<{ select: typeof OUTLET_SELECT }>;

export interface OutletWriteData {
  name?: string;
  code?: string;
  address?: string | null;
  timezone?: string;
  isActive?: boolean;
  kind?: OutletKind;
  ownership?: OutletOwnership;
  legalName?: string | null;
  gstin?: string | null;
  stateCode?: string | null;
  phone?: string | null;
}

export interface FranchiseWriteData {
  franchiseeName: string;
  contactName: string | null;
  phone: string | null;
  email: string | null;
  startDate: Date;
  royaltyPercent: Prisma.Decimal;
  marketingFeePercent: Prisma.Decimal;
  supplyMarkupPercent: Prisma.Decimal;
  active: boolean;
}

/** Data access for outlets, their settings prefix, franchise agreements, admin access and clone setup. */
@Injectable()
export class OutletsRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 30_000 });
  }

  listForTenant(tenantId: string) {
    return this.prisma.outlet.findMany({ where: { tenantId }, select: OUTLET_SELECT, orderBy: { code: 'asc' } });
  }

  async listAssignedTo(userId: string, tenantId: string): Promise<OutletRow[]> {
    const rows = await this.prisma.userOutlet.findMany({
      where: { userId, outlet: { tenantId, isActive: true } },
      include: { outlet: { select: OUTLET_SELECT } },
      orderBy: { outlet: { code: 'asc' } },
    });
    return rows.map((r) => r.outlet);
  }

  findOne(id: string, tenantId: string) {
    return this.prisma.outlet.findFirst({ where: { id, tenantId }, select: OUTLET_SELECT });
  }

  async codeTaken(tenantId: string, code: string, exceptId?: string): Promise<boolean> {
    const row = await this.prisma.outlet.findFirst({
      where: { tenantId, code, ...(exceptId ? { NOT: { id: exceptId } } : {}) },
      select: { id: true },
    });
    return row !== null;
  }

  /**
   * True when another outlet of the tenant uses `prefix`. An outlet with no settings row bills with the default prefix
   * INV, so it counts as using it.
   */
  async prefixTaken(tenantId: string, prefix: string, exceptId?: string): Promise<boolean> {
    const row = await this.prisma.outletSettings.findFirst({
      where: { invoicePrefix: prefix, outlet: { tenantId }, ...(exceptId ? { outletId: { not: exceptId } } : {}) },
      select: { outletId: true },
    });
    if (row) return true;
    if (prefix !== 'INV') return false;
    const bare = await this.prisma.outlet.findFirst({
      where: { tenantId, outletSettings: { is: null }, ...(exceptId ? { id: { not: exceptId } } : {}) },
      select: { id: true },
    });
    return bare !== null;
  }

  /** The invoice prefix the outlet bills with now (INV when it has no settings row). */
  async currentPrefix(outletId: string): Promise<string> {
    const row = await this.prisma.outletSettings.findFirst({ where: { outletId }, select: { invoicePrefix: true } });
    return row?.invoicePrefix ?? 'INV';
  }

  /** True when the outlet has any journal entry (ownership is then locked). */
  async hasJournalEntries(outletId: string): Promise<boolean> {
    const row = await this.prisma.journalEntry.findFirst({ where: { outletId }, select: { id: true } });
    return row !== null;
  }

  // ---- writes (all inside the caller's transaction) -------------------------------

  createOutlet(tx: Tx, data: OutletWriteData & { id: string; tenantId: string; name: string; code: string }) {
    return tx.outlet.create({ data, select: { id: true } });
  }

  updateOutlet(tx: Tx, id: string, data: OutletWriteData) {
    return tx.outlet.update({ where: { id }, data, select: { id: true } });
  }

  /** OutletSettings for an outlet: the prefix and, for a new outlet, the copied fields. */
  upsertSettings(tx: Tx, outletId: string, data: Omit<Prisma.OutletSettingsUncheckedCreateInput, 'outletId'>) {
    return tx.outletSettings.upsert({ where: { outletId }, create: { outletId, ...data }, update: data });
  }

  /** One row per user holding the admin persona anywhere in the tenant (the persona they already hold as admin). */
  async adminAssignments(tx: Tx, tenantId: string): Promise<{ userId: string; personaId: string }[]> {
    const rows = await tx.userOutlet.findMany({
      where: { persona: { tenantId, key: 'admin' }, user: { tenantId } },
      select: { userId: true, personaId: true },
    });
    const seen = new Map<string, string>();
    for (const r of rows) if (!seen.has(r.userId)) seen.set(r.userId, r.personaId);
    return [...seen].map(([userId, personaId]) => ({ userId, personaId }));
  }

  async createUserOutlets(tx: Tx, rows: { userId: string; outletId: string; personaId: string }[]) {
    if (rows.length === 0) return;
    await tx.userOutlet.createMany({ data: rows, skipDuplicates: true });
  }

  upsertFranchise(tx: Tx, tenantId: string, outletId: string, data: FranchiseWriteData) {
    return tx.franchiseAgreement.upsert({
      where: { outletId },
      create: { tenantId, outletId, ...data },
      update: data,
    });
  }

  deactivateFranchise(tx: Tx, outletId: string) {
    return tx.franchiseAgreement.updateMany({ where: { outletId }, data: { active: false } });
  }

  // ---- clone setup -----------------------------------------------------------------

  /** Reads the parts of the source outlet's setup that were selected. */
  async readCloneSource(tx: Tx, sourceId: string, parts: ReadonlySet<CloneSetupPart>): Promise<SourceSetup> {
    const has = (p: CloneSetupPart) => parts.has(p);
    const outlet = await tx.outlet.findFirst({ where: { id: sourceId }, select: { timezone: true } });
    const empty = <T>(): Promise<T[]> => Promise.resolve([] as T[]);

    const [settings, areas, tables, printers, routes, locations, levels, productOutlets, variantPrices, comboOutlets, priceRules, hr, stations, shiftTemplates] =
      await Promise.all([
        has('settings') || has('tax') ? tx.outletSettings.findFirst({ where: { outletId: sourceId } }) : Promise.resolve(null),
        has('floor') ? tx.area.findMany({ where: { outletId: sourceId, isActive: true }, orderBy: { sortOrder: 'asc' } }) : empty<never>(),
        has('floor') ? tx.diningTable.findMany({ where: { outletId: sourceId, isActive: true }, orderBy: { name: 'asc' } }) : empty<never>(),
        has('printers') ? tx.printer.findMany({ where: { outletId: sourceId, isActive: true }, orderBy: { name: 'asc' } }) : empty<never>(),
        has('printers') ? tx.stationRoute.findMany({ where: { outletId: sourceId } }) : empty<never>(),
        has('stockLocations') ? tx.stockLocation.findMany({ where: { outletId: sourceId, isActive: true }, orderBy: { sortOrder: 'asc' } }) : empty<never>(),
        has('stockLocations') ? tx.stockLevel.findMany({ where: { location: { outletId: sourceId, isActive: true }, parLevel: { gt: 0 } } }) : empty<never>(),
        has('menu') ? tx.productOutlet.findMany({ where: { outletId: sourceId } }) : empty<never>(),
        has('menu') ? tx.variantOutletPrice.findMany({ where: { outletId: sourceId } }) : empty<never>(),
        has('menu') ? tx.comboOutlet.findMany({ where: { outletId: sourceId } }) : empty<never>(),
        has('priceRules') ? tx.priceRule.findMany({ where: { outletId: sourceId } }) : empty<never>(),
        has('hrConfig') ? tx.hrConfig.findFirst({ where: { outletId: sourceId } }) : Promise.resolve(null),
        has('stations') ? tx.station.findMany({ where: { outletId: sourceId, active: true }, orderBy: { name: 'asc' } }) : empty<never>(),
        has('shiftTemplates') ? tx.shiftTemplate.findMany({ where: { outletId: sourceId, active: true }, orderBy: { name: 'asc' } }) : empty<never>(),
      ]);

    return {
      timezone: outlet?.timezone ?? 'Asia/Kolkata',
      settings: settings
        ? {
            serviceChargePercent: settings.serviceChargePercent,
            serviceChargeTypes: settings.serviceChargeTypes,
            roundingMode: settings.roundingMode,
            orderPrefix: settings.orderPrefix,
            countryCode: settings.countryCode,
          }
        : null,
      areas,
      tables,
      printers,
      routes,
      locations,
      levels,
      productOutlets,
      variantPrices,
      comboOutlets,
      priceRules,
      hrConfig: hr ? (hr.config as Prisma.InputJsonValue) : null,
      stations,
      shiftTemplates,
    };
  }

  /** Writes the plan in dependency order (areas before tables, printers before routes, locations before levels). */
  async writeClone(tx: Tx, plan: ClonePlan): Promise<void> {
    if (plan.areas.length) await tx.area.createMany({ data: plan.areas });
    if (plan.tables.length) await tx.diningTable.createMany({ data: plan.tables });
    if (plan.printers.length) await tx.printer.createMany({ data: plan.printers });
    if (plan.routes.length) await tx.stationRoute.createMany({ data: plan.routes });
    if (plan.locations.length) await tx.stockLocation.createMany({ data: plan.locations });
    if (plan.levels.length) await tx.stockLevel.createMany({ data: plan.levels });
    if (plan.productOutlets.length) await tx.productOutlet.createMany({ data: plan.productOutlets });
    if (plan.variantPrices.length) await tx.variantOutletPrice.createMany({ data: plan.variantPrices });
    if (plan.comboOutlets.length) await tx.comboOutlet.createMany({ data: plan.comboOutlets });
    if (plan.priceRules.length) await tx.priceRule.createMany({ data: plan.priceRules });
    if (plan.hrConfig) await tx.hrConfig.create({ data: plan.hrConfig });
    if (plan.stations.length) await tx.station.createMany({ data: plan.stations });
    if (plan.shiftTemplates.length) await tx.shiftTemplate.createMany({ data: plan.shiftTemplates });
  }
}
