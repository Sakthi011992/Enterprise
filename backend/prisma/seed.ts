import {
  PrismaClient,
  Prisma,
  LoginMethod,
  OutletKind,
  OutletOwnership,
  PaymentMethod,
  OrderType,
  Platform,
  PrinterConnection,
  RoundingMode,
  StockLocationKind,
  StockUnit,
  TableShape,
  TicketKind,
} from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { createHash, randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { validateTokenPayload } from '../src/themes/theme-tokens.schema';
import { DEFAULT_PERSONAS, PERMISSION_CATALOG } from '../src/common/permissions/catalog';
import { businessDateFor, localParts, toDateOnly } from '../src/common/pricing/business-date';
import { newQrToken } from '../src/modules/guest-auth/guest-utils';
import { hashToken } from '../src/modules/auth/token.util';
import { DEFAULT_QUEUE_CONFIG } from '../src/modules/queue-config/queue-config.types';
import { queueToken } from '../src/modules/queue/queue-math';
import { DEFAULT_CRM_CONFIG } from '../src/modules/crm-config/crm-config.types';
import { DEFAULT_RESERVATION_CONFIG } from '../src/modules/reservation-config/reservation-config.types';
import { zonedInstant } from '../src/modules/reservations/reservation-math';
import { AccountingConfigRepository } from '../src/modules/accounting-config/accounting-config.repository';
import { AccountingSetupService } from '../src/modules/accounting-config/accounting-setup.service';
import { DEFAULT_HR_CONFIG } from '../src/modules/hr-config/hr-config.types';
import { leaveYearOf, mondayOf, shiftInstants, weekDates } from '../src/modules/hr/hr-math';
import { DEFAULT_GUEST_CONFIG, DEFAULT_STATIC_OTP } from '../src/modules/guest-config/guest-config.types';
import { ensurePlatformAccounts, platformAccountsFromEnv, randomPassword } from './platform-accounts';
import { assertDemoSeedAllowed } from './seed-guard';
import { adjustPrice } from '../src/modules/multi-outlet/multi-outlet-math';
import { MULTI_OUTLET_DEFAULTS } from '../src/modules/multi-outlet/multi-outlet-config.types';
import { DEFAULT_ADDONS, DEFAULT_PLANS, FEATURE_CATALOG, LIMIT_KEYS } from '../src/modules/saas/saas-catalog';
import { financialYear, fingerprint, invoiceLines, invoiceSubtotal, periodFor, saasTax } from '../src/modules/saas/saas-math';

// Plain client, no tenant extension: every write below passes tenantId explicitly.
const prisma = new PrismaClient();

const DEFAULT_TENANT_SLUG = 'default';
const MAIN_OUTLET_CODE = 'MAIN';

function requireId(map: Map<string, string>, key: string): string {
  const id = map.get(key);
  if (!id) throw new Error(`Persona "${key}" was not seeded`);
  return id;
}

// ---------------------------------------------------------------------------
// Phase 2 demo: bar and kitchen menu, floor plan, printers (PLAN.md P2-A step 4).
// Idempotent: every block looks the row up first (or upserts on a unique key) and leaves existing rows alone.
// ---------------------------------------------------------------------------

const TAX_CLASS_DEFS: {
  name: string;
  code: string;
  rate: string;
  components: { name: string; rate: number }[];
  inclusive: boolean;
  isLiquor: boolean;
}[] = [
  { name: 'GST 5% (restaurant)', code: 'GST5', rate: '5.00', components: [{ name: 'CGST', rate: 2.5 }, { name: 'SGST', rate: 2.5 }], inclusive: false, isLiquor: false },
  { name: 'VAT 20% (liquor)', code: 'VAT_LIQUOR', rate: '20.00', components: [{ name: 'VAT', rate: 20 }], inclusive: false, isLiquor: true },
  { name: 'GST 18%', code: 'GST18', rate: '18.00', components: [{ name: 'CGST', rate: 9 }, { name: 'SGST', rate: 9 }], inclusive: false, isLiquor: false },
];

// station = routing key (Category.station), ticketKind BOT for drinks.
const CATEGORY_DEFS: { name: string; station: string; ticketKind: TicketKind; tax: string; sortOrder: number; color: string }[] = [
  { name: 'Spirits', station: 'BAR', ticketKind: TicketKind.BOT, tax: 'VAT_LIQUOR', sortOrder: 1, color: '#7A4E2D' },
  { name: 'Beer & draught', station: 'BAR', ticketKind: TicketKind.BOT, tax: 'VAT_LIQUOR', sortOrder: 2, color: '#C98A1B' },
  { name: 'Cocktails', station: 'BAR', ticketKind: TicketKind.BOT, tax: 'VAT_LIQUOR', sortOrder: 3, color: '#D1495B' },
  { name: 'Wine', station: 'BAR', ticketKind: TicketKind.BOT, tax: 'VAT_LIQUOR', sortOrder: 4, color: '#7B2D45' },
  { name: 'Mocktails & soft', station: 'BAR', ticketKind: TicketKind.BOT, tax: 'GST5', sortOrder: 5, color: '#2E8B57' },
  { name: 'Bar bites', station: 'KITCHEN', ticketKind: TicketKind.KOT, tax: 'GST5', sortOrder: 6, color: '#E07A1F' },
  { name: 'Mains', station: 'KITCHEN', ticketKind: TicketKind.KOT, tax: 'GST5', sortOrder: 7, color: '#3B6EA8' },
  { name: 'Desserts', station: 'KITCHEN', ticketKind: TicketKind.KOT, tax: 'GST5', sortOrder: 8, color: '#8E5BA8' },
];

type VariantDef = { name: string; price: string; isDefault: boolean };
const PRODUCT_DEFS: { name: string; category: string; price?: string; variants?: VariantDef[]; spiritServe?: boolean }[] = [
  {
    name: 'House Whisky', category: 'Spirits', spiritServe: true,
    variants: [
      { name: '30 ml', price: '180.00', isDefault: false },
      { name: '60 ml', price: '340.00', isDefault: true },
      { name: 'Bottle', price: '4800.00', isDefault: false },
    ],
  },
  {
    name: 'Single Malt 12Y', category: 'Spirits', spiritServe: true,
    // Matches the POS board: ₹540 / 60 ml, served "On the rocks" (no extra charge).
    variants: [
      { name: '30 ml', price: '280.00', isDefault: false },
      { name: '60 ml', price: '540.00', isDefault: true },
    ],
  },
  { name: 'Premium Lager 650 ml', category: 'Beer & draught', price: '300.00' },
  { name: 'Classic Mojito', category: 'Cocktails', price: '350.00' },
  { name: 'Old Fashioned', category: 'Cocktails', price: '420.00' },
  {
    name: 'House Red Wine', category: 'Wine',
    variants: [
      { name: 'Glass 150 ml', price: '350.00', isDefault: true },
      { name: 'Bottle 750 ml', price: '1500.00', isDefault: false },
    ],
  },
  { name: 'Virgin Mojito', category: 'Mocktails & soft', price: '220.00' },
  { name: 'Cola', category: 'Mocktails & soft', price: '120.00' },
  { name: 'Chicken Wings (8 pc)', category: 'Bar bites', price: '350.00' },
  { name: 'Masala Peanuts', category: 'Bar bites', price: '120.00' },
  { name: 'Chicken Biryani', category: 'Mains', price: '380.00' },
  { name: 'Paneer Butter Masala', category: 'Mains', price: '340.00' },
  { name: 'Chocolate Brownie', category: 'Desserts', price: '220.00' },
];

const AREA_DEFS = [
  { name: 'Indoor', sortOrder: 1, priceMarkupPercent: '0.00' },
  { name: 'Rooftop', sortOrder: 2, priceMarkupPercent: '10.00' },
  { name: 'Bar counter', sortOrder: 3, priceMarkupPercent: '0.00' },
];

// posX / posY are cells on the floor setup grid (12 columns x 8 rows), not pixels.
function demoTables(): { name: string; area: string; seats: number; shape: TableShape; posX: number; posY: number }[] {
  const out: { name: string; area: string; seats: number; shape: TableShape; posX: number; posY: number }[] = [];
  for (let i = 1; i <= 9; i++) {
    out.push({ name: `R${i}`, area: 'Rooftop', seats: 4, shape: TableShape.SQUARE, posX: ((i - 1) % 3) * 2, posY: Math.floor((i - 1) / 3) * 2 });
  }
  for (let i = 1; i <= 4; i++) {
    out.push({ name: `T${i}`, area: 'Indoor', seats: 4, shape: TableShape.ROUND, posX: (i - 1) * 2, posY: 0 });
  }
  for (let i = 1; i <= 10; i++) {
    out.push({ name: `Bar ${i}`, area: 'Bar counter', seats: 1, shape: TableShape.LONG, posX: i - 1, posY: 0 });
  }
  return out;
}

async function seedPosDemo(tenantId: string, outletId: string): Promise<void> {
  // Tax classes (the Phase 2 migration creates them for existing tenants; upsert covers fresh databases)
  const taxIdByCode = new Map<string, string>();
  for (const t of TAX_CLASS_DEFS) {
    const row = await prisma.taxClass.upsert({
      where: { tenantId_code: { tenantId, code: t.code } },
      update: {},
      create: { tenantId, name: t.name, code: t.code, rate: t.rate, components: t.components, inclusive: t.inclusive, isLiquor: t.isLiquor },
    });
    taxIdByCode.set(t.code, row.id);
  }

  // Categories
  const categoryIdByName = new Map<string, string>();
  for (const c of CATEGORY_DEFS) {
    const existing = await prisma.category.findFirst({ where: { tenantId, name: c.name } });
    const row =
      existing ??
      (await prisma.category.create({
        data: {
          tenantId,
          name: c.name,
          station: c.station,
          ticketKind: c.ticketKind,
          taxClassId: taxIdByCode.get(c.tax),
          sortOrder: c.sortOrder,
          color: c.color,
        },
      }));
    categoryIdByName.set(c.name, row.id);
  }

  // Modifier group: how to serve spirits
  let serveGroup = await prisma.modifierGroup.findFirst({ where: { tenantId, name: 'How to serve (spirits)' } });
  if (!serveGroup) {
    serveGroup = await prisma.modifierGroup.create({
      data: {
        tenantId,
        name: 'How to serve (spirits)',
        minSelect: 0,
        maxSelect: 1,
        showOn: ['POS'],
        options: {
          create: [
            { name: 'On the rocks', priceDelta: '0.00', sortOrder: 1 },
            { name: 'Neat', priceDelta: '0.00', sortOrder: 2 },
            { name: 'With soda', priceDelta: '40.00', sortOrder: 3 },
            { name: 'With water', priceDelta: '0.00', sortOrder: 4 },
          ],
        },
      },
    });
  }

  // Products (with variants where listed). Product price = default variant price.
  const productIdByName = new Map<string, string>();
  for (const p of PRODUCT_DEFS) {
    const existing = await prisma.product.findFirst({ where: { tenantId, name: p.name, deletedAt: null } });
    if (existing) {
      productIdByName.set(p.name, existing.id);
      continue;
    }
    const defaultVariant = p.variants?.find((v) => v.isDefault);
    const product = await prisma.product.create({
      data: {
        tenantId,
        name: p.name,
        price: defaultVariant ? defaultVariant.price : (p.price as string),
        categoryId: categoryIdByName.get(p.category),
        taxClassId: null, // category default applies
        variants: p.variants
          ? { create: p.variants.map((v, i) => ({ name: v.name, price: v.price, isDefault: v.isDefault, sortOrder: i + 1 })) }
          : undefined,
      },
    });
    productIdByName.set(p.name, product.id);
  }

  // Spirits take the serve modifier
  const spiritProductIds = PRODUCT_DEFS.filter((p) => p.spiritServe).map((p) => productIdByName.get(p.name)!);
  await prisma.productModifierGroup.createMany({
    data: spiritProductIds.map((productId) => ({ productId, groupId: serveGroup!.id, sortOrder: 1 })),
    skipDuplicates: true,
  });

  // Happy hour: 17:00 to 20:00, 30% off cocktails, all outlets
  const existingHappy = await prisma.priceRule.findFirst({ where: { tenantId, name: 'Happy hour' } });
  if (!existingHappy) {
    await prisma.priceRule.create({
      data: {
        tenantId,
        outletId: null,
        name: 'Happy hour',
        percentOff: '30.00',
        categoryIds: [categoryIdByName.get('Cocktails')!],
        productIds: [],
        days: [0, 1, 2, 3, 4, 5, 6],
        startTime: '17:00',
        endTime: '20:00',
        isActive: true,
      },
    });
  }

  // Outlet settings: 5% service charge on dine-in
  await prisma.outletSettings.upsert({
    where: { outletId },
    update: {},
    create: {
      outletId,
      serviceChargePercent: '5.00',
      serviceChargeTypes: [OrderType.DINE_IN],
      roundingMode: RoundingMode.NEAREST_1,
      orderPrefix: 'A',
      invoicePrefix: 'INV',
      countryCode: 'IN',
    },
  });

  // Floor plan: areas and tables
  const areaIdByName = new Map<string, string>();
  for (const a of AREA_DEFS) {
    const existing = await prisma.area.findFirst({ where: { outletId, name: a.name } });
    const row =
      existing ??
      (await prisma.area.create({
        data: { tenantId, outletId, name: a.name, sortOrder: a.sortOrder, priceMarkupPercent: a.priceMarkupPercent },
      }));
    areaIdByName.set(a.name, row.id);
  }
  for (const t of demoTables()) {
    await prisma.diningTable.upsert({
      where: { outletId_name: { outletId, name: t.name } },
      update: {},
      create: {
        tenantId,
        outletId,
        areaId: areaIdByName.get(t.area)!,
        name: t.name,
        seats: t.seats,
        shape: t.shape,
        posX: t.posX,
        posY: t.posY,
        qrToken: newQrToken(),
      },
    });
  }

  // Printers and station routes (LAN printers on the demo subnet)
  const printerDefs = [
    { name: 'Counter receipt', host: '192.168.1.30', isReceipt: true },
    { name: 'Main bar BOT', host: '192.168.1.31', isReceipt: false },
    { name: 'Kitchen KOT', host: '192.168.1.32', isReceipt: false },
  ];
  const printerIdByName = new Map<string, string>();
  for (const pr of printerDefs) {
    const existing = await prisma.printer.findFirst({ where: { tenantId, outletId, name: pr.name } });
    const row =
      existing ??
      (await prisma.printer.create({
        data: { tenantId, outletId, name: pr.name, connection: PrinterConnection.LAN, host: pr.host, port: 9100, isReceipt: pr.isReceipt },
      }));
    printerIdByName.set(pr.name, row.id);
  }
  const routes = [
    { station: 'BAR', printer: 'Main bar BOT' },
    { station: 'KITCHEN', printer: 'Kitchen KOT' },
  ];
  for (const r of routes) {
    await prisma.stationRoute.upsert({
      where: { outletId_station: { outletId, station: r.station } },
      update: {},
      create: { tenantId, outletId, station: r.station, printerId: printerIdByName.get(r.printer)! },
    });
  }
}

// ---------------------------------------------------------------------------
// Phase 3 demo: stock locations, items with opening stock and par, recipes, vendors and PO-0317
// (PLAN.md 1.8). Idempotent: rows are looked up or upserted, and opening stock is written once per
// item and location (an OPENING movement is the marker).
// ---------------------------------------------------------------------------

const STOCK_LOCATION_DEFS: { name: string; kind: StockLocationKind; stations: string[]; isDefaultSales: boolean; sortOrder: number }[] = [
  { name: 'Main store', kind: StockLocationKind.STORE, stations: [], isDefaultSales: false, sortOrder: 0 },
  { name: 'Bar', kind: StockLocationKind.BAR, stations: ['BAR'], isDefaultSales: false, sortOrder: 1 },
  { name: 'Kitchen', kind: StockLocationKind.KITCHEN, stations: ['KITCHEN', 'TANDOOR', 'GRILL'], isDefaultSales: true, sortOrder: 2 },
  { name: 'Cellar', kind: StockLocationKind.CELLAR, stations: [], isDefaultSales: false, sortOrder: 3 },
];

const VENDOR_NAMES = ['Metro Spirits Distributors', 'City Breweries Supply', 'Fresh Farm Produce', 'Glassware Co.'];

interface StockDef {
  name: string;
  category: string;
  unit: StockUnit;
  packSize: number;
  packName: string;
  purchaseUnitName: string;
  purchaseUnitQty: number;
  avgCost: string; // ₹ per base unit, 6 dp
  lastPurchaseRate?: string; // ₹ per purchase unit
  vendor?: string;
  isLiquor?: boolean;
  isKeg?: boolean;
  opening: { location: string; qty: number; par?: number }[]; // base units
}

// Prices are taken from PLAN.md where stated (House Whisky, Single Malt, Vodka, lager, keg, stout).
// Other items have no price in the plan: cost stays 0 and opening quantities are demo values.
const STOCK_DEFS: StockDef[] = [
  {
    name: 'House Whisky 750 ml', category: 'Spirits', unit: StockUnit.ML, packSize: 750, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 9000, avgCost: '1.466667', lastPurchaseRate: '13200.00',
    vendor: 'Metro Spirits Distributors', isLiquor: true,
    opening: [{ location: 'Bar', qty: 4500, par: 4500 }, { location: 'Main store', qty: 18000 }],
  },
  {
    name: 'Single Malt 12Y 750 ml', category: 'Spirits', unit: StockUnit.ML, packSize: 750, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 9000, avgCost: '4.160000', lastPurchaseRate: '37440.00',
    vendor: 'Metro Spirits Distributors', isLiquor: true,
    opening: [{ location: 'Bar', qty: 2250, par: 4500 }, { location: 'Main store', qty: 9000 }],
  },
  {
    name: 'Premium Vodka 750 ml', category: 'Spirits', unit: StockUnit.ML, packSize: 750, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 9000, avgCost: '1.933333', lastPurchaseRate: '17400.00',
    vendor: 'Metro Spirits Distributors', isLiquor: true,
    opening: [{ location: 'Bar', qty: 6410, par: 9000 }],
  },
  {
    name: 'Dark Rum 750 ml', category: 'Spirits', unit: StockUnit.ML, packSize: 750, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 9000, avgCost: '1.200000', lastPurchaseRate: '10800.00',
    vendor: 'Metro Spirits Distributors', isLiquor: true,
    opening: [{ location: 'Main store', qty: 9000 }],
  },
  {
    name: 'White Rum 750 ml', category: 'Spirits', unit: StockUnit.ML, packSize: 750, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 9000, avgCost: '1.200000', lastPurchaseRate: '10800.00',
    vendor: 'Metro Spirits Distributors', isLiquor: true,
    opening: [{ location: 'Bar', qty: 4500, par: 4500 }, { location: 'Main store', qty: 9000 }],
  },
  {
    name: 'Premium Lager 650 ml', category: 'Beer', unit: StockUnit.ML, packSize: 650, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 7800, avgCost: '0.487179', lastPurchaseRate: '3800.00',
    vendor: 'City Breweries Supply', isLiquor: true,
    opening: [{ location: 'Cellar', qty: 78000 }],
  },
  {
    name: 'Stout 500 ml', category: 'Beer', unit: StockUnit.ML, packSize: 500, packName: 'btl',
    purchaseUnitName: 'Case of 12 bottles', purchaseUnitQty: 6000, avgCost: '0.566667', lastPurchaseRate: '3400.00',
    vendor: 'City Breweries Supply', isLiquor: true,
    opening: [],
  },
  {
    name: 'Wheat beer keg 30 L', category: 'Beer', unit: StockUnit.ML, packSize: 30000, packName: 'keg',
    purchaseUnitName: 'Keg', purchaseUnitQty: 30000, avgCost: '0.260000', lastPurchaseRate: '7800.00',
    vendor: 'City Breweries Supply', isLiquor: true, isKeg: true,
    opening: [{ location: 'Cellar', qty: 90000 }],
  },
  {
    name: 'Soda 200 ml', category: 'Mixers', unit: StockUnit.ML, packSize: 200, packName: 'btl',
    purchaseUnitName: 'Case of 24 bottles', purchaseUnitQty: 4800, avgCost: '0.000000',
    opening: [{ location: 'Bar', qty: 2000 }],
  },
  {
    name: 'Sugar syrup', category: 'Mixers', unit: StockUnit.ML, packSize: 1000, packName: 'btl',
    purchaseUnitName: 'Bottle 1 L', purchaseUnitQty: 1000, avgCost: '0.000000',
    opening: [{ location: 'Bar', qty: 2000 }],
  },
  {
    name: 'Fresh mint', category: 'Produce', unit: StockUnit.G, packSize: 1000, packName: 'kg pack',
    purchaseUnitName: 'Kg pack', purchaseUnitQty: 1000, avgCost: '0.000000', vendor: 'Fresh Farm Produce',
    opening: [{ location: 'Bar', qty: 600, par: 1000 }],
  },
  {
    name: 'Lime', category: 'Produce', unit: StockUnit.PC, packSize: 1, packName: 'pc',
    purchaseUnitName: 'Crate of 100', purchaseUnitQty: 100, avgCost: '0.000000', vendor: 'Fresh Farm Produce',
    opening: [{ location: 'Bar', qty: 40 }],
  },
  {
    name: 'Chicken wings', category: 'Produce', unit: StockUnit.G, packSize: 1, packName: 'pack',
    purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '0.000000', vendor: 'Fresh Farm Produce',
    opening: [{ location: 'Kitchen', qty: 5000 }],
  },
  {
    name: 'Paneer', category: 'Produce', unit: StockUnit.G, packSize: 1, packName: 'pack',
    purchaseUnitName: 'Block 1 kg', purchaseUnitQty: 1000, avgCost: '0.000000', vendor: 'Fresh Farm Produce',
    opening: [{ location: 'Kitchen', qty: 2000 }],
  },
];

async function seedStockDemo(tenantId: string, outletId: string, adminId: string): Promise<void> {
  // Locations
  const locationIdByName = new Map<string, string>();
  for (const def of STOCK_LOCATION_DEFS) {
    const row = await prisma.stockLocation.upsert({
      where: { outletId_name: { outletId, name: def.name } },
      update: {},
      create: { tenantId, outletId, name: def.name, kind: def.kind, stations: def.stations, isDefaultSales: def.isDefaultSales, sortOrder: def.sortOrder },
    });
    locationIdByName.set(def.name, row.id);
  }

  // Vendors
  const vendorIdByName = new Map<string, string>();
  for (const name of VENDOR_NAMES) {
    const row = await prisma.vendor.upsert({
      where: { tenantId_name: { tenantId, name } },
      update: {},
      create: { tenantId, name, paymentTermsDays: 30 },
    });
    vendorIdByName.set(name, row.id);
  }

  // Stock items, opening stock (OPENING movements) and par
  const businessDay = toDateOnly(businessDateFor(new Date(), 'Asia/Kolkata', '05:00'));
  const itemIdByName = new Map<string, string>();
  for (const def of STOCK_DEFS) {
    const item = await prisma.stockItem.upsert({
      where: { tenantId_name: { tenantId, name: def.name } },
      update: {},
      create: {
        tenantId,
        name: def.name,
        categoryName: def.category,
        baseUnit: def.unit,
        packSize: def.packSize,
        packName: def.packName,
        purchaseUnitName: def.purchaseUnitName,
        purchaseUnitQty: def.purchaseUnitQty,
        avgCost: def.avgCost,
        lastPurchaseRate: def.lastPurchaseRate ?? null,
        preferredVendorId: def.vendor ? vendorIdByName.get(def.vendor) ?? null : null,
        isLiquor: def.isLiquor ?? false,
        isKeg: def.isKeg ?? false,
      },
    });
    itemIdByName.set(def.name, item.id);

    for (const op of def.opening) {
      const locationId = locationIdByName.get(op.location)!;
      await prisma.stockLevel.upsert({
        where: { locationId_stockItemId: { locationId, stockItemId: item.id } },
        update: {},
        create: { locationId, stockItemId: item.id, onHand: op.qty, parLevel: op.par ?? 0 },
      });
      const written = await prisma.stockMovement.count({
        where: { tenantId, stockItemId: item.id, locationId, type: 'OPENING' },
      });
      if (written === 0) {
        await prisma.stockMovement.create({
          data: {
            tenantId,
            outletId,
            locationId,
            stockItemId: item.id,
            type: 'OPENING',
            qty: op.qty,
            unitCost: def.avgCost,
            businessDate: businessDay,
            note: 'Opening stock (seed)',
          },
        });
      }
    }
  }

  // Product that the Phase 2 demo menu lacks: Paneer Tikka in Bar bites (KITCHEN station)
  const barBites = await prisma.category.findFirst({ where: { tenantId, name: 'Bar bites' } });
  let paneerTikka = await prisma.product.findFirst({ where: { tenantId, name: 'Paneer Tikka', deletedAt: null } });
  if (!paneerTikka) {
    paneerTikka = await prisma.product.create({
      data: { tenantId, name: 'Paneer Tikka', price: '320.00', categoryId: barBites?.id ?? null },
    });
  }

  // Recipes (PLAN.md 1.8). A recipe is skipped when it already exists for the product and variant.
  const productIdByName = async (name: string) => {
    const p = await prisma.product.findFirst({ where: { tenantId, name, deletedAt: null } });
    if (!p) throw new Error(`Product "${name}" missing for the stock demo`);
    return p.id;
  };
  const variantIdByName = async (productId: string, name: string) => {
    const v = await prisma.productVariant.findFirst({ where: { productId, name } });
    if (!v) throw new Error(`Variant "${name}" missing for the stock demo`);
    return v.id;
  };
  const seedRecipe = async (
    productId: string,
    variantId: string | null,
    lines: { item: string; qty: number; wastage: number }[],
  ) => {
    const existing = await prisma.recipe.findFirst({ where: { productId, variantId } });
    if (existing) return;
    await prisma.recipe.create({
      data: {
        tenantId,
        productId,
        variantId,
        lines: {
          create: lines.map((l, i) => ({
            stockItemId: itemIdByName.get(l.item)!,
            qty: l.qty,
            wastagePercent: l.wastage,
            sortOrder: i,
          })),
        },
      },
    });
  };

  const whisky = await productIdByName('House Whisky');
  await seedRecipe(whisky, await variantIdByName(whisky, '30 ml'), [{ item: 'House Whisky 750 ml', qty: 30, wastage: 2 }]);
  await seedRecipe(whisky, await variantIdByName(whisky, '60 ml'), [{ item: 'House Whisky 750 ml', qty: 60, wastage: 2 }]);
  await seedRecipe(whisky, await variantIdByName(whisky, 'Bottle'), [{ item: 'House Whisky 750 ml', qty: 750, wastage: 0 }]);

  const malt = await productIdByName('Single Malt 12Y');
  await seedRecipe(malt, await variantIdByName(malt, '30 ml'), [{ item: 'Single Malt 12Y 750 ml', qty: 30, wastage: 2 }]);
  await seedRecipe(malt, await variantIdByName(malt, '60 ml'), [{ item: 'Single Malt 12Y 750 ml', qty: 60, wastage: 2 }]);

  await seedRecipe(await productIdByName('Premium Lager 650 ml'), null, [{ item: 'Premium Lager 650 ml', qty: 650, wastage: 0 }]);
  await seedRecipe(await productIdByName('Classic Mojito'), null, [
    { item: 'White Rum 750 ml', qty: 60, wastage: 2 },
    { item: 'Fresh mint', qty: 8, wastage: 0 },
    { item: 'Sugar syrup', qty: 20, wastage: 0 },
    { item: 'Soda 200 ml', qty: 100, wastage: 0 },
    { item: 'Lime', qty: 1, wastage: 0 },
  ]);
  await seedRecipe(await productIdByName('Chicken Wings (8 pc)'), null, [{ item: 'Chicken wings', qty: 400, wastage: 0 }]);
  await seedRecipe(paneerTikka.id, null, [{ item: 'Paneer', qty: 250, wastage: 0 }]);

  // "With soda" modifier draws 200 ml of soda
  await prisma.modifierOption.updateMany({
    where: { name: 'With soda', group: { tenantId } },
    data: { stockItemId: itemIdByName.get('Soda 200 ml')!, stockQty: '200' },
  });

  // PO-0317 sent to City Breweries Supply for the Cellar, so the GRN example can be replayed
  const poExists = await prisma.purchaseOrder.findFirst({ where: { tenantId, number: 'PO-0317' } });
  if (!poExists) {
    const now = new Date();
    await prisma.purchaseOrder.create({
      data: {
        tenantId,
        outletId,
        number: 'PO-0317',
        vendorId: vendorIdByName.get('City Breweries Supply')!,
        locationId: locationIdByName.get('Cellar')!,
        status: 'SENT',
        total: '82800.00',
        createdById: adminId,
        submittedAt: now,
        approvedById: adminId,
        approvedAt: now,
        sentAt: now,
        lines: {
          create: [
            { stockItemId: itemIdByName.get('Premium Lager 650 ml')!, qty: '10', rate: '3800.00', total: '38000.00', sortOrder: 0 },
            { stockItemId: itemIdByName.get('Wheat beer keg 30 L')!, qty: '4', rate: '7800.00', total: '31200.00', sortOrder: 1 },
            { stockItemId: itemIdByName.get('Stout 500 ml')!, qty: '4', rate: '3400.00', total: '13600.00', sortOrder: 2 },
          ],
        },
      },
    });
  }
  await prisma.documentCounter.upsert({
    where: { tenantId_key: { tenantId, key: 'PO' } },
    update: {},
    create: { tenantId, key: 'PO', value: 317 },
  });
}

/**
 * Guest ordering block, idempotent. Per tenant: the inactive `qr-guest` system user that guest
 * orders use as cashierId/createdById (it has no password, persona or outlet, so it can never log
 * in), a qrToken for any table without one, and the GuestConfig defaults (only when absent).
 */
async function seedGuestOrdering(userRoleId: string): Promise<void> {
  const tenants = await prisma.tenant.findMany({ select: { id: true, slug: true } });
  for (const t of tenants) {
    // usernames are unique across tenants, so other tenants get a suffix
    const username = t.slug === DEFAULT_TENANT_SLUG ? 'qr-guest' : `qr-guest-${t.slug}`;
    await prisma.user.upsert({
      where: { username },
      update: { isActive: false, passwordHash: null },
      create: {
        tenantId: t.id,
        username,
        displayName: 'QR guest',
        passwordHash: null,
        roleId: userRoleId,
        isActive: false,
      },
    });

    const tables = await prisma.diningTable.findMany({ where: { tenantId: t.id, qrToken: '' }, select: { id: true } });
    for (const tb of tables) {
      await prisma.diningTable.update({ where: { id: tb.id }, data: { qrToken: newQrToken() } });
    }

    const existing = await prisma.guestConfig.findUnique({ where: { tenantId: t.id } });
    if (!existing) {
      const config = {
        ...DEFAULT_GUEST_CONFIG,
        verification: {
          ...DEFAULT_GUEST_CONFIG.verification,
          staticOtpHash: await bcrypt.hash(DEFAULT_STATIC_OTP, 10),
        },
      };
      await prisma.guestConfig.create({ data: { tenantId: t.id, config } });
    }
  }
}

/**
 * Walk-in queue demo (docs/phase-5/PLAN.md 3, Q-A), idempotent: the outlet's QueueConfig (self-join
 * on) and the "Waiting area TV" device are created only when absent, and the four demo entries
 * W-001..W-004 are keyed by (outlet, business date, token) and never overwritten.
 */
async function seedQueueDemo(tenantId: string, outletId: string): Promise<void> {
  const existingConfig = await prisma.queueConfig.findUnique({ where: { outletId } });
  if (!existingConfig) {
    await prisma.queueConfig.create({
      data: { outletId, tenantId, config: { ...DEFAULT_QUEUE_CONFIG, selfJoin: true } },
    });
  }

  const tv = await prisma.device.findFirst({ where: { outletId, name: 'Waiting area TV', type: 'TV' } });
  if (!tv) {
    const deviceKey = randomBytes(32).toString('base64url');
    await prisma.device.create({
      data: { tenantId, outletId, name: 'Waiting area TV', type: 'TV', keyHash: hashToken(deviceKey) },
    });
    console.log(`Queue monitor TV device key (shown once): ${deviceKey}`);
  }

  const areas = await prisma.area.findMany({ where: { outletId }, select: { id: true, name: true } });
  const areaId = (name: string): string | null => areas.find((a) => a.name === name)?.id ?? null;
  const businessDate = toDateOnly(businessDateFor(new Date(), 'Asia/Kolkata', '05:00'));
  const now = Date.now();
  const demo = [
    { seq: 1, guestName: 'Priya Menon', phone: '+919876543210', partySize: 2, area: 'Rooftop', quoted: 10, waited: 22 },
    { seq: 2, guestName: 'Rahul Sharma', phone: '+919876543211', partySize: 4, area: 'Indoor', quoted: 15, waited: 15 },
    { seq: 3, guestName: 'Sana Khan', phone: '+919876543212', partySize: 6, area: null, quoted: 25, waited: 9 },
    { seq: 4, guestName: 'Vikram Rao', phone: '+919876543213', partySize: 3, area: null, quoted: 15, waited: 4 },
  ];
  for (const d of demo) {
    const token = queueToken(d.seq);
    const exists = await prisma.queueEntry.findUnique({
      where: { outletId_businessDate_token: { outletId, businessDate, token } },
      select: { id: true },
    });
    if (exists) continue;
    await prisma.queueEntry.create({
      data: {
        tenantId,
        outletId,
        businessDate,
        token,
        publicToken: randomBytes(24).toString('base64url'),
        guestName: d.guestName,
        phoneE164: d.phone,
        phoneHash: hashToken(d.phone),
        partySize: d.partySize,
        areaId: d.area ? areaId(d.area) : null,
        whatsappConsent: true,
        source: 'HOST',
        status: 'WAITING',
        quotedMinutes: d.quoted,
        createdAt: new Date(now - d.waited * 60_000),
      },
    });
  }
}

/**
 * CRM and reservations demo (docs/phase-6/PLAN.md 3, R-A), idempotent: configs are created only when absent
 * (online booking on for the demo outlet); each customer is keyed by (tenant, phoneHash) and created with its
 * ledger in one write, never touched again; each reservation is keyed by a deterministic publicToken per
 * business date. Ledger lines always sum to the customer's pointsBalance (checked below).
 */
async function seedCrmDemo(tenantId: string, outletId: string): Promise<void> {
  const tz = 'Asia/Kolkata';
  const asJson = (v: unknown) => v as unknown as Prisma.InputJsonValue;

  if (!(await prisma.crmConfig.findUnique({ where: { tenantId } }))) {
    await prisma.crmConfig.create({ data: { tenantId, config: asJson(DEFAULT_CRM_CONFIG) } });
  }
  if (!(await prisma.reservationConfig.findUnique({ where: { outletId } }))) {
    await prisma.reservationConfig.create({
      data: { outletId, tenantId, config: asJson({ ...DEFAULT_RESERVATION_CONFIG, onlineBooking: true }) },
    });
  }

  // The board's rooftop tables R7 to R9 seat 6 (only bumped while they still hold the 4-seat default).
  await prisma.diningTable.updateMany({
    where: { outletId, name: { in: ['R7', 'R8', 'R9'] }, seats: 4 },
    data: { seats: 6 },
  });

  const now = new Date();
  const lp = localParts(now, tz);
  const pad = (n: number) => String(n).padStart(2, '0');
  const todayIso = `${lp.year}-${pad(lp.month)}-${pad(lp.day)}`;
  const daysAgo = (n: number) => new Date(now.getTime() - n * 86_400_000);

  // Ledger lines per customer; the last EARN absorbs the remainder so the sum equals pointsBalance.
  type SeedLine = { type: 'EARN' | 'REDEEM' | 'ADJUST'; points: number; reason?: string };
  const customers: Array<{
    name: string; phone: string; email: string | null; birthday: string; tierKey: string; balance: number;
    visits: number; spend: string; lastVisitDaysAgo: number; notes: string | null; consent: boolean; lines: SeedLine[];
  }> = [
    {
      name: 'Vikram S', phone: '+919876500101', email: 'vikram.s@example.com', birthday: '1988-03-14', tierKey: 'GOLD',
      balance: 3120, visits: 31, spend: '186400.00', lastVisitDaysAgo: 2, notes: 'Prefers rooftop; single malt neat',
      consent: true, lines: [{ type: 'REDEEM', points: -400 }, { type: 'ADJUST', points: 100, reason: 'Welcome back goodwill' }],
    },
    {
      name: 'Anita P', phone: '+919876500120', email: null, birthday: '2000-11-22', tierKey: 'SILVER',
      balance: 1240, visits: 14, spend: '62300.00', lastVisitDaysAgo: 9, notes: null,
      consent: true, lines: [{ type: 'REDEEM', points: -200 }],
    },
    {
      name: 'Rahul S', phone: '+919876500102', email: null, birthday: '1992-08-05', tierKey: 'MEMBER',
      balance: 280, visits: 6, spend: '18200.00', lastVisitDaysAgo: 75, notes: null,
      consent: false, lines: [{ type: 'REDEEM', points: -40 }],
    },
    {
      name: 'Meera K', phone: '+919876500103', email: null, birthday: `1993-${pad(lp.month)}-${pad(lp.day)}`, tierKey: 'MEMBER',
      balance: 120, visits: 2, spend: '6400.00', lastVisitDaysAgo: 14, notes: 'Birthday this week',
      consent: true, lines: [],
    },
  ];
  for (const c of customers) {
    const phoneHash = createHash('sha256').update(c.phone).digest('hex');
    const exists = await prisma.customer.findUnique({
      where: { tenantId_phoneHash: { tenantId, phoneHash } },
      select: { id: true },
    });
    if (exists) continue;
    const others = c.lines.reduce((sum, l) => sum + l.points, 0);
    const earned = c.balance - others;
    const half = Math.floor(earned / 2);
    const ledger = [
      { type: 'EARN' as const, points: half, createdAt: daysAgo(c.lastVisitDaysAgo + 60), reason: null as string | null },
      { type: 'EARN' as const, points: earned - half, createdAt: daysAgo(c.lastVisitDaysAgo), reason: null },
      ...c.lines.map((l, i) => ({
        type: l.type as 'REDEEM' | 'ADJUST',
        points: l.points,
        createdAt: daysAgo(c.lastVisitDaysAgo + 30 - i),
        reason: (l as { reason?: string }).reason ?? null,
      })),
    ];
    if (ledger.reduce((sum, l) => sum + l.points, 0) !== c.balance) {
      throw new Error(`Seed ledger for ${c.name} does not sum to its balance`);
    }
    await prisma.customer.create({
      data: {
        tenantId,
        name: c.name,
        phoneE164: c.phone,
        phoneHash,
        email: c.email,
        birthday: toDateOnly(c.birthday),
        notes: c.notes,
        tierKey: c.tierKey,
        pointsBalance: c.balance,
        visits: c.visits,
        lifetimeSpend: new Prisma.Decimal(c.spend),
        lastVisitAt: daysAgo(c.lastVisitDaysAgo),
        consentWhatsapp: c.consent,
        consentUpdatedAt: now,
        source: 'STAFF',
        ledger: { create: ledger.map((l) => ({ tenantId, ...l })) },
      },
    });
  }

  // Arjun N books through the host: his profile is auto-created from the reservation (consent off).
  const arjunPhone = '+919876500130';
  const arjunHash = createHash('sha256').update(arjunPhone).digest('hex');
  const arjun =
    (await prisma.customer.findUnique({ where: { tenantId_phoneHash: { tenantId, phoneHash: arjunHash } } })) ??
    (await prisma.customer.create({
      data: { tenantId, name: 'Arjun N', phoneE164: arjunPhone, phoneHash: arjunHash, source: 'RESERVATION' },
    }));

  const tables = await prisma.diningTable.findMany({ where: { outletId }, select: { id: true, name: true, areaId: true } });
  const tableId = (name: string) => tables.find((t) => t.name === name)?.id ?? null;
  const rooftop = await prisma.area.findFirst({ where: { outletId, name: 'Rooftop' }, select: { id: true } });
  const at = (hhmm: string) => {
    const [h, m] = hhmm.split(':').map(Number);
    return zonedInstant(todayIso, h * 60 + m, tz);
  };
  const demo = [
    {
      n: 1, guestName: 'Kavya R', phone: '+919876500140', partySize: 12, start: '20:00', status: 'CONFIRMED' as const,
      source: 'PHONE' as const, occasion: 'Birthday', tableNames: ['R7', 'R8'], customerId: null as string | null,
      deposit: { status: 'REQUIRED' as const, amount: '3000.00', method: null as 'UPI' | null, reference: null as string | null },
    },
    {
      n: 2, guestName: 'Arjun N', phone: arjunPhone, partySize: 6, start: '21:30', status: 'CONFIRMED' as const,
      source: 'HOST' as const, occasion: null, tableNames: ['R9'], customerId: arjun.id,
      deposit: { status: 'PAID' as const, amount: '1500.00', method: 'UPI' as const, reference: 'UPI-DEMO-1500' },
    },
    {
      n: 3, guestName: 'Match night group', phone: '+919876500150', partySize: 8, start: '22:00', status: 'UNCONFIRMED' as const,
      source: 'ONLINE' as const, occasion: 'Match night', tableNames: [] as string[], customerId: null,
      deposit: { status: 'REQUIRED' as const, amount: '2000.00', method: null, reference: null },
    },
  ];
  for (const d of demo) {
    const publicToken = createHash('sha256').update(`demo-reservation|${outletId}|${todayIso}|${d.n}`).digest('base64url');
    if (await prisma.reservation.findUnique({ where: { publicToken }, select: { id: true } })) continue;
    const startAt = at(d.start);
    await prisma.reservation.create({
      data: {
        tenantId,
        outletId,
        customerId: d.customerId,
        publicToken,
        guestName: d.guestName,
        phoneE164: d.phone,
        phoneHash: createHash('sha256').update(d.phone).digest('hex'),
        whatsappConsent: true,
        partySize: d.partySize,
        startAt,
        endAt: new Date(startAt.getTime() + 120 * 60_000),
        areaId: rooftop?.id ?? null,
        occasion: d.occasion,
        status: d.status,
        source: d.source,
        depositStatus: d.deposit.status,
        depositAmount: new Prisma.Decimal(d.deposit.amount),
        depositMethod: d.deposit.method,
        depositReference: d.deposit.reference,
        confirmedAt: d.status === 'CONFIRMED' ? now : null,
        tables: {
          create: d.tableNames.flatMap((name) => {
            const id = tableId(name);
            return id ? [{ tableId: id }] : [];
          }),
        },
      },
    });
  }
}

/**
 * Accounting demo (docs/phase-7/PLAN.md 3, A-A), idempotent: the chart and config come from ensureChart (adds only
 * what is missing); Sunrise Traders is created with 15-day terms when absent (an existing vendor is left alone);
 * Hotel Grand and the three board expenses are created only when absent. The expenses post no journals here: the
 * ledger posts expenses when they are created through the API (A-B / A-C), so these demo rows are not in the books.
 */
async function seedAccountingDemo(tenantId: string, outletId: string, adminId: string): Promise<void> {
  // The plain client has no tenant extension; the repository only needs the Prisma delegates.
  await new AccountingSetupService(new AccountingConfigRepository(prisma as any)).ensureChart(tenantId);

  await prisma.vendor.upsert({
    where: { tenantId_name: { tenantId, name: 'Sunrise Traders' } },
    update: {},
    create: { tenantId, name: 'Sunrise Traders', paymentTermsDays: 15 },
  });

  // House-account customer (limit 50,000). Created once; later edits to the account are never overwritten.
  const hotelPhone = '+919876500160';
  const hotelHash = createHash('sha256').update(hotelPhone).digest('hex');
  const hotel = await prisma.customer.findUnique({
    where: { tenantId_phoneHash: { tenantId, phoneHash: hotelHash } },
    select: { id: true },
  });
  if (!hotel) {
    await prisma.customer.create({
      data: {
        tenantId,
        name: 'Hotel Grand (corporate)',
        phoneE164: hotelPhone,
        phoneHash: hotelHash,
        notes: 'Corporate house account; invoiced monthly',
        source: 'STAFF',
        houseAccountEnabled: true,
        creditLimit: new Prisma.Decimal('50000.00'),
        houseBalance: new Prisma.Decimal(0),
      },
    });
  }

  // The three rows of the board's "Expenses this week" list (Accounting.dc.html).
  const baseUrl = (process.env.PUBLIC_BASE_URL || 'http://localhost:3000').replace(/\/+$/, '');
  const expenses: { date: string; category: string; paidTo: string; amount: string; paidFrom: string; receiptUrl: string | null }[] = [
    { date: '2026-11-20', category: 'petty_cash', paidTo: 'Ice supplier', amount: '1800.00', paidFrom: 'CASH_DRAWER', receiptUrl: `${baseUrl}/uploads/receipts/demo-ice-supplier.jpg` },
    { date: '2026-11-19', category: 'repairs', paidTo: 'Beer line cleaning', amount: '4500.00', paidFrom: 'BANK', receiptUrl: `${baseUrl}/uploads/receipts/demo-beer-line-cleaning.jpg` },
    { date: '2026-11-18', category: 'utilities', paidTo: 'Electricity board', amount: '62400.00', paidFrom: 'BANK', receiptUrl: null },
  ];
  for (const e of expenses) {
    const date = toDateOnly(e.date);
    const exists = await prisma.expense.findFirst({
      where: { tenantId, outletId, date, category: e.category, paidTo: e.paidTo, deletedAt: null },
      select: { id: true },
    });
    if (exists) continue;
    await prisma.expense.create({
      data: {
        tenantId,
        outletId,
        date,
        category: e.category,
        paidTo: e.paidTo,
        amount: new Prisma.Decimal(e.amount),
        gstAmount: new Prisma.Decimal(0),
        paidFrom: e.paidFrom,
        receiptUrl: e.receiptUrl,
        createdById: adminId,
      },
    });
  }
}

/**
 * Staff & HR demo (docs/phase-8/PLAN.md 3, H-A), idempotent: every row is looked up (or upserted on its unique key)
 * first and existing rows are left alone, so admin edits survive a re-seed. The users (Meera, Arun, Priya, Daniel,
 * Ravi and the HR user Lena) come from DEMO_USERS in main().
 *
 * - HrConfig with the defaults (created once), four stations, the Evening and Late templates.
 * - A StaffProfile per user (Lena is a cashier so she is the cover for Ravi); hourly cost for the five board staff.
 * - A PUBLISHED roster for the current outlet-local week (Monday to Sunday) with the grid of Staff.dc.html.
 * - Leave balances for the leave year, two earlier approved days (Meera casual 2, Ravi sick 1: balances 6 and 5)
 *   and the board's three PENDING requests at the same offsets from the roster week: Ravi sick on the Friday,
 *   Meera casual on the Sunday of the next week (13 days on), Daniel earned Monday to Friday two weeks on.
 */
async function seedHrDemo(tenantId: string, outletId: string): Promise<void> {
  const outlet = await prisma.outlet.findUniqueOrThrow({ where: { id: outletId }, select: { timezone: true } });
  const tz = outlet.timezone;
  const today = businessDateFor(new Date(), tz, '00:00');
  const week = weekDates(mondayOf(today));
  const year = leaveYearOf(today, DEFAULT_HR_CONFIG.leaveYearStartMonth);

  await prisma.hrConfig.upsert({
    where: { outletId },
    update: {},
    create: { outletId, tenantId, config: DEFAULT_HR_CONFIG as unknown as Prisma.InputJsonValue },
  });

  const stationIds = new Map<string, string>();
  for (const name of ['Main bar', 'Rooftop bar', 'Kitchen', 'Floor']) {
    const st = await prisma.station.upsert({
      where: { outletId_name: { outletId, name } },
      update: {},
      create: { tenantId, outletId, name },
    });
    stationIds.set(name, st.id);
  }

  const templateIds = new Map<string, string>();
  const templates = [
    { name: 'Evening', startTime: '16:00', endTime: '00:00', breakMinutes: 30, color: 'accent' },
    { name: 'Late', startTime: '19:00', endTime: '02:00', breakMinutes: 30, color: 'info' },
  ];
  for (const t of templates) {
    const row = await prisma.shiftTemplate.upsert({
      where: { outletId_name: { outletId, name: t.name } },
      update: {},
      create: { tenantId, outletId, ...t },
    });
    templateIds.set(t.name, row.id);
  }

  // Board staff. `grid` is Monday to Sunday: E = Evening, L = Late, - = off.
  const staffDefs: {
    username: string;
    roleKey: string;
    designation: string;
    station: string;
    hourlyCost: string | null;
    consent: boolean;
    phone: string;
    joinedOn: string;
    grid: string;
  }[] = [
    { username: 'meera', roleKey: 'bartender', designation: 'Bartender', station: 'Main bar', hourlyCost: '220.00', consent: true, phone: '+919876500201', joinedOn: '2024-02-01', grid: '-EELLLE' },
    { username: 'arun', roleKey: 'captain', designation: 'Captain', station: 'Floor', hourlyCost: '260.00', consent: true, phone: '+919876500202', joinedOn: '2023-06-15', grid: 'EE-ELLE' },
    { username: 'priya', roleKey: 'manager', designation: 'Manager', station: 'Floor', hourlyCost: '300.00', consent: true, phone: '+919876500203', joinedOn: '2022-09-01', grid: 'E-EELL-' },
    { username: 'daniel', roleKey: 'chef', designation: 'Chef', station: 'Kitchen', hourlyCost: '250.00', consent: false, phone: '+919876500204', joinedOn: '2023-01-10', grid: 'EEE-EEE' },
    { username: 'ravi', roleKey: 'cashier', designation: 'Cashier', station: 'Floor', hourlyCost: '180.00', consent: true, phone: '+919876500205', joinedOn: '2024-08-05', grid: '-EEEEL-' },
    // Lena (HR): a cashier, not rostered, no hourly cost yet: the cover candidate for Ravi.
    { username: 'lena', roleKey: 'cashier', designation: 'HR & cashier', station: 'Floor', hourlyCost: null, consent: true, phone: '+919876500206', joinedOn: '2025-01-06', grid: '-------' },
  ];

  const staffIds = new Map<string, string>();
  for (const def of staffDefs) {
    const user = await prisma.user.findUnique({ where: { username: def.username }, select: { id: true, phone: true } });
    if (!user) throw new Error(`Demo user "${def.username}" was not seeded`);
    if (!user.phone) await prisma.user.update({ where: { id: user.id }, data: { phone: def.phone } });
    const profile = await prisma.staffProfile.upsert({
      where: { outletId_userId: { outletId, userId: user.id } },
      update: {},
      create: {
        tenantId,
        outletId,
        userId: user.id,
        roleKey: def.roleKey,
        designation: def.designation,
        defaultStationId: stationIds.get(def.station)!,
        hourlyCost: def.hourlyCost ? new Prisma.Decimal(def.hourlyCost) : null,
        maxWeeklyHours: 48,
        joinedOn: toDateOnly(def.joinedOn),
        whatsappConsent: def.consent,
      },
    });
    staffIds.set(def.username, profile.id);
  }

  // The published roster of the current week.
  const now = new Date();
  for (const def of staffDefs) {
    const staffId = staffIds.get(def.username)!;
    for (let i = 0; i < 7; i++) {
      const code = def.grid[i];
      if (code !== 'E' && code !== 'L') continue;
      const date = toDateOnly(week[i]);
      const exists = await prisma.shift.findFirst({
        where: { tenantId, outletId, staffId, date, status: { not: 'CANCELLED' } },
        select: { id: true },
      });
      if (exists) continue;
      const tpl = templates.find((t) => t.name === (code === 'E' ? 'Evening' : 'Late'))!;
      const { startAt, endAt } = shiftInstants(week[i], tpl.startTime, tpl.endTime, tz);
      const rooftop = def.username === 'meera' && i === 5; // Saturday on the rooftop bar
      await prisma.shift.create({
        data: {
          tenantId,
          outletId,
          staffId,
          date,
          startAt,
          endAt,
          templateId: templateIds.get(tpl.name)!,
          stationId: stationIds.get(rooftop ? 'Rooftop bar' : def.station)!,
          breakMinutes: tpl.breakMinutes,
          status: 'PUBLISHED',
          publishedAt: now,
        },
      });
    }
  }

  // Leave balances for the leave year, from the config entitlements.
  for (const def of staffDefs) {
    const staffId = staffIds.get(def.username)!;
    for (const lt of DEFAULT_HR_CONFIG.leaveTypes) {
      await prisma.leaveBalance.upsert({
        where: { staffId_typeKey_year: { staffId, typeKey: lt.key, year } },
        update: {},
        create: { tenantId, staffId, typeKey: lt.key, year, entitled: new Prisma.Decimal(lt.perYear) },
      });
    }
  }

  // Leave requests, created only when no request of that person, type and start date exists.
  const addDaysTo = (iso: string, n: number) => new Date(Date.UTC(+iso.slice(0, 4), +iso.slice(5, 7) - 1, +iso.slice(8, 10) + n)).toISOString().slice(0, 10);
  const leaves: { username: string; typeKey: string; from: string; to: string; days: string; status: 'APPROVED' | 'PENDING'; reason: string | null }[] = [
    // Earlier this leave year, so the balances read Meera casual 6 and Ravi sick 5.
    { username: 'meera', typeKey: 'casual', from: `${year}-03-09`, to: `${year}-03-10`, days: '2.0', status: 'APPROVED', reason: 'Family event' },
    { username: 'ravi', typeKey: 'sick', from: `${year}-08-14`, to: `${year}-08-14`, days: '1.0', status: 'APPROVED', reason: 'Fever' },
    // The board's three waiting requests.
    { username: 'ravi', typeKey: 'sick', from: week[4], to: week[4], days: '1.0', status: 'PENDING', reason: 'Not well' },
    { username: 'meera', typeKey: 'casual', from: addDaysTo(week[0], 13), to: addDaysTo(week[0], 13), days: '1.0', status: 'PENDING', reason: null },
    { username: 'daniel', typeKey: 'earned', from: addDaysTo(week[0], 21), to: addDaysTo(week[0], 25), days: '5.0', status: 'PENDING', reason: 'Family trip' },
  ];
  for (const l of leaves) {
    const staffId = staffIds.get(l.username)!;
    const fromDate = toDateOnly(l.from);
    const exists = await prisma.leaveRequest.findFirst({
      where: { tenantId, outletId, staffId, typeKey: l.typeKey, fromDate },
      select: { id: true },
    });
    if (exists) continue;
    await prisma.leaveRequest.create({
      data: {
        tenantId,
        outletId,
        staffId,
        typeKey: l.typeKey,
        fromDate,
        toDate: toDateOnly(l.to),
        days: new Prisma.Decimal(l.days),
        reason: l.reason,
        status: l.status,
        ...(l.status === 'APPROVED' ? { decidedAt: now } : {}),
      },
    });
  }
}

// ---------------------------------------------------------------------------
// Phase 9 multi-outlet demo (docs/phase-9/PLAN.md 3, M-A). Idempotent: every row is looked up or upserted on a
// unique key and left alone when it exists, so admin edits survive a re-seed.
// ---------------------------------------------------------------------------

const LIQUOR_CATEGORY_NAMES = ['Spirits', 'Beer & draught', 'Cocktails', 'Wine'];
const MO_TIMEZONE = 'Asia/Kolkata';

interface MoOutletDef {
  code: string;
  name: string;
  kind: OutletKind;
  ownership: OutletOwnership;
  invoicePrefix: string;
  orderPrefix: string;
  legalName?: string;
  gstin?: string;
  stateCode?: string;
  phone?: string;
  serviceChargePercent: string;
  locations: { name: string; kind: StockLocationKind; stations: string[]; isDefaultSales: boolean; sortOrder: number }[];
}

const MO_OUTLETS: MoOutletDef[] = [
  {
    code: 'ROOF', name: 'Rooftop bar', kind: OutletKind.OUTLET, ownership: OutletOwnership.COMPANY_OWNED,
    invoicePrefix: 'RTB', orderPrefix: 'R', serviceChargePercent: '5.00',
    locations: [
      { name: 'Main store', kind: StockLocationKind.STORE, stations: [], isDefaultSales: false, sortOrder: 0 },
      { name: 'Bar', kind: StockLocationKind.BAR, stations: ['BAR'], isDefaultSales: false, sortOrder: 1 },
      { name: 'Kitchen', kind: StockLocationKind.KITCHEN, stations: ['KITCHEN', 'TANDOOR', 'GRILL'], isDefaultSales: true, sortOrder: 2 },
    ],
  },
  {
    code: 'CK', name: 'Central kitchen Peelamedu', kind: OutletKind.CENTRAL_KITCHEN, ownership: OutletOwnership.COMPANY_OWNED,
    invoicePrefix: 'CKT', orderPrefix: 'K', serviceChargePercent: '0.00',
    locations: [
      { name: 'Central store', kind: StockLocationKind.STORE, stations: [], isDefaultSales: false, sortOrder: 0 },
      { name: 'Production kitchen', kind: StockLocationKind.KITCHEN, stations: ['KITCHEN'], isDefaultSales: true, sortOrder: 1 },
    ],
  },
  {
    code: 'POL', name: 'Pollachi', kind: OutletKind.OUTLET, ownership: OutletOwnership.FRANCHISE,
    invoicePrefix: 'POL', orderPrefix: 'P', serviceChargePercent: '5.00',
    legalName: 'Green Valley Hospitality LLP', gstin: '33AAAAA0000A1Z5', stateCode: '33',
    locations: [
      { name: 'Main store', kind: StockLocationKind.STORE, stations: [], isDefaultSales: false, sortOrder: 0 },
      { name: 'Kitchen', kind: StockLocationKind.KITCHEN, stations: ['KITCHEN', 'TANDOOR', 'GRILL', 'BAR'], isDefaultSales: true, sortOrder: 1 },
    ],
  },
];

interface MoStockDef {
  name: string;
  category: string;
  unit: StockUnit;
  packSize: number;
  packName: string;
  purchaseUnitName: string;
  purchaseUnitQty: number;
  avgCost: string; // INR per base unit
  supplyGstPercent?: string;
}

// Raw inputs of the production recipes and the two prepared items the outlets request. Base units: g and pc, so
// "6 kg" of gravy base is 6000 g. Gravy base costs INR 180/kg (0.18 per g) and a patty INR 45, the exit test numbers.
const MO_STOCK: MoStockDef[] = [
  { name: 'Onion', category: 'Produce', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '0.050000' },
  { name: 'Tomato', category: 'Produce', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '0.060000' },
  { name: 'Curry masala', category: 'Dry goods', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '1.320000' },
  { name: 'Minced chicken', category: 'Produce', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '0.280000' },
  { name: 'Bread crumbs', category: 'Dry goods', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '0.100000' },
  { name: 'Burger spice mix', category: 'Dry goods', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '1.000000' },
  { name: 'Gravy base', category: 'Prepared', unit: StockUnit.G, packSize: 1000, packName: 'kg', purchaseUnitName: 'Kg', purchaseUnitQty: 1000, avgCost: '0.180000', supplyGstPercent: '5.00' },
  { name: 'Burger patty', category: 'Prepared', unit: StockUnit.PC, packSize: 1, packName: 'pc', purchaseUnitName: 'Pack of 10', purchaseUnitQty: 10, avgCost: '45.000000', supplyGstPercent: '5.00' },
];

// Opening stock and par per outlet code and location, base units. ROOF is below par on both items (the HO alert
// and "Suggest from par" give 6 kg and 40 pc); POL has none, so it asks for 20 kg gravy base.
const MO_LEVELS: { outlet: string; location: string; item: string; onHand: number; par: number }[] = [
  { outlet: 'CK', location: 'Central store', item: 'Gravy base', onHand: 18000, par: 0 },
  { outlet: 'CK', location: 'Central store', item: 'Burger patty', onHand: 100, par: 0 },
  { outlet: 'CK', location: 'Production kitchen', item: 'Onion', onHand: 30000, par: 0 },
  { outlet: 'CK', location: 'Production kitchen', item: 'Tomato', onHand: 15000, par: 0 },
  { outlet: 'CK', location: 'Production kitchen', item: 'Curry masala', onHand: 5000, par: 0 },
  { outlet: 'CK', location: 'Production kitchen', item: 'Minced chicken', onHand: 20000, par: 0 },
  { outlet: 'CK', location: 'Production kitchen', item: 'Bread crumbs', onHand: 5000, par: 0 },
  { outlet: 'CK', location: 'Production kitchen', item: 'Burger spice mix', onHand: 2000, par: 0 },
  { outlet: 'ROOF', location: 'Kitchen', item: 'Gravy base', onHand: 2000, par: 8000 },
  { outlet: 'ROOF', location: 'Kitchen', item: 'Burger patty', onHand: 10, par: 50 },
  { outlet: 'POL', location: 'Kitchen', item: 'Gravy base', onHand: 0, par: 20000 },
  { outlet: 'POL', location: 'Kitchen', item: 'Burger patty', onHand: 0, par: 40 },
];

// Output per batch (PLAN: 10 kg gravy base, 40 patties) and inputs per batch. Gravy: 300 + 180 + 1,320 = INR 1,800
// per 10 kg = 180/kg. Patty: 1,400 + 100 + 300 = INR 1,800 per 40 = 45 each.
const MO_RECIPES: { output: string; outputQty: number; lines: { item: string; qty: number }[] }[] = [
  { output: 'Gravy base', outputQty: 10000, lines: [{ item: 'Onion', qty: 6000 }, { item: 'Tomato', qty: 3000 }, { item: 'Curry masala', qty: 1000 }] },
  { output: 'Burger patty', outputQty: 40, lines: [{ item: 'Minced chicken', qty: 5000 }, { item: 'Bread crumbs', qty: 1000 }, { item: 'Burger spice mix', qty: 300 }] },
];

async function seedMultiOutlet(
  tenantId: string,
  mainOutletId: string,
  adminId: string,
  personaIds: Map<string, string>,
  userRoleId: string,
): Promise<void> {
  // Tenant settings
  await prisma.multiOutletConfig.upsert({
    where: { tenantId },
    update: {},
    create: {
      tenantId,
      franchisorStateCode: MULTI_OUTLET_DEFAULTS.franchisorStateCode,
      royaltyGstPercent: MULTI_OUTLET_DEFAULTS.royaltyGstPercent,
      defaultSupplyGstPercent: MULTI_OUTLET_DEFAULTS.defaultSupplyGstPercent,
      allowLiquorInterOutlet: MULTI_OUTLET_DEFAULTS.allowLiquorInterOutlet,
    },
  });

  // Outlets, settings and stock locations
  const outletIds = new Map<string, string>([[MAIN_OUTLET_CODE, mainOutletId]]);
  const locationIds = new Map<string, string>(); // "CODE|Location name"
  for (const def of MO_OUTLETS) {
    const outlet = await prisma.outlet.upsert({
      where: { tenantId_code: { tenantId, code: def.code } },
      update: {},
      create: {
        tenantId,
        code: def.code,
        name: def.name,
        timezone: MO_TIMEZONE,
        kind: def.kind,
        ownership: def.ownership,
        legalName: def.legalName ?? null,
        gstin: def.gstin ?? null,
        stateCode: def.stateCode ?? null,
        phone: def.phone ?? null,
      },
    });
    outletIds.set(def.code, outlet.id);
    await prisma.outletSettings.upsert({
      where: { outletId: outlet.id },
      update: {},
      create: {
        outletId: outlet.id,
        serviceChargePercent: def.serviceChargePercent,
        serviceChargeTypes: [OrderType.DINE_IN],
        roundingMode: RoundingMode.NEAREST_1,
        orderPrefix: def.orderPrefix,
        invoicePrefix: def.invoicePrefix,
        countryCode: 'IN',
      },
    });
    for (const loc of def.locations) {
      const row = await prisma.stockLocation.upsert({
        where: { outletId_name: { outletId: outlet.id, name: loc.name } },
        update: {},
        create: { tenantId, outletId: outlet.id, name: loc.name, kind: loc.kind, stations: loc.stations, isDefaultSales: loc.isDefaultSales, sortOrder: loc.sortOrder },
      });
      locationIds.set(`${def.code}|${loc.name}`, row.id);
    }
  }
  const outletId = (code: string) => {
    const id = outletIds.get(code);
    if (!id) throw new Error(`Outlet ${code} was not seeded`);
    return id;
  };
  const locationId = (code: string, name: string) => {
    const id = locationIds.get(`${code}|${name}`);
    if (!id) throw new Error(`Location ${code}/${name} was not seeded`);
    return id;
  };

  // Franchise agreement of Pollachi: royalty 6 %, marketing fee 2 %, supply markup 10 %, from 1 Nov 2026
  await prisma.franchiseAgreement.upsert({
    where: { outletId: outletId('POL') },
    update: {},
    create: {
      tenantId,
      outletId: outletId('POL'),
      franchiseeName: 'Green Valley Hospitality LLP',
      contactName: 'Gopal',
      phone: '+91 98765 43210',
      email: 'gopal@example.com',
      startDate: new Date('2026-11-01T00:00:00.000Z'),
      royaltyPercent: '6.00',
      marketingFeePercent: '2.00',
      supplyMarkupPercent: '10.00',
    },
  });

  // Stock items, levels (with par) and opening movements
  const itemIds = new Map<string, string>();
  for (const def of MO_STOCK) {
    const item = await prisma.stockItem.upsert({
      where: { tenantId_name: { tenantId, name: def.name } },
      update: {},
      create: {
        tenantId,
        name: def.name,
        categoryName: def.category,
        baseUnit: def.unit,
        packSize: def.packSize,
        packName: def.packName,
        purchaseUnitName: def.purchaseUnitName,
        purchaseUnitQty: def.purchaseUnitQty,
        avgCost: def.avgCost,
        supplyGstPercent: def.supplyGstPercent ?? null,
      },
    });
    itemIds.set(def.name, item.id);
  }
  const businessDay = toDateOnly(businessDateFor(new Date(), MO_TIMEZONE, '05:00'));
  for (const lv of MO_LEVELS) {
    const itemId = itemIds.get(lv.item)!;
    const locId = locationId(lv.outlet, lv.location);
    await prisma.stockLevel.upsert({
      where: { locationId_stockItemId: { locationId: locId, stockItemId: itemId } },
      update: {},
      create: { locationId: locId, stockItemId: itemId, onHand: lv.onHand, parLevel: lv.par },
    });
    if (lv.onHand > 0) {
      const written = await prisma.stockMovement.count({ where: { tenantId, stockItemId: itemId, locationId: locId, type: 'OPENING' } });
      if (written === 0) {
        await prisma.stockMovement.create({
          data: {
            tenantId,
            outletId: outletId(lv.outlet),
            locationId: locId,
            stockItemId: itemId,
            type: 'OPENING',
            qty: lv.onHand,
            unitCost: MO_STOCK.find((d) => d.name === lv.item)!.avgCost,
            businessDate: businessDay,
            note: 'Opening stock (seed)',
          },
        });
      }
    }
  }

  // Production recipes of the central kitchen
  for (const r of MO_RECIPES) {
    const outputStockItemId = itemIds.get(r.output)!;
    const recipe = await prisma.productionRecipe.upsert({
      where: { tenantId_outputStockItemId: { tenantId, outputStockItemId } },
      update: {},
      create: { tenantId, outputStockItemId, outputQty: r.outputQty },
    });
    const have = await prisma.productionRecipeLine.count({ where: { recipeId: recipe.id } });
    if (have === 0) {
      await prisma.productionRecipeLine.createMany({
        data: r.lines.map((l) => ({ recipeId: recipe.id, stockItemId: itemIds.get(l.item)!, qty: l.qty })),
      });
    }
  }

  // Rooftop: cocktails +10 % rounded to INR 5. Pollachi does not list liquor (spirits, beer, cocktails, wine).
  const cocktails = await prisma.product.findMany({ where: { tenantId, deletedAt: null, category: { name: 'Cocktails' } } });
  for (const p of cocktails) {
    await prisma.productOutlet.upsert({
      where: { productId_outletId: { productId: p.id, outletId: outletId('ROOF') } },
      update: {},
      create: {
        productId: p.id,
        outletId: outletId('ROOF'),
        tenantId,
        price: adjustPrice(new Prisma.Decimal(p.price), new Prisma.Decimal(10), 'NEAREST_5').toFixed(2),
      },
    });
  }
  const liquorProducts = await prisma.product.findMany({
    where: { tenantId, deletedAt: null, category: { name: { in: LIQUOR_CATEGORY_NAMES } } },
    select: { id: true },
  });
  for (const p of liquorProducts) {
    await prisma.productOutlet.upsert({
      where: { productId_outletId: { productId: p.id, outletId: outletId('POL') } },
      update: {},
      create: { productId: p.id, outletId: outletId('POL'), tenantId, listed: false },
    });
  }
  const liquorCombos = await prisma.combo.findMany({
    where: { tenantId, items: { some: { productId: { in: liquorProducts.map((p) => p.id) } } } },
    select: { id: true },
  });
  for (const c of liquorCombos) {
    await prisma.comboOutlet.upsert({
      where: { comboId_outletId: { comboId: c.id, outletId: outletId('POL') } },
      update: {},
      create: { comboId: c.id, outletId: outletId('POL'), tenantId, listed: false },
    });
  }

  // Users. Access rows are only created when missing.
  const grant = async (userId: string, code: string, persona: string, isDefault: boolean) => {
    await prisma.userOutlet.upsert({
      where: { userId_outletId: { userId, outletId: outletId(code) } },
      update: {},
      create: { userId, outletId: outletId(code), personaId: requireId(personaIds, persona), isDefault },
    });
  };
  const demoUser = async (username: string, displayName: string, password: string, pin: string) => {
    const user = await prisma.user.upsert({
      where: { username },
      update: {},
      create: {
        tenantId,
        username,
        email: `${username}@example.com`,
        displayName,
        passwordHash: await bcrypt.hash(password, 10),
        roleId: userRoleId,
        isActive: true,
      },
    });
    await prisma.staffPin.upsert({
      where: { userId: user.id },
      update: {},
      create: { userId: user.id, pinHash: await bcrypt.hash(pin, 10) },
    });
    return user;
  };
  // admin at every outlet
  for (const code of ['ROOF', 'CK', 'POL']) await grant(adminId, code, 'admin', false);
  // priya (manager at MAIN) also manages Rooftop; storekeeper1 is the Rooftop storekeeper of the indent demo
  const priya = await prisma.user.findUnique({ where: { username: 'priya' } });
  if (priya) await grant(priya.id, 'ROOF', 'manager', false);
  const storekeeper = await prisma.user.findUnique({ where: { username: 'storekeeper1' } });
  if (storekeeper) await grant(storekeeper.id, 'ROOF', 'storekeeper', false);
  const karthik = await demoUser('karthik', 'Karthik', 'Store@123', '7813');
  await grant(karthik.id, 'CK', 'storekeeper', true);
  const selvi = await demoUser('selvi', 'Selvi', 'Chef@123', '7824');
  await grant(selvi.id, 'CK', 'chef', true);
  const gopal = await demoUser('gopal', 'Gopal', 'Franchise@123', '7835');
  await grant(gopal.id, 'POL', 'admin', true);

  // One SUBMITTED indent Rooftop -> central kitchen: 6 kg gravy base and 40 patties (what "Suggest from par" adds)
  const indentNumber = 'IND-0001';
  const hasIndent = await prisma.indent.findFirst({ where: { tenantId, number: indentNumber } });
  if (!hasIndent) {
    const now = new Date();
    await prisma.indent.create({
      data: {
        tenantId,
        number: indentNumber,
        fromOutletId: outletId('CK'),
        toOutletId: outletId('ROOF'),
        toLocationId: locationId('ROOF', 'Kitchen'),
        status: 'SUBMITTED',
        neededBy: new Date(businessDay.getTime() + 86_400_000),
        note: 'Weekend rush (seed)',
        createdById: storekeeper?.id ?? adminId,
        submittedAt: now,
        lines: {
          create: [
            { stockItemId: itemIds.get('Gravy base')!, qtyRequested: 6000 },
            { stockItemId: itemIds.get('Burger patty')!, qtyRequested: 40 },
          ],
        },
      },
    });
  }
  await prisma.documentCounter.upsert({
    where: { tenantId_key: { tenantId, key: 'IND' } },
    update: {},
    create: { tenantId, key: 'IND', value: 1 },
  });
}

// ---------------------------------------------------------------------------
// Phase 10 online channels demo (docs/phase-10/PLAN.md 3, N-A). Idempotent: channels are upserted on
// (outletId, kind) and left alone when they exist; products only get what they lack (admin edits survive).
// ---------------------------------------------------------------------------

// Food items that go online: foodType, and whether the demo has a photo (Brownie deliberately has none, so the
// channel menu shows a "missing image" problem in the exit test).
const ONLINE_FOOD_DEFS: { name: string; foodType: 'VEG' | 'NON_VEG' | 'EGG'; image: string | null }[] = [
  { name: 'Chicken Biryani', foodType: 'NON_VEG', image: '/demo-images/chicken-biryani.jpg' },
  { name: 'Paneer Butter Masala', foodType: 'VEG', image: '/demo-images/paneer-butter-masala.jpg' },
  { name: 'Chicken Wings (8 pc)', foodType: 'NON_VEG', image: '/demo-images/chicken-wings.jpg' },
  { name: 'Masala Peanuts', foodType: 'VEG', image: '/demo-images/masala-peanuts.jpg' },
  { name: 'Chocolate Brownie', foodType: 'EGG', image: null },
  { name: 'Paneer Tikka', foodType: 'VEG', image: '/demo-images/paneer-tikka.jpg' },
];

async function seedOnlineChannels(tenantId: string, outletId: string): Promise<void> {
  const outlet = await prisma.outlet.findUnique({ where: { id: outletId }, select: { code: true } });
  const everyDay = [0, 1, 2, 3, 4, 5, 6].map((day) => ({ day, open: '11:00', close: '23:30' }));

  const defs: { kind: 'SWIGGY' | 'ZOMATO' | 'OWN'; data: Omit<Prisma.OnlineChannelUncheckedCreateInput, 'tenantId' | 'outletId' | 'kind'> }[] = [
    {
      kind: 'SWIGGY',
      data: {
        provider: 'MOCK', enabled: true, storeRefId: outlet?.code ?? MAIN_OUTLET_CODE,
        autoAccept: false, acceptWithinSec: 180, prepMinutes: 20,
        priceMarkupPercent: '10.00', priceRounding: 'NEAREST_5',
      },
    },
    {
      kind: 'ZOMATO',
      data: {
        provider: 'MOCK', enabled: true, storeRefId: outlet?.code ?? MAIN_OUTLET_CODE,
        autoAccept: false, acceptWithinSec: 180, prepMinutes: 20,
        priceMarkupPercent: '0.00', priceRounding: 'NONE',
      },
    },
    {
      kind: 'OWN',
      data: {
        provider: 'NONE', enabled: true, prepMinutes: 20, deliveryMinutes: 30,
        pickupEnabled: true, deliveryEnabled: true, deliveryPincodes: ['641002', '641004'],
        deliveryFee: '40.00', freeDeliveryAbove: '1000.00', minOrder: '200.00', packagingCharge: '20.00',
        scheduleDays: 0, hours: everyDay,
      },
    },
  ];
  for (const d of defs) {
    await prisma.onlineChannel.upsert({
      where: { outletId_kind: { outletId, kind: d.kind } },
      update: {},
      create: { ...d.data, tenantId, outletId, kind: d.kind },
    });
  }

  // Food items: food type, a photo (not for the brownie) and the DELIVERY channel flag.
  for (const def of ONLINE_FOOD_DEFS) {
    const product = await prisma.product.findFirst({ where: { tenantId, name: def.name, deletedAt: null } });
    if (!product) continue;
    const data: Prisma.ProductUpdateInput = {};
    if (!product.foodType) data.foodType = def.foodType;
    if (def.image && !product.imageUrl) data.imageUrl = def.image;
    if (!product.channels.includes('DELIVERY')) data.channels = [...product.channels, 'DELIVERY'];
    if (Object.keys(data).length > 0) await prisma.product.update({ where: { id: product.id }, data });
  }
}

// ---------------------------------------------------------------------------
// Phase 11 (docs/phase-11/PLAN.md 3, S-A): SaaS catalog, plans, platform users, demo tenants, flags, diagnostics.
// Idempotent: upserts with `update: {}` (platform edits survive a re-seed) or "create when missing".
// ---------------------------------------------------------------------------

/** The platform's own GST state code (Tamil Nadu); SaaS invoices split CGST/SGST for tenants in the same state. */
const PLATFORM_STATE_CODE = '33';
const DAY_MS = 86_400_000;

async function seedSaasCatalog(): Promise<Map<string, string>> {
  for (const f of FEATURE_CATALOG) {
    await prisma.feature.upsert({
      where: { key: f.key },
      update: {},
      create: {
        key: f.key, name: f.name, module: f.module, description: f.description, dependsOn: f.dependsOn,
        core: f.core, status: f.status, sortOrder: f.sortOrder,
      },
    });
  }

  const planIdByKey = new Map<string, string>();
  for (const p of DEFAULT_PLANS) {
    const plan = await prisma.plan.upsert({
      where: { key_version: { key: p.key, version: p.version } },
      update: {},
      create: {
        key: p.key, version: p.version, name: p.name, priceMonthly: p.priceMonthly, priceYearly: p.priceYearly,
        isPublic: true, publishedAt: new Date(),
      },
    });
    planIdByKey.set(p.key, plan.id);
    for (const f of p.features) {
      await prisma.planFeature.upsert({
        where: { planId_featureKey: { planId: plan.id, featureKey: f.key } },
        update: {},
        create: { planId: plan.id, featureKey: f.key, mode: f.mode },
      });
    }
    for (const key of LIMIT_KEYS) {
      await prisma.planLimit.upsert({
        where: { planId_key: { planId: plan.id, key } },
        update: {},
        create: { planId: plan.id, key, value: p.limits[key] },
      });
    }
  }

  for (const a of DEFAULT_ADDONS) {
    await prisma.addon.upsert({
      where: { key: a.key },
      update: {},
      create: {
        key: a.key, name: a.name, featureKeys: a.featureKeys,
        limitDeltas: a.limitDeltas ? (a.limitDeltas as Prisma.InputJsonValue) : undefined,
        priceMonthly: a.priceMonthly, priceYearly: a.priceYearly, stackable: a.stackable, isActive: true,
      },
    });
  }
  return planIdByKey;
}

/**
 * Platform console users come from the environment, never from this file (see
 * prisma/platform-accounts.ts). Outside production, when no PLATFORM_ADMIN_* is
 * set, a Super Admin with a random password is created and the password is
 * printed once so a developer can sign in.
 */
async function seedPlatformUsers(): Promise<string | null> {
  const accounts = platformAccountsFromEnv(process.env);
  let devNote: string | null = null;
  if (!accounts.some((a) => a.role === 'SUPER_ADMIN') && process.env.NODE_ENV !== 'production') {
    const email = 'superadmin@platform.local';
    const exists = await prisma.platformUser.findUnique({ where: { email } });
    if (!exists) {
      const password = randomPassword();
      accounts.push({ email, password, role: 'SUPER_ADMIN', name: 'Super Admin' });
      devNote = `platform ${email} / ${password} (random, local only; TOTP enrols at first sign-in)`;
    }
  }
  await ensurePlatformAccounts(prisma, accounts);
  return devNote;
}

interface SeedTenantDef {
  slug: string;
  name: string;
  outletCode: string;
  outletName: string;
  city: string;
  stateCode: string;
  adminUsername: string;
  adminEmail: string;
  adminPassword: string;
  adminDisplayName: string;
}

/** A tenant with one outlet, the default personas and an admin login, like the default tenant (no menu, no orders). */
async function seedTenantBase(def: SeedTenantDef, adminRoleId: string): Promise<{ tenantId: string; outletId: string }> {
  const tenant = await prisma.tenant.upsert({
    where: { slug: def.slug },
    update: {},
    create: { name: def.name, slug: def.slug },
  });
  const tenantId = tenant.id;
  const outlet = await prisma.outlet.upsert({
    where: { tenantId_code: { tenantId, code: def.outletCode } },
    update: {},
    create: { tenantId, name: def.outletName, code: def.outletCode, stateCode: def.stateCode },
  });

  const personaIds = new Map<string, string>();
  for (const persona of DEFAULT_PERSONAS) {
    const row = await prisma.persona.upsert({
      where: { tenantId_key: { tenantId, key: persona.key } },
      update: {},
      create: {
        tenantId, key: persona.key, name: persona.name, homeRoute: persona.homeRoute,
        loginMethod: persona.loginMethod, isSystem: persona.isSystem,
      },
    });
    personaIds.set(persona.key, row.id);
    for (const p of PERMISSION_CATALOG) {
      const grant = persona.matrix[p.key];
      if (!grant) continue;
      await prisma.personaPermission.upsert({
        where: { personaId_permissionKey: { personaId: row.id, permissionKey: p.key } },
        update: {},
        create: {
          personaId: row.id, permissionKey: p.key, level: grant.level,
          limitValue: grant.limit !== undefined ? new Prisma.Decimal(grant.limit) : null,
        },
      });
    }
  }

  const admin = await prisma.user.upsert({
    where: { username: def.adminUsername },
    update: {},
    create: {
      tenantId, username: def.adminUsername, email: def.adminEmail, displayName: def.adminDisplayName,
      passwordHash: await bcrypt.hash(def.adminPassword, 10), roleId: adminRoleId, isActive: true,
    },
  });
  await prisma.userOutlet.upsert({
    where: { userId_outletId: { userId: admin.id, outletId: outlet.id } },
    update: {},
    create: { userId: admin.id, outletId: outlet.id, personaId: requireId(personaIds, 'admin'), isDefault: true },
  });

  await prisma.tenantProfile.upsert({
    where: { tenantId },
    update: {},
    create: { tenantId, city: def.city, stateCode: def.stateCode },
  });
  await prisma.diagnosticsConsent.upsert({ where: { tenantId }, update: {}, create: { tenantId, level: 'ERRORS_ONLY' } });
  return { tenantId, outletId: outlet.id };
}

async function seedSubscription(
  tenantId: string,
  planId: string,
  status: 'TRIAL' | 'ACTIVE' | 'PAST_DUE',
  opts: { periodStart: string; trialEndsAt?: Date; customPrice?: string; statusChangedAt?: Date },
): Promise<void> {
  const period = periodFor('MONTHLY', opts.periodStart);
  await prisma.subscription.upsert({
    where: { tenantId },
    update: {},
    create: {
      tenantId, planId, cycle: 'MONTHLY', status,
      trialEndsAt: opts.trialEndsAt ?? null,
      currentPeriodStart: toDateOnly(period.start),
      currentPeriodEnd: toDateOnly(opts.trialEndsAt ? opts.trialEndsAt.toISOString().slice(0, 10) : period.end),
      customPrice: opts.customPrice ?? null,
      statusChangedAt: opts.statusChangedAt ?? new Date(),
    },
  });
}

/** Set by seedSaas; printed in the final summary. */
let platformLoginNote: string | null = null;

async function seedSaas(tenantId: string, outletId: string, adminRoleId: string): Promise<void> {
  const planId = await seedSaasCatalog();
  platformLoginNote = await seedPlatformUsers();
  const today = businessDateFor(new Date(), 'Asia/Kolkata', '00:00');
  const monthStart = `${today.slice(0, 8)}01`;
  const plan = (key: string): string => {
    const id = planId.get(key);
    if (!id) throw new Error(`Plan "${key}" was not seeded`);
    return id;
  };

  // Release flags: qr_ordering.v2 at Beta (Hop House is the beta tenant), printing.retry_v2 for everyone.
  await prisma.featureFlag.upsert({
    where: { key: 'qr_ordering.v2' },
    update: {},
    create: { key: 'qr_ordering.v2', description: 'New QR ordering flow', stage: 'BETA', previousStage: 'INTERNAL', errorThresholdPct: '2.00', normalErrorPct: '0.40' },
  });
  await prisma.featureFlag.upsert({
    where: { key: 'printing.retry_v2' },
    update: {},
    create: { key: 'printing.retry_v2', description: 'Smarter print retries', stage: 'ALL', previousStage: 'BETA', errorThresholdPct: '2.00', normalErrorPct: '0.30' },
  });

  // Demo tenant: Enterprise at price 0 (D-3), consent STANDARD (only moved up from the untouched default).
  await seedSubscription(tenantId, plan('enterprise'), 'ACTIVE', { periodStart: monthStart, customPrice: '0.00' });
  await prisma.tenantProfile.upsert({
    where: { tenantId },
    update: {},
    create: { tenantId, city: 'Coimbatore', stateCode: '33' },
  });
  const consent = await prisma.diagnosticsConsent.findUnique({ where: { tenantId } });
  if (!consent) {
    await prisma.diagnosticsConsent.create({ data: { tenantId, level: 'STANDARD' } });
  } else if (consent.level === 'ERRORS_ONLY' && consent.updatedById === null) {
    await prisma.diagnosticsConsent.update({ where: { tenantId }, data: { level: 'STANDARD' } });
  }

  // Hop House: Pune, Growth, trial with 9 days left; the beta tenant of qr_ordering.v2.
  const hop = await seedTenantBase(
    {
      slug: 'hop-house', name: 'Hop House', outletCode: 'HOP', outletName: 'Hop House', city: 'Pune', stateCode: '27',
      adminUsername: 'hop', adminEmail: 'hop@demo', adminPassword: 'Hop@12345', adminDisplayName: 'Hop House admin',
    },
    adminRoleId,
  );
  await seedSubscription(hop.tenantId, plan('growth'), 'TRIAL', {
    periodStart: today,
    trialEndsAt: new Date(Date.now() + 9 * DAY_MS),
  });
  await prisma.betaTenant.upsert({ where: { tenantId: hop.tenantId }, update: {}, create: { tenantId: hop.tenantId } });

  // Three more tenants for the platform console, minimal data (one outlet, one admin, no orders).
  const pro = await seedTenantBase(
    {
      slug: 'tap-room', name: 'The Tap Room', outletCode: 'TAP', outletName: 'Tap Room', city: 'Bengaluru', stateCode: '29',
      adminUsername: 'taproom', adminEmail: 'taproom@demo', adminPassword: 'Demo@12345', adminDisplayName: 'Tap Room admin',
    },
    adminRoleId,
  );
  await seedSubscription(pro.tenantId, plan('pro'), 'ACTIVE', { periodStart: monthStart });

  const late = await seedTenantBase(
    {
      slug: 'dosa-corner', name: 'Dosa Corner', outletCode: 'DOSA', outletName: 'Dosa Corner', city: 'Chennai', stateCode: '33',
      adminUsername: 'dosacorner', adminEmail: 'dosacorner@demo', adminPassword: 'Demo@12345', adminDisplayName: 'Dosa Corner admin',
    },
    adminRoleId,
  );
  await seedSubscription(late.tenantId, plan('growth'), 'PAST_DUE', {
    periodStart: monthStart,
    statusChangedAt: new Date(Date.now() - 2 * DAY_MS),
  });
  // An ISSUED invoice that fell due 3 days ago. The number is not numeric on purpose: it must not take a number from
  // the real SAAS/<FY>/NNNN sequence (the exit test expects the first real invoice to be 0001).
  const lines = invoiceLines({ name: 'Growth', price: '2999.00' }, [], null, 'MONTHLY');
  const subtotal = invoiceSubtotal(lines);
  const tax = saasTax(subtotal, PLATFORM_STATE_CODE, '33');
  const prevMonthStart = new Date(`${monthStart}T00:00:00.000Z`);
  prevMonthStart.setUTCMonth(prevMonthStart.getUTCMonth() - 1);
  const prevPeriod = periodFor('MONTHLY', prevMonthStart.toISOString().slice(0, 10));
  await prisma.saasInvoice.upsert({
    where: { number: `SAAS/${financialYear(new Date())}/DEMO-PAST-DUE` },
    update: {},
    create: {
      tenantId: late.tenantId,
      number: `SAAS/${financialYear(new Date())}/DEMO-PAST-DUE`,
      periodStart: toDateOnly(prevPeriod.start),
      periodEnd: toDateOnly(prevPeriod.end),
      lines: lines.map((l) => ({ kind: l.kind, description: l.description, amount: l.amount.toFixed(2) })),
      subtotal, cgst: tax.cgst, sgst: tax.sgst, igst: tax.igst, total: tax.total,
      status: 'ISSUED',
      issuedAt: new Date(Date.now() - 10 * DAY_MS),
      dueAt: new Date(Date.now() - 3 * DAY_MS),
      tenantStateCode: '33',
    },
  });

  const ent = await seedTenantBase(
    {
      slug: 'skyline-hospitality', name: 'Skyline Hospitality', outletCode: 'SKY', outletName: 'Skyline Rooftop', city: 'Mumbai', stateCode: '27',
      adminUsername: 'skyline', adminEmail: 'skyline@demo', adminPassword: 'Demo@12345', adminDisplayName: 'Skyline admin',
    },
    adminRoleId,
  );
  await seedSubscription(ent.tenantId, plan('enterprise'), 'ACTIVE', { periodStart: monthStart });

  await seedDiagnosticsDemo(tenantId, outletId);
}

/** A few masked diagnostic events and one round of automatic checks for the demo tenant (once). */
async function seedDiagnosticsDemo(tenantId: string, outletId: string): Promise<void> {
  const ago = (minutes: number): Date => new Date(Date.now() - minutes * 60_000);

  let kds = await prisma.device.findFirst({ where: { outletId, name: 'Kitchen display 1', type: 'KDS' } });
  if (!kds) {
    kds = await prisma.device.create({
      data: {
        tenantId, outletId, name: 'Kitchen display 1', type: 'KDS', keyHash: hashToken(randomBytes(32).toString('base64url')),
        lastSeenAt: ago(25), appVersion: '2026.12.1', mode: 'KDS',
      },
    });
  }

  if ((await prisma.diagEvent.count({ where: { tenantId } })) === 0) {
    const defs: Omit<Prisma.DiagEventCreateManyInput, 'tenantId' | 'fingerprint'>[] = [
      { outletId, source: 'PRINT', severity: 'ERROR', code: 'PRINT_FAILED', message: 'Kitchen printer unreachable after 3 retries', featureKey: 'printing', count: 3, createdAt: ago(42), lastSeenAt: ago(6) },
      { outletId, source: 'PAYMENT', severity: 'ERROR', code: 'PAYMENT_FAILED', message: 'UPI payment failed for guest ••••7720', featureKey: 'pos', createdAt: ago(31), lastSeenAt: ago(31) },
      { outletId, deviceId: kds.id, source: 'CLIENT', severity: 'ERROR', code: 'UNCAUGHT', message: 'Null check operator used on a null value', appVersion: '2026.12.1', flagKeys: ['printing.retry_v2'], createdAt: ago(18), lastSeenAt: ago(18) },
      { outletId, deviceId: kds.id, source: 'DEVICE', severity: 'WARN', code: 'SLOW_FRAME', message: 'Slow frame 812 ms on the order screen', appVersion: '2026.12.1', durationMs: 812, createdAt: ago(12), lastSeenAt: ago(12) },
      { outletId, source: 'API', severity: 'WARN', code: 'SLOW_REQUEST', message: 'GET /reports/dashboard took 1840 ms', featureKey: 'reports', durationMs: 1840, createdAt: ago(9), lastSeenAt: ago(9) },
    ];
    await prisma.diagEvent.createMany({
      data: defs.map((d) => ({ ...d, tenantId, fingerprint: fingerprint(String(d.source), d.code ?? null, d.message) })),
    });
  }

  if ((await prisma.healthCheckRun.count({ where: { tenantId } })) === 0) {
    const checks: { check: string; ok: boolean; durationMs: number; detail?: string }[] = [
      { check: 'db', ok: true, durationMs: 4 },
      { check: 'workers', ok: true, durationMs: 2 },
      { check: 'print_agent', ok: true, durationMs: 38 },
      { check: 'whatsapp', ok: true, durationMs: 120 },
      { check: 'outbox_backlog', ok: true, durationMs: 6, detail: '0 waiting' },
      { check: `device_heartbeat:${kds.id}`, ok: false, durationMs: 3, detail: 'Kitchen display 1 last seen 25 min ago' },
    ];
    await prisma.healthCheckRun.createMany({ data: checks.map((c) => ({ ...c, tenantId, outletId, createdAt: ago(4) })) });
  }
}

async function main() {
  assertDemoSeedAllowed(process.env);
  // Roles (legacy, kept until Phase 2)
  const adminRole = await prisma.role.upsert({
    where: { name: 'ADMIN' },
    update: {},
    create: { name: 'ADMIN', description: 'Full system access' },
  });
  const userRole = await prisma.role.upsert({
    where: { name: 'USER' },
    update: {},
    create: { name: 'USER', description: 'Cashier — billing only' },
  });
  await prisma.role.upsert({
    where: { name: 'KIOSK' },
    update: {},
    create: { name: 'KIOSK', description: 'Kiosk display device' },
  });

  // Permission catalog (PLAN.md 1.1)
  for (const p of PERMISSION_CATALOG) {
    await prisma.permission.upsert({
      where: { key: p.key },
      update: { group: p.group, label: p.label, limitUnit: p.limitUnit, sortOrder: p.sortOrder },
      create: { key: p.key, group: p.group, label: p.label, limitUnit: p.limitUnit, sortOrder: p.sortOrder },
    });
  }

  // Default tenant and MAIN outlet
  const tenant = await prisma.tenant.upsert({
    where: { slug: DEFAULT_TENANT_SLUG },
    update: {},
    create: { name: 'Default venue', slug: DEFAULT_TENANT_SLUG },
  });
  const tenantId = tenant.id;

  const outlet = await prisma.outlet.upsert({
    where: { tenantId_code: { tenantId, code: MAIN_OUTLET_CODE } },
    update: {},
    create: { tenantId, name: 'Main outlet', code: MAIN_OUTLET_CODE },
  });

  // Personas (PLAN.md 1.2). Matrix rows are only created when missing, so admin edits survive a re-seed.
  const personaIds = new Map<string, string>();
  for (const def of DEFAULT_PERSONAS) {
    const persona = await prisma.persona.upsert({
      where: { tenantId_key: { tenantId, key: def.key } },
      update: {},
      create: {
        tenantId,
        key: def.key,
        name: def.name,
        homeRoute: def.homeRoute,
        loginMethod: def.loginMethod,
        isSystem: def.isSystem,
      },
    });
    personaIds.set(def.key, persona.id);

    for (const p of PERMISSION_CATALOG) {
      const grant = def.matrix[p.key];
      if (!grant) continue; // missing row = NONE
      await prisma.personaPermission.upsert({
        where: { personaId_permissionKey: { personaId: persona.id, permissionKey: p.key } },
        update: {},
        create: {
          personaId: persona.id,
          permissionKey: p.key,
          level: grant.level,
          limitValue: grant.limit !== undefined ? new Prisma.Decimal(grant.limit) : null,
        },
      });
    }
  }

  // Default admin (password login, admin persona at MAIN)
  const username = process.env.SEED_ADMIN_USERNAME || 'admin';
  const password = process.env.SEED_ADMIN_PASSWORD || 'Admin@123';
  const email = process.env.SEED_ADMIN_EMAIL || 'admin@example.com';
  const passwordHash = await bcrypt.hash(password, 10);

  const admin = await prisma.user.upsert({
    where: { username },
    update: {},
    create: {
      tenantId,
      username,
      email,
      displayName: 'Administrator',
      passwordHash,
      roleId: adminRole.id,
      isActive: true,
    },
  });
  await prisma.userOutlet.upsert({
    where: { userId_outletId: { userId: admin.id, outletId: outlet.id } },
    update: {},
    create: {
      userId: admin.id,
      outletId: outlet.id,
      personaId: requireId(personaIds, 'admin'),
      isDefault: true,
    },
  });

  // Demo bartender for the Phase 1 exit test: password Bartender@123, PIN 2580 (bcrypt-hashed)
  const bartender = await prisma.user.upsert({
    where: { username: 'bartender1' },
    update: {},
    create: {
      tenantId,
      username: 'bartender1',
      email: 'bartender1@example.com',
      displayName: 'Bartender 1',
      passwordHash: await bcrypt.hash('Bartender@123', 10),
      roleId: userRole.id,
      isActive: true,
    },
  });
  await prisma.userOutlet.upsert({
    where: { userId_outletId: { userId: bartender.id, outletId: outlet.id } },
    update: {},
    create: {
      userId: bartender.id,
      outletId: outlet.id,
      personaId: requireId(personaIds, 'bartender'),
      isDefault: true,
    },
  });
  await prisma.staffPin.upsert({
    where: { userId: bartender.id },
    update: {},
    create: { userId: bartender.id, pinHash: await bcrypt.hash('2580', 10) },
  });

  // One demo login per remaining persona: password <Persona>@123, PINs below (kiosk has no PIN).
  const kioskRole = await prisma.role.findUniqueOrThrow({ where: { name: 'KIOSK' } });
  const DEMO_USERS: { username: string; displayName: string; persona: string; password: string; pin: string | null }[] = [
    { username: 'manager1', displayName: 'Manager 1', persona: 'manager', password: 'Manager@123', pin: '4826' },
    { username: 'cashier1', displayName: 'Cashier 1', persona: 'cashier', password: 'Cashier@123', pin: '3917' },
    { username: 'captain1', displayName: 'Captain 1', persona: 'captain', password: 'Captain@123', pin: '5173' },
    { username: 'waiter1', displayName: 'Waiter 1', persona: 'waiter', password: 'Waiter@123', pin: '6284' },
    { username: 'chef1', displayName: 'Chef 1', persona: 'chef', password: 'Chef@123', pin: '7395' },
    { username: 'storekeeper1', displayName: 'Storekeeper 1', persona: 'storekeeper', password: 'Storekeeper@123', pin: '8462' },
    // Phase 7: the accountant of the exit test (password login; the PIN is for approvals / quick unlock).
    { username: 'riya', displayName: 'Riya', persona: 'accountant', password: 'Accountant@123', pin: '9051' },
    // Phase 8: the staff of the Staff.dc.html board and the HR user Lena (password login; PINs clock in on the POS).
    { username: 'lena', displayName: 'Lena', persona: 'hr', password: 'Hr@12345', pin: '6802' },
    { username: 'meera', displayName: 'Meera', persona: 'bartender', password: 'Bartender@123', pin: '1357' },
    { username: 'arun', displayName: 'Arun', persona: 'captain', password: 'Captain@123', pin: '2468' },
    { username: 'priya', displayName: 'Priya', persona: 'manager', password: 'Manager@123', pin: '3579' },
    { username: 'daniel', displayName: 'Daniel', persona: 'chef', password: 'Chef@123', pin: '4680' },
    { username: 'ravi', displayName: 'Ravi', persona: 'cashier', password: 'Cashier@123', pin: '5791' },
    { username: 'kiosk1', displayName: 'Kiosk display', persona: 'kiosk', password: 'Kiosk@123', pin: null },
  ];
  for (const d of DEMO_USERS) {
    const user = await prisma.user.upsert({
      where: { username: d.username },
      update: {},
      create: {
        tenantId,
        username: d.username,
        email: `${d.username}@example.com`,
        displayName: d.displayName,
        passwordHash: await bcrypt.hash(d.password, 10),
        roleId: d.persona === 'kiosk' ? kioskRole.id : userRole.id,
        isActive: true,
      },
    });
    await prisma.userOutlet.upsert({
      where: { userId_outletId: { userId: user.id, outletId: outlet.id } },
      update: {},
      create: { userId: user.id, outletId: outlet.id, personaId: requireId(personaIds, d.persona), isDefault: true },
    });
    if (d.pin) {
      await prisma.staffPin.upsert({
        where: { userId: user.id },
        update: {},
        create: { userId: user.id, pinHash: await bcrypt.hash(d.pin, 10) },
      });
    }
  }

  // Phase 2 POS demo (menu, floor plan, printers)
  await seedPosDemo(tenantId, outlet.id);

  // Phase 3 demo (stock, recipes, vendors, PO-0317)
  await seedStockDemo(tenantId, outlet.id, admin.id);

  // Phase 5 walk-in queue demo (docs/phase-5/PLAN.md 3, Q-A)
  await seedQueueDemo(tenantId, outlet.id);

  // Phase 6 CRM and reservations demo (docs/phase-6/PLAN.md 3, R-A)
  await seedCrmDemo(tenantId, outlet.id);

  // Phase 7 accounting demo (docs/phase-7/PLAN.md 3, A-A)
  await seedAccountingDemo(tenantId, outlet.id, admin.id);

  // Phase 8 staff & HR demo (docs/phase-8/PLAN.md 3, H-A): needs the DEMO_USERS above
  await seedHrDemo(tenantId, outlet.id);

  // Phase 9 multi-outlet demo (docs/phase-9/PLAN.md 3, M-A): needs the DEMO_USERS above (priya, storekeeper1)
  await seedMultiOutlet(tenantId, outlet.id, admin.id, personaIds, userRole.id);

  // Phase 10 online channels demo (docs/phase-10/PLAN.md 3, N-A): needs the demo menu above (Phase 2/3 products)
  await seedOnlineChannels(tenantId, outlet.id);

  // Phase 11 SaaS platform, monitoring and AI demo (docs/phase-11/PLAN.md 3, S-A): plans, platform users, Hop House
  // and three more platform-demo tenants, flags, diagnostics. Needs the personas above (adminRole is reused).
  await seedSaas(tenantId, outlet.id, adminRole.id);

  // Global tax
  const taxPct = new Prisma.Decimal(process.env.SEED_GLOBAL_TAX || '18');
  const existingTax = await prisma.globalTaxSetting.findFirst({ where: { tenantId, isActive: true } });
  if (!existingTax) {
    await prisma.globalTaxSetting.create({ data: { tenantId, percentage: taxPct, isActive: true } });
  }

  // Sample products
  const sample: Omit<Prisma.ProductCreateManyInput, 'tenantId'>[] = [
    { name: 'Coffee', description: 'Hot Coffee', price: new Prisma.Decimal('100.00'), taxPercentage: new Prisma.Decimal('5.00') },
    { name: 'Pizza', description: 'Margherita', price: new Prisma.Decimal('250.00'), taxPercentage: new Prisma.Decimal('18.00') },
    { name: 'Water Bottle', description: '1L', price: new Prisma.Decimal('20.00'), taxPercentage: null },
  ];
  for (const p of sample) {
    const exists = await prisma.product.findFirst({ where: { tenantId, name: p.name, deletedAt: null } });
    if (!exists) await prisma.product.create({ data: { ...p, tenantId } });
  }

  // Login methods (STATIC enabled by default, GOOGLE disabled)
  for (const [method, enabled] of [[LoginMethod.STATIC, true], [LoginMethod.GOOGLE, false]] as const) {
    await prisma.loginMethodConfig.upsert({
      where: { method },
      create: { method, enabled },
      update: {},
    });
  }

  // Payment methods (all disabled by default — admin must enable per store)
  for (const method of [PaymentMethod.CASH, PaymentMethod.UPI, PaymentMethod.CARD]) {
    await prisma.paymentMethodConfig.upsert({
      where: { storeId_method: { storeId: 'default', method } },
      create: { storeId: 'default', method, enabled: method === PaymentMethod.CASH },
      update: {},
    });
  }

  // Invoice country profiles
  const profiles = [
    { countryCode: 'IN', numberPrefix: 'GST', resetPeriod: 'FINANCIAL_YEAR' as const, taxBreakdownMode: 'SPLIT_COMPONENTS' as const, roundingRule: 'ROUND_PER_LINE' as const, retentionYears: 8, requiredFields: ['gstin'] },
    { countryCode: 'US', numberPrefix: 'INV', resetPeriod: 'CALENDAR_YEAR' as const, taxBreakdownMode: 'SINGLE_LINE' as const, roundingRule: 'ROUND_TOTAL' as const, retentionYears: 7, requiredFields: [] },
    { countryCode: 'JP', numberPrefix: 'REC', resetPeriod: 'CALENDAR_YEAR' as const, taxBreakdownMode: 'SINGLE_LINE' as const, roundingRule: 'ROUND_TOTAL' as const, retentionYears: 7, requiredFields: [] },
  ];
  for (const p of profiles) {
    await prisma.invoiceCountryProfile.upsert({
      where: { countryCode: p.countryCode },
      create: p,
      update: {},
    });
  }

  // Seed localisation keys (English baseline)
  const i18nKeys = [
    { key: 'app.title', description: 'Application title' },
    { key: 'nav.dashboard', description: 'Dashboard nav label' },
    { key: 'nav.products', description: 'Products nav label' },
    { key: 'nav.orders', description: 'Orders nav label' },
    { key: 'nav.users', description: 'Users nav label' },
    { key: 'nav.tax', description: 'Tax nav label' },
    { key: 'nav.appearance', description: 'Appearance nav label' },
  ];
  const i18nValues = [
    'POS Billing', 'Dashboard', 'Products', 'Orders', 'Users', 'Tax', 'Appearance',
  ];
  for (let i = 0; i < i18nKeys.length; i++) {
    const keyRow = await prisma.translationKey.upsert({
      where: { key: i18nKeys[i].key },
      create: i18nKeys[i],
      update: {},
    });
    await prisma.translationValue.upsert({
      where: { keyId_locale: { keyId: keyRow.id, locale: 'en' } },
      create: { keyId: keyRow.id, locale: 'en', value: i18nValues[i] },
      update: {},
    });
  }

  // Themes an admin can pick in Appearance. The first is the default (same values as the app's
  // built-in fallback); it is assigned only to platforms that have no theme yet, so a chosen theme is kept.
  const themes = [
    { file: 'pegs-and-bottles.json', name: 'Pegs & Bottles', description: 'Default theme: bottle-green header and sidebar, lacquer-red accent; a green room with brass accents in dark mode.' },
    { file: 'ink-emerald.json', name: 'Ink & Emerald', description: 'Ink navigation, white cards, one emerald accent.' },
    { file: 'copper-bar.json', name: 'Copper Bar', description: 'Latte page, espresso header and sidebar, copper accent.' },
    { file: 'frosted-glass.json', name: 'Frosted Glass', description: 'See-through frosted panels over a soft indigo, violet and teal glow; translucent top bar and sidebar.' },
  ];
  const themeIds: string[] = [];
  for (const t of themes) {
    const tokens = JSON.parse(readFileSync(join(__dirname, 'themes', t.file), 'utf8'));
    validateTokenPayload(tokens);
    const row = await prisma.theme.upsert({
      where: { name: t.name },
      create: { name: t.name, description: t.description, tokens, schemaVersion: tokens.schemaVersion, createdById: admin.id },
      update: {},
    });
    themeIds.push(row.id);
  }
  for (const platform of [Platform.WEB, Platform.ANDROID, Platform.IOS]) {
    const assigned = await prisma.themeAssignment.findUnique({ where: { platform } });
    if (!assigned) {
      await prisma.themeAssignment.create({ data: { platform, themeId: themeIds[0], updatedById: admin.id } });
    }
  }

  // Phase 4 guest QR ordering (docs/phase-4/PLAN.md 2.1, 2.2)
  await seedGuestOrdering(userRole.id);

  console.log(`Seed complete. Admin login: ${username} / ${password}. Demo: bartender1 / Bartender@123, PIN 2580; manager1, cashier1, captain1, waiter1, chef1, storekeeper1, riya (accountant), kiosk1 (password <Persona>@123). Phase 9: karthik (storekeeper) / Store@123 PIN 7813 and selvi (chef) / Chef@123 PIN 7824 at CK; gopal (franchise admin, POL only) / Franchise@123 PIN 7835. Phase 11: ${platformLoginNote ?? 'platform console users from PLATFORM_ADMIN_* / PLATFORM_SUPPORT_*'}; Hop House admin hop / Hop@12345; platform-demo admins taproom, dosacorner, skyline / Demo@12345. Guest static OTP: ${DEFAULT_STATIC_OTP}.`);
}

main()
  .catch((e) => { console.error(e); process.exit(1); })
  .finally(async () => { await prisma.$disconnect(); });
