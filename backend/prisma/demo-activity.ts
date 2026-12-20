/**
 * Boot step for the hosted demo (prisma/demo-start.sh), run on every start after the seed.
 *
 * The seed runs once, on an empty database, so a demo that has been up for a while shows empty
 * sales screens and an empty floor. This step keeps the demo looking like a busy pub *today*:
 *
 * 1. Names the demo venue: DEMO_VENUE_NAME / DEMO_OUTLET_NAME when set, else "Demo Tap House"
 *    (only while it still has the seed's placeholder names).
 * 2. Adds a fuller pub menu (looked up by name; existing products are never changed).
 * 3. Back-fills 21 days of paid bills up to "now" (dashboard, reports, GST, day close, CRM history).
 *    Every bill is keyed by Order.offlineId "demo-hist-<date>-<n>" and generated from a seeded random
 *    number per day, so re-running only adds the bills of hours that have passed since the last start.
 * 4. Opens five running tables with kitchen and bar tickets (floor plan and kitchen display), and
 *    replaces them on the next start if they are still open (a bill someone paid is kept).
 * 5. Re-runs the seed's day-relative demos (walk-in queue, today's reservations, this week's roster).
 *
 * Demo data only: made-up guests, demo staff accounts. Set DEMO_ACTIVITY=false to skip it.
 * Any failure is logged and never stops the API from starting.
 */
import { Prisma, PrismaClient, TicketKind } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { priceOrder, PricingLineInput, PricingTaxClass } from '../src/common/pricing/pricing.engine';
import { businessDateFor } from '../src/common/pricing/business-date';
import { zonedInstant } from '../src/modules/reservations/reservation-math';
import { invoiceSeriesKey } from '../src/modules/invoice/invoice-number.service';
import { seedCrmDemo, seedHrDemo, seedPrisma, seedQueueDemo } from './seed';

const prisma = new PrismaClient();
const D = (v: Prisma.Decimal | string | number) => new Prisma.Decimal(v);
const money = (v: Prisma.Decimal) => v.toFixed(2);

const TZ = 'Asia/Kolkata';
const HISTORY_DAYS = 21;
// Render env DEMO_VENUE_NAME / DEMO_OUTLET_NAME rename the demo venue (for example to a prospect's pub name).
const VENUE_NAME = process.env.DEMO_VENUE_NAME?.trim() || 'Demo Tap House';
const OUTLET_NAME = process.env.DEMO_OUTLET_NAME?.trim() || 'Demo Tap House, Main floor';

// ---------------------------------------------------------------------------
// Menu
// ---------------------------------------------------------------------------

type ExtraProduct = { name: string; category: string; price?: string; variants?: [string, string][]; spirit?: boolean };
const EXTRA_PRODUCTS: ExtraProduct[] = [
  { name: 'Premium Vodka', category: 'Spirits', spirit: true, variants: [['30 ml', '220.00'], ['60 ml', '400.00']] },
  { name: 'Dark Rum', category: 'Spirits', spirit: true, variants: [['30 ml', '150.00'], ['60 ml', '280.00']] },
  { name: 'London Dry Gin', category: 'Spirits', spirit: true, variants: [['30 ml', '240.00'], ['60 ml', '450.00']] },
  { name: 'Wheat Beer (draught) 330 ml', category: 'Beer & draught', price: '260.00' },
  { name: 'Wheat Beer pitcher 1.5 L', category: 'Beer & draught', price: '1100.00' },
  { name: 'Stout 500 ml', category: 'Beer & draught', price: '380.00' },
  { name: 'Long Island Iced Tea', category: 'Cocktails', price: '520.00' },
  { name: 'Whisky Sour', category: 'Cocktails', price: '450.00' },
  { name: 'Fresh Lime Soda', category: 'Mocktails & soft', price: '150.00' },
  { name: 'Peri Peri Fries', category: 'Bar bites', price: '220.00' },
  { name: 'Chilli Paneer', category: 'Bar bites', price: '300.00' },
  { name: 'Chicken 65', category: 'Bar bites', price: '340.00' },
  { name: 'Fish Fingers', category: 'Bar bites', price: '380.00' },
  { name: 'Loaded Nachos', category: 'Bar bites', price: '320.00' },
  { name: 'Butter Chicken with Naan', category: 'Mains', price: '420.00' },
];

interface MenuEntry {
  productId: string;
  name: string;
  variantId: string | null;
  variantName: string | null;
  price: Prisma.Decimal;
  category: string;
  station: string;
  ticketKind: TicketKind;
  tax: TaxRow;
}
interface TaxRow {
  id: string;
  code: string;
  name: string;
  rate: Prisma.Decimal;
  components: { name: string; rate: number }[];
  inclusive: boolean;
  isLiquor: boolean;
}

async function ensureMenu(tenantId: string): Promise<void> {
  const categories = await prisma.category.findMany({ where: { tenantId }, select: { id: true, name: true } });
  const catId = new Map(categories.map((c) => [c.name, c.id]));
  const serveGroup = await prisma.modifierGroup.findFirst({ where: { tenantId, name: 'How to serve (spirits)' } });
  let added = 0;
  for (const p of EXTRA_PRODUCTS) {
    const categoryId = catId.get(p.category);
    if (!categoryId) continue;
    if (await prisma.product.findFirst({ where: { tenantId, name: p.name }, select: { id: true } })) continue;
    const defaultVariant = p.variants?.[p.variants.length - 1];
    const product = await prisma.product.create({
      data: {
        tenantId,
        name: p.name,
        price: defaultVariant ? defaultVariant[1] : (p.price as string),
        categoryId,
        variants: p.variants
          ? { create: p.variants.map(([name, price], i) => ({ name, price, isDefault: i === p.variants!.length - 1, sortOrder: i + 1 })) }
          : undefined,
      },
    });
    if (p.spirit && serveGroup) {
      await prisma.productModifierGroup.createMany({ data: [{ productId: product.id, groupId: serveGroup.id, sortOrder: 1 }], skipDuplicates: true });
    }
    added++;
  }
  if (added) console.log(`Demo menu: added ${added} products.`);
}

async function loadMenu(tenantId: string): Promise<MenuEntry[]> {
  const products = await prisma.product.findMany({
    where: { tenantId, deletedAt: null, isActive: true, categoryId: { not: null } },
    include: { variants: true, category: { include: { taxClass: true } } },
  });
  const out: MenuEntry[] = [];
  for (const p of products) {
    const c = p.category;
    if (!c || !c.taxClass) continue;
    const tc = c.taxClass;
    const tax: TaxRow = {
      id: tc.id,
      code: tc.code,
      name: tc.name,
      rate: D(tc.rate),
      components: (tc.components as { name: string; rate: number }[]) ?? [],
      inclusive: tc.inclusive,
      isLiquor: tc.isLiquor,
    };
    const base = { productId: p.id, name: p.name, category: c.name, station: c.station ?? 'KITCHEN', ticketKind: c.ticketKind, tax };
    if (p.variants.length) {
      for (const v of p.variants) out.push({ ...base, variantId: v.id, variantName: v.name, price: D(v.price) });
    } else {
      out.push({ ...base, variantId: null, variantName: null, price: D(p.price) });
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Random but repeatable
// ---------------------------------------------------------------------------

function rngFor(seed: string): () => number {
  let h = 1779033703 ^ seed.length;
  for (let i = 0; i < seed.length; i++) {
    h = Math.imul(h ^ seed.charCodeAt(i), 3432918353);
    h = (h << 13) | (h >>> 19);
  }
  let a = h >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const pick = <T>(r: () => number, list: T[]): T => list[Math.floor(r() * list.length)];
function weighted<T>(r: () => number, list: [T, number][]): T {
  const total = list.reduce((s, [, w]) => s + w, 0);
  let x = r() * total;
  for (const [v, w] of list) {
    x -= w;
    if (x <= 0) return v;
  }
  return list[list.length - 1][0];
}
const addDays = (iso: string, n: number) =>
  new Date(Date.UTC(+iso.slice(0, 4), +iso.slice(5, 7) - 1, +iso.slice(8, 10) + n)).toISOString().slice(0, 10);

// ---------------------------------------------------------------------------
// Pricing a bill the way the POS does
// ---------------------------------------------------------------------------

interface Ctx {
  tenantId: string;
  outletId: string;
  menu: MenuEntry[];
  tables: { id: string; name: string; area: string; markup: Prisma.Decimal }[];
  staff: { cashiers: string[]; waiters: string[]; bartenders: string[] };
  serviceChargePercent: Prisma.Decimal;
  serviceChargeTypes: string[];
  roundingMode: 'NONE' | 'NEAREST_1';
  orderPrefix: string;
  invoicePrefix: string;
  countryCode: string;
  happyHour: { categories: string[]; percent: Prisma.Decimal; start: number; end: number } | null;
}

const CATEGORY_WEIGHTS: [string, number][] = [
  ['Spirits', 22],
  ['Beer & draught', 24],
  ['Cocktails', 14],
  ['Wine', 4],
  ['Mocktails & soft', 6],
  ['Bar bites', 22],
  ['Mains', 6],
  ['Desserts', 2],
];

function pickLines(r: () => number, ctx: Ctx, covers: number) {
  const count = Math.min(9, 2 + Math.floor(r() * (covers + 2)));
  const chosen = new Map<string, { entry: MenuEntry; qty: number }>();
  for (let i = 0; i < count; i++) {
    const cat = weighted(r, CATEGORY_WEIGHTS);
    const options = ctx.menu.filter((m) => m.category === cat && m.variantName !== 'Bottle' && m.variantName !== 'Bottle 750 ml');
    if (!options.length) continue;
    let entry = pick(r, options);
    // Pitchers and bottles are the occasional big-ticket line, not every table's drink.
    if (/pitcher/i.test(entry.name) && r() > 0.25) entry = pick(r, options);
    const key = `${entry.productId}|${entry.variantId ?? ''}`;
    const isDrink = entry.station === 'BAR';
    const qty = isDrink && !/pitcher/i.test(entry.name) ? 1 + Math.floor(r() * Math.min(3, covers)) : 1;
    const prev = chosen.get(key);
    if (prev) prev.qty += qty;
    else chosen.set(key, { entry, qty });
  }
  return [...chosen.values()];
}

function priceBill(
  ctx: Ctx,
  lines: { entry: MenuEntry; qty: number }[],
  opts: { type: string; markup: Prisma.Decimal; localMinutes: number },
) {
  const ids = lines.map(() => randomUUID());
  const inputs: PricingLineInput[] = lines.map((l, i) => {
    const hh =
      ctx.happyHour && ctx.happyHour.categories.includes(l.entry.category) && opts.localMinutes >= ctx.happyHour.start && opts.localMinutes < ctx.happyHour.end
        ? ctx.happyHour.percent
        : null;
    const taxClass: PricingTaxClass = {
      id: l.entry.tax.id,
      rate: l.entry.tax.rate,
      components: l.entry.tax.components,
      inclusive: l.entry.tax.inclusive,
      isLiquor: l.entry.tax.isLiquor,
    };
    return {
      id: ids[i],
      baseUnitPrice: l.entry.price,
      modifiersDelta: D(0),
      quantity: l.qty,
      taxClass,
      areaMarkupPercent: opts.type === 'DINE_IN' ? opts.markup : D(0),
      happyHourPercent: hh,
      voided: false,
    };
  });
  const result = priceOrder({
    lines: inputs,
    discounts: [],
    serviceChargePercent: ctx.serviceChargeTypes.includes(opts.type) ? ctx.serviceChargePercent : D(0),
    roundingMode: ctx.roundingMode,
  });
  return { ids, inputs, result };
}

function itemRows(
  orderId: string,
  lines: { entry: MenuEntry; qty: number }[],
  priced: ReturnType<typeof priceBill>,
  extra: { status: 'SERVED' | 'SENT'; sentAt: Date; createdAt: Date; createdById: string },
): Prisma.OrderItemCreateManyInput[] {
  return lines.map((l, i) => {
    const pl = priced.result.lines.find((x) => x.id === priced.ids[i])!;
    const snapshot = {
      taxClassId: l.entry.tax.id,
      code: l.entry.tax.code,
      name: l.entry.tax.name,
      rate: l.entry.tax.rate.toFixed(2),
      inclusive: l.entry.tax.inclusive,
      isLiquor: l.entry.tax.isLiquor,
      components: l.entry.tax.components,
    };
    return {
      id: priced.ids[i],
      orderId,
      productId: l.entry.productId,
      productName: l.entry.name,
      variantId: l.entry.variantId,
      variantName: l.entry.variantName,
      price: pl.unitPrice,
      quantity: l.qty,
      taxPercentage: l.entry.tax.rate,
      taxAmount: pl.tax,
      lineTotal: pl.total,
      grossAmount: pl.gross,
      discountAmount: pl.discount,
      happyHourPercent: priced.inputs[i].happyHourPercent,
      taxClassId: l.entry.tax.id,
      taxBreakdown: {
        snapshot,
        components: pl.taxBreakdown.map((c) => ({ name: c.name, rate: D(c.rate).toFixed(2), amount: money(c.amount) })),
      } as unknown as Prisma.InputJsonValue,
      modifiers: [] as unknown as Prisma.InputJsonValue,
      status: extra.status,
      sentAt: extra.sentAt,
      createdAt: extra.createdAt,
      createdById: extra.createdById,
    };
  });
}

const orderTaxJson = (priced: ReturnType<typeof priceBill>) =>
  priced.result.taxBreakdown.map((c) => ({ name: c.name, rate: D(c.rate).toFixed(2), amount: money(c.amount) })) as unknown as Prisma.InputJsonValue;

// ---------------------------------------------------------------------------
// Sales history
// ---------------------------------------------------------------------------

/** Bills per day: busier on Friday, Saturday and Sunday. */
function billsFor(iso: string, r: () => number): number {
  const dow = new Date(`${iso}T12:00:00Z`).getUTCDay(); // 0 Sunday
  const base = dow === 5 || dow === 6 ? 62 : dow === 0 ? 48 : 32;
  return base + Math.floor(r() * 12);
}

/** Minutes after local midnight, weighted to lunch and the evening rush. */
function openMinute(r: () => number): number {
  const band = weighted<[number, number]>(r, [
    [[12 * 60, 15 * 60], 14],
    [[15 * 60, 18 * 60], 8],
    [[18 * 60, 21 * 60], 38],
    [[21 * 60, 23 * 60 + 15], 40],
  ]);
  return band[0] + Math.floor(r() * (band[1] - band[0]));
}

async function backfillDay(ctx: Ctx, iso: string, now: Date, invoiceProfileId: string | null): Promise<number> {
  const r = rngFor(`demo-hist|${ctx.outletId}|${iso}`);
  const n = billsFor(iso, r);
  const prefix = `demo-hist-${iso}-`;
  const existing = new Set(
    (await prisma.order.findMany({ where: { offlineId: { startsWith: prefix } }, select: { offlineId: true } })).map((o) => o.offlineId),
  );

  type Draft = {
    order: Prisma.OrderCreateManyInput;
    items: Prisma.OrderItemCreateManyInput[];
    payment: Prisma.PaymentCreateManyInput;
    openedAt: Date;
  };
  const drafts: Draft[] = [];
  for (let i = 1; i <= n; i++) {
    // Draw every random number for this bill even when it is skipped, so later bills stay the same.
    const minute = openMinute(r);
    const stayMin = 35 + Math.floor(r() * 85);
    const type = r() < 0.88 ? 'DINE_IN' : 'TAKEAWAY';
    const covers = type === 'TAKEAWAY' ? 1 : weighted(r, [[1, 2], [2, 6], [3, 3], [4, 4], [5, 1], [6, 1]] as [number, number][]);
    const evening = minute >= 18 * 60;
    const tablePool = ctx.tables.filter((t) => (covers === 1 ? t.area === 'Bar counter' || r() < 0.3 : t.area !== 'Bar counter') && (evening || t.area !== 'Rooftop'));
    const table = type === 'DINE_IN' ? pick(r, tablePool.length ? tablePool : ctx.tables) : null;
    const lines = pickLines(r, ctx, covers);
    const method = weighted(r, [['UPI', 55], ['CARD', 25], ['CASH', 20]] as [string, number][]);
    const cashier = pick(r, ctx.staff.cashiers);
    const waiter = table && table.area === 'Bar counter' ? pick(r, ctx.staff.bartenders) : pick(r, ctx.staff.waiters);

    const offlineId = `${prefix}${i}`;
    const openedAt = zonedInstant(iso, minute, TZ);
    const paidAt = new Date(openedAt.getTime() + stayMin * 60_000);
    if (existing.has(offlineId) || paidAt.getTime() > now.getTime() - 5 * 60_000 || !lines.length) continue;

    const priced = priceBill(ctx, lines, { type, markup: table?.markup ?? D(0), localMinutes: minute });
    const orderId = randomUUID();
    const total = priced.result.grandTotal;
    drafts.push({
      openedAt,
      order: {
        id: orderId,
        tenantId: ctx.tenantId,
        outletId: ctx.outletId,
        type: type as 'DINE_IN' | 'TAKEAWAY',
        status: 'PAID',
        tableId: table?.id ?? null,
        covers,
        cashierId: cashier,
        waiterId: waiter,
        subtotal: priced.result.subtotal,
        discountTotal: priced.result.discountTotal,
        serviceCharge: priced.result.serviceCharge,
        taxAmount: priced.result.taxTotal,
        roundOff: priced.result.roundOff,
        grandTotal: total,
        taxBreakdown: orderTaxJson(priced),
        offlineId,
        billedAt: new Date(paidAt.getTime() - 3 * 60_000),
        paidAt,
        closedAt: paidAt,
        createdAt: openedAt,
        source: 'POS',
      },
      items: itemRows(orderId, lines, priced, { status: 'SERVED', sentAt: new Date(openedAt.getTime() + 2 * 60_000), createdAt: openedAt, createdById: waiter }),
      payment: {
        id: randomUUID(),
        orderId,
        amount: total,
        paymentMethod: method as 'UPI' | 'CARD' | 'CASH',
        status: 'PAID',
        createdAt: paidAt,
        tendered: method === 'CASH' ? D(Math.ceil(total.toNumber() / 500) * 500) : null,
        changeGiven: method === 'CASH' ? D(Math.ceil(total.toNumber() / 500) * 500).minus(total) : null,
        reference: method === 'UPI' ? `DEMO${iso.replace(/-/g, '')}${String(i).padStart(3, '0')}` : null,
        createdById: cashier,
      },
    });
  }
  if (!drafts.length) return 0;
  drafts.sort((a, b) => a.openedAt.getTime() - b.openedAt.getTime());

  await prisma.$transaction(
    async (tx) => {
      // Order and invoice numbers come from the same counters the POS uses, so live bills never collide.
      await tx.outletSettings.upsert({ where: { outletId: ctx.outletId }, create: { outletId: ctx.outletId }, update: {} });
      const s = await tx.outletSettings.update({
        where: { outletId: ctx.outletId },
        data: { lastOrderSeq: { increment: drafts.length } },
        select: { lastOrderSeq: true },
      });
      const firstOrderSeq = s.lastOrderSeq - drafts.length + 1;

      let firstInvoiceSeq = 0;
      let periodKey = '';
      const seriesKey = invoiceSeriesKey(ctx.tenantId, ctx.invoicePrefix);
      if (invoiceProfileId) {
        const nowD = new Date();
        const fy = nowD.getMonth() >= 3 ? nowD.getFullYear() : nowD.getFullYear() - 1;
        periodKey = `${fy}-${String(fy + 1).slice(2)}`;
        const counter = await tx.invoiceCounter.upsert({
          where: { countryProfileId_seriesKey_periodKey: { countryProfileId: invoiceProfileId, seriesKey, periodKey } },
          create: { countryProfileId: invoiceProfileId, seriesKey, periodKey, lastSeq: drafts.length },
          update: { lastSeq: { increment: drafts.length } },
        });
        firstInvoiceSeq = counter.lastSeq - drafts.length + 1;
      }

      const invoices: Prisma.InvoiceCreateManyInput[] = [];
      drafts.forEach((d, k) => {
        d.order.orderNumber = `${ctx.orderPrefix}-${firstOrderSeq + k}`;
        if (invoiceProfileId) {
          const inv = `${ctx.invoicePrefix}/${periodKey}/${String(firstInvoiceSeq + k).padStart(6, '0')}`;
          d.order.invoiceNumber = inv;
          invoices.push({
            invoiceNumber: inv,
            seriesKey,
            orderId: d.order.id!,
            countryProfileId: invoiceProfileId,
            taxBreakdown: d.order.taxBreakdown as Prisma.InputJsonValue,
            subtotal: d.order.subtotal,
            taxAmount: d.order.taxAmount,
            grandTotal: d.order.grandTotal,
            issuedAt: d.order.paidAt as Date,
          });
        }
      });
      await tx.order.createMany({ data: drafts.map((d) => d.order) });
      await tx.orderItem.createMany({ data: drafts.flatMap((d) => d.items) });
      await tx.payment.createMany({ data: drafts.map((d) => d.payment) });
      if (invoices.length) await tx.invoice.createMany({ data: invoices });
    },
    { timeout: 60_000 },
  );
  return drafts.length;
}

// ---------------------------------------------------------------------------
// Running tables right now (floor plan and kitchen display)
// ---------------------------------------------------------------------------

const OPEN_PREFIX = 'demo-open-';
const OPEN_TABLES: { table: string; covers: number; minutesAgo: number; kds: ('NEW' | 'PREPARING' | 'READY')[] }[] = [
  { table: 'R2', covers: 4, minutesAgo: 48, kds: ['READY', 'PREPARING'] },
  { table: 'R7', covers: 6, minutesAgo: 22, kds: ['PREPARING', 'NEW'] },
  { table: 'T1', covers: 2, minutesAgo: 105, kds: ['READY'] },
  { table: 'T3', covers: 3, minutesAgo: 12, kds: ['NEW'] },
  { table: 'Bar 4', covers: 1, minutesAgo: 35, kds: ['PREPARING'] },
];

async function refreshOpenTables(ctx: Ctx, now: Date): Promise<number> {
  // Last start's running tables that nobody paid: remove them and free their tables.
  const stale = await prisma.order.findMany({
    where: { outletId: ctx.outletId, offlineId: { startsWith: OPEN_PREFIX }, status: { in: ['OPEN', 'SENT', 'BILLED'] } },
    select: { id: true, tableId: true },
  });
  if (stale.length) {
    await prisma.order.deleteMany({ where: { id: { in: stale.map((o) => o.id) } } });
    const tableIds = stale.map((o) => o.tableId).filter((x): x is string => !!x);
    for (const tableId of tableIds) {
      const stillOpen = await prisma.order.count({ where: { tableId, status: { in: ['OPEN', 'SENT', 'BILLED'] } } });
      if (!stillOpen) await prisma.diningTable.update({ where: { id: tableId }, data: { status: 'FREE' } });
    }
  }

  const r = rngFor(`demo-open|${ctx.outletId}|${now.toISOString().slice(0, 13)}`);
  const bizDay = businessDateFor(now, TZ, '05:00');
  const dayStart = zonedInstant(bizDay, 5 * 60, TZ);
  const lastSeq = await prisma.ticket.aggregate({ where: { outletId: ctx.outletId, createdAt: { gte: dayStart } }, _max: { seq: true } });
  let seq = lastSeq._max.seq ?? 0;
  let opened = 0;

  for (const def of OPEN_TABLES) {
    const table = ctx.tables.find((t) => t.name === def.table);
    if (!table) continue;
    // Never take a table a real person has an order on.
    const busy = await prisma.order.count({ where: { tableId: table.id, status: { in: ['OPEN', 'SENT', 'BILLED'] } } });
    if (busy) continue;

    const openedAt = new Date(now.getTime() - def.minutesAgo * 60_000);
    const lines = pickLines(r, ctx, def.covers);
    if (!lines.length) continue;
    const localMinutes = (openedAt.getUTCHours() * 60 + openedAt.getUTCMinutes() + 330) % 1440;
    const priced = priceBill(ctx, lines, { type: 'DINE_IN', markup: table.markup, localMinutes });
    const orderId = randomUUID();
    const waiter = table.area === 'Bar counter' ? pick(r, ctx.staff.bartenders) : pick(r, ctx.staff.waiters);
    const sentAt = new Date(openedAt.getTime() + 3 * 60_000);
    const items = itemRows(orderId, lines, priced, { status: 'SENT', sentAt, createdAt: openedAt, createdById: waiter });

    await prisma.$transaction(async (tx) => {
      const s = await tx.outletSettings.update({
        where: { outletId: ctx.outletId },
        data: { lastOrderSeq: { increment: 1 } },
        select: { lastOrderSeq: true },
      });
      await tx.order.create({
        data: {
          id: orderId,
          tenantId: ctx.tenantId,
          outletId: ctx.outletId,
          orderNumber: `${ctx.orderPrefix}-${s.lastOrderSeq}`,
          type: 'DINE_IN',
          status: 'SENT',
          tableId: table.id,
          covers: def.covers,
          cashierId: waiter,
          waiterId: waiter,
          subtotal: priced.result.subtotal,
          discountTotal: priced.result.discountTotal,
          serviceCharge: priced.result.serviceCharge,
          taxAmount: priced.result.taxTotal,
          roundOff: priced.result.roundOff,
          grandTotal: priced.result.grandTotal,
          taxBreakdown: orderTaxJson(priced),
          offlineId: `${OPEN_PREFIX}${def.table}-${now.getTime()}`,
          createdAt: openedAt,
          source: 'POS',
        },
      });
      await tx.orderItem.createMany({ data: items });

      // One ticket per station (bar BOT, kitchen KOT), like "Send" on the POS.
      const byStation = new Map<string, { kind: TicketKind; rows: Prisma.OrderItemCreateManyInput[] }>();
      lines.forEach((l, i) => {
        const g = byStation.get(l.entry.station) ?? { kind: l.entry.ticketKind, rows: [] };
        g.rows.push(items[i]);
        byStation.set(l.entry.station, g);
      });
      let k = 0;
      for (const [station, g] of byStation) {
        const kds = def.kds[Math.min(k, def.kds.length - 1)];
        k++;
        seq++;
        const created = new Date(sentAt.getTime() + k * 60_000);
        await tx.ticket.create({
          data: {
            tenantId: ctx.tenantId,
            outletId: ctx.outletId,
            orderId,
            kind: g.kind,
            station,
            seq,
            status: 'PRINTED',
            printedAt: created,
            items: g.rows.map((row) => ({
              orderItemId: row.id,
              name: row.productName,
              variantName: row.variantName ?? null,
              quantity: row.quantity,
              modifiers: [],
              note: null,
              seat: null,
            })) as unknown as Prisma.InputJsonValue,
            createdById: waiter,
            createdAt: created,
            kdsStatus: kds,
            startedAt: kds === 'NEW' ? null : new Date(created.getTime() + 2 * 60_000),
            readyAt: kds === 'READY' ? new Date(Math.min(now.getTime() - 60_000, created.getTime() + 12 * 60_000)) : null,
          },
        });
      }
      await tx.diningTable.update({ where: { id: table.id }, data: { status: 'OCCUPIED' } });
    });
    opened++;
  }
  return opened;
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

async function main() {
  if (process.env.DEMO_ACTIVITY === 'false') {
    console.log('Demo activity: skipped (DEMO_ACTIVITY=false).');
    return;
  }
  const tenant = await prisma.tenant.findUnique({ where: { slug: 'default' } });
  if (!tenant) return;
  const outlet = await prisma.outlet.findFirst({ where: { tenantId: tenant.id, code: 'MAIN' } });
  if (!outlet) return;
  const tenantId = tenant.id;
  const outletId = outlet.id;

  // 1. Venue names: the env names when set, else only while the seed's placeholders are still there.
  const renameTenant = process.env.DEMO_VENUE_NAME?.trim() ? tenant.name !== VENUE_NAME : tenant.name === 'Default venue';
  const renameOutlet = process.env.DEMO_OUTLET_NAME?.trim() ? outlet.name !== OUTLET_NAME : outlet.name === 'Main outlet';
  if (renameTenant) await prisma.tenant.update({ where: { id: tenantId }, data: { name: VENUE_NAME } });
  if (renameOutlet) await prisma.outlet.update({ where: { id: outletId }, data: { name: OUTLET_NAME } });

  // 2. Menu
  await ensureMenu(tenantId);
  const menu = await loadMenu(tenantId);
  if (!menu.length) return;

  const tables = await prisma.diningTable.findMany({
    where: { outletId, isActive: true, mergedIntoId: null },
    include: { area: true },
  });
  const users = await prisma.user.findMany({
    where: { username: { in: ['cashier1', 'ravi', 'captain1', 'arun', 'waiter1', 'bartender1', 'meera'] }, isActive: true },
    select: { id: true, username: true },
  });
  const ids = (names: string[]) => users.filter((u) => names.includes(u.username)).map((u) => u.id);
  const admin = await prisma.user.findFirst({ where: { tenantId }, orderBy: { createdAt: 'asc' }, select: { id: true } });
  const fallback = admin ? [admin.id] : [];
  const pickOr = (list: string[]) => (list.length ? list : fallback);

  const settings = await prisma.outletSettings.findUnique({ where: { outletId } });
  const happy = await prisma.priceRule.findFirst({ where: { tenantId, name: 'Happy hour', isActive: true } });
  const categories = await prisma.category.findMany({ where: { tenantId }, select: { id: true, name: true } });
  const toMin = (hhmm: string | null | undefined) => {
    const [h, m] = (hhmm ?? '00:00').split(':').map(Number);
    return h * 60 + m;
  };

  const ctx: Ctx = {
    tenantId,
    outletId,
    menu,
    tables: tables.map((t) => ({ id: t.id, name: t.name, area: t.area.name, markup: D(t.area.priceMarkupPercent ?? 0) })),
    staff: {
      cashiers: pickOr(ids(['cashier1', 'ravi'])),
      waiters: pickOr(ids(['captain1', 'arun', 'waiter1'])),
      bartenders: pickOr(ids(['bartender1', 'meera'])),
    },
    serviceChargePercent: D(settings?.serviceChargePercent ?? 0),
    serviceChargeTypes: (settings?.serviceChargeTypes as string[]) ?? ['DINE_IN'],
    roundingMode: (settings?.roundingMode as 'NONE' | 'NEAREST_1') ?? 'NEAREST_1',
    orderPrefix: settings?.orderPrefix ?? 'A',
    invoicePrefix: settings?.invoicePrefix ?? 'INV',
    countryCode: settings?.countryCode ?? 'IN',
    happyHour:
      happy && happy.percentOff
        ? {
            categories: categories.filter((c) => (happy.categoryIds as string[]).includes(c.id)).map((c) => c.name),
            percent: D(happy.percentOff),
            start: toMin(happy.startTime),
            end: toMin(happy.endTime),
          }
        : null,
  };
  if (!ctx.tables.length) return;

  // 3. Sales history up to now
  const profile = await prisma.invoiceCountryProfile.findUnique({ where: { countryCode: ctx.countryCode } });
  const now = new Date();
  const today = businessDateFor(now, TZ, '00:00');
  let bills = 0;
  for (let back = HISTORY_DAYS - 1; back >= 0; back--) {
    bills += await backfillDay(ctx, addDays(today, -back), now, profile?.id ?? null);
  }
  console.log(`Demo activity: added ${bills} past bills.`);

  // 4. Running tables
  const opened = await refreshOpenTables(ctx, now);
  console.log(`Demo activity: ${opened} running tables with kitchen and bar tickets.`);

  // 5. Today's walk-in queue and reservations, this week's roster (each looks its rows up first).
  for (const [name, run] of [
    ['queue', () => seedQueueDemo(tenantId, outletId)],
    ['reservations', () => seedCrmDemo(tenantId, outletId)],
    ['roster', () => seedHrDemo(tenantId, outletId)],
  ] as [string, () => Promise<void>][]) {
    try {
      await run();
    } catch (e) {
      console.error(`Demo activity: ${name} refresh failed:`, e);
    }
  }
}

main()
  .catch((e) => {
    // Demo data must never stop the API from starting.
    console.error('Demo activity failed:', e);
  })
  .finally(async () => {
    await prisma.$disconnect();
    await seedPrisma.$disconnect();
  });
