import { Prisma } from '@prisma/client';
import { effectivePrice, PriceRounding } from '../../multi-outlet/multi-outlet-math';
import { channelPrice, OpeningHour, OwnChannelConfig, ownQuote, OwnQuote } from '../online-math';

/**
 * Pure projection of the POS menu into the own-ordering menu (docs/phase-10/PLAN.md 2.7, D-4, D-7) and the cart
 * checks. No I/O and no Nest imports. The repository maps Prisma rows into the row types below.
 */
type Dec = Prisma.Decimal;
const D = (v: Dec | number | string): Dec => new Prisma.Decimal(v);
const ZERO = D(0);

/** Food GST used when a product has neither a tax class nor its own percentage and no global setting exists. */
export const DEFAULT_FOOD_GST = 5;

export interface TaxClassRow {
  rate: Dec;
  isLiquor: boolean;
}

export interface CatalogueProductRow {
  id: string;
  name: string;
  description: string | null;
  price: Dec;
  imageUrl: string | null;
  /** blobPath of the primary ProductImage, used when `imageUrl` is empty. */
  primaryImagePath: string | null;
  foodType: string | null;
  sortOrder: number;
  taxPercentage: Dec | null;
  taxClass: TaxClassRow | null;
  category: { id: string; name: string; sortOrder: number; taxClass: TaxClassRow | null } | null;
  variants: { id: string; name: string; price: Dec; isDefault: boolean }[];
  modifierGroups: {
    id: string;
    name: string;
    minSelect: number;
    maxSelect: number;
    showOn: string[];
    options: { id: string; name: string; priceDelta: Dec }[];
  }[];
}

export interface CatalogueInput {
  products: CatalogueProductRow[];
  productOutlets: { productId: string; price: Dec | null; listed: boolean; is86: boolean }[];
  variantPrices: { variantId: string; price: Dec }[];
  /** OnlineChannelItem rows of the OWN channel (`variantId` "" = the product itself). */
  channelItems: { productId: string; variantId: string; price: Dec | null; listed: boolean }[];
  markupPercent: Dec;
  rounding: string;
  globalTaxRate: Dec | null;
}

export interface CatalogueItem {
  productId: string;
  name: string;
  description: string | null;
  foodType: string | null;
  imageUrl: string | null;
  categoryId: string;
  categoryName: string;
  categorySort: number;
  sortOrder: number;
  /** Price shown on the card: the default variant's, or the product's own. */
  price: Dec;
  variants: { variantId: string; name: string; price: Dec }[];
  modifierGroups: { id: string; name: string; min: number; max: number; options: { id: string; name: string; price: Dec }[] }[];
  /** False when the outlet 86'd the product. */
  available: boolean;
  /** GST percent of the product (class rate, else its own percentage, else the global rate). */
  taxRate: Dec;
}

const ROUNDINGS: readonly string[] = ['NONE', 'NEAREST_1', 'NEAREST_5', 'NEAREST_10'];

export function asRounding(v: string | null | undefined): PriceRounding {
  return v && ROUNDINGS.includes(v) ? (v as PriceRounding) : 'NONE';
}

/** Opening hours JSON of the channel, dropping anything malformed (null = no hours set = always open). */
export function asHours(json: unknown): OpeningHour[] | null {
  if (!Array.isArray(json)) return null;
  const time = /^([01]\d|2[0-3]):([0-5]\d)$/;
  const out: OpeningHour[] = [];
  for (const h of json as unknown[]) {
    const x = h as { day?: unknown; open?: unknown; close?: unknown } | null;
    if (!x || typeof x.day !== 'number' || !Number.isInteger(x.day) || x.day < 0 || x.day > 6) continue;
    if (typeof x.open !== 'string' || typeof x.close !== 'string' || !time.test(x.open) || !time.test(x.close)) continue;
    out.push({ day: x.day, open: x.open, close: x.close });
  }
  return out;
}

/** `/product-images/serve/<blobPath>` is the public image route. */
export function imageUrlOf(p: { imageUrl: string | null; primaryImagePath: string | null }): string | null {
  if (p.imageUrl) return p.imageUrl;
  return p.primaryImagePath ? `/product-images/serve/${p.primaryImagePath}` : null;
}

/**
 * The own-ordering catalogue: active products on `DELIVERY` that the outlet lists and the OWN channel lists, never
 * liquor (D-4: the product's tax class, else its category's), at the channel price (outlet price + markup, rounded,
 * or the per-item override). 86'd products stay in, marked unavailable. Modifier groups are the ones shown on
 * DELIVERY. A product whose variants are all unlisted on the channel is dropped.
 */
export function buildCatalogue(input: CatalogueInput): CatalogueItem[] {
  const po = new Map(input.productOutlets.map((r) => [r.productId, r]));
  const vp = new Map(input.variantPrices.map((r) => [r.variantId, r.price]));
  const ci = new Map(input.channelItems.map((r) => [`${r.productId}|${r.variantId}`, r]));
  const rounding = asRounding(input.rounding);
  const globalRate = input.globalTaxRate ?? D(DEFAULT_FOOD_GST);
  const out: CatalogueItem[] = [];

  for (const p of input.products) {
    if (!p.category) continue;
    const cls = p.taxClass ?? p.category.taxClass;
    if (cls?.isLiquor) continue;
    const outletRow = po.get(p.id);
    if (outletRow && !outletRow.listed) continue;
    const own = ci.get(`${p.id}|`);
    if (own && !own.listed) continue;

    const priceOf = (base: Dec, outletOverride: Dec | null, itemOverride: Dec | null): Dec =>
      channelPrice(effectivePrice(base, outletOverride), input.markupPercent, rounding, itemOverride);

    const variants = p.variants
      .filter((v) => ci.get(`${p.id}|${v.id}`)?.listed !== false)
      .map((v) => ({
        variantId: v.id,
        name: v.name,
        isDefault: v.isDefault,
        price: priceOf(v.price, vp.get(v.id) ?? null, ci.get(`${p.id}|${v.id}`)?.price ?? null),
      }));
    if (p.variants.length > 0 && variants.length === 0) continue;
    const def = variants.find((v) => v.isDefault) ?? variants[0];
    const price = def ? def.price : priceOf(p.price, outletRow?.price ?? null, own?.price ?? null);

    out.push({
      productId: p.id,
      name: p.name,
      description: p.description,
      foodType: p.foodType,
      imageUrl: imageUrlOf(p),
      categoryId: p.category.id,
      categoryName: p.category.name,
      categorySort: p.category.sortOrder,
      sortOrder: p.sortOrder,
      price,
      variants: variants.map((v) => ({ variantId: v.variantId, name: v.name, price: v.price })),
      modifierGroups: p.modifierGroups
        .filter((g) => g.showOn.includes('DELIVERY') && g.options.length > 0)
        .map((g) => ({
          id: g.id,
          name: g.name,
          min: g.minSelect,
          max: g.maxSelect,
          options: g.options.map((o) => ({ id: o.id, name: o.name, price: o.priceDelta })),
        })),
      available: !(outletRow?.is86 ?? false),
      taxRate: cls ? cls.rate : p.taxPercentage ?? globalRate,
    });
  }
  return out;
}

/** Items grouped by category, categories and items in menu order, empty categories left out. */
export function groupByCategory(items: CatalogueItem[]): { id: string; name: string; items: CatalogueItem[] }[] {
  const byCat = new Map<string, { id: string; name: string; sort: number; items: CatalogueItem[] }>();
  for (const it of items) {
    const c = byCat.get(it.categoryId) ?? { id: it.categoryId, name: it.categoryName, sort: it.categorySort, items: [] };
    c.items.push(it);
    byCat.set(it.categoryId, c);
  }
  return [...byCat.values()]
    .sort((a, b) => a.sort - b.sort || a.name.localeCompare(b.name))
    .map((c) => ({ id: c.id, name: c.name, items: c.items.sort((a, b) => a.sortOrder - b.sortOrder || a.name.localeCompare(b.name)) }));
}

// ---------------------------------------------------------------------------------------------------------
// Cart
// ---------------------------------------------------------------------------------------------------------

export type LineErrorCode =
  | 'ITEM_UNAVAILABLE'
  | 'ITEM_86'
  | 'VARIANT_REQUIRED'
  | 'VARIANT_INVALID'
  | 'OPTION_INVALID'
  | 'OPTION_REQUIRED'
  | 'OPTION_TOO_MANY';

export interface CartInput {
  productId: string;
  variantId?: string | null;
  qty: number;
  modifierOptionIds?: string[];
}

export interface ResolvedLine {
  productId: string;
  variantId: string | null;
  name: string;
  variantName: string | null;
  qty: number;
  /** Channel price of the item or variant, before modifiers. */
  unitPrice: Dec;
  modifiers: { id: string; name: string; price: Dec }[];
  taxRate: Dec;
}

/** Checks every cart line against the catalogue. One error per line (the first found); the rest are resolved. */
export function resolveCart(
  cart: CartInput[],
  catalogue: CatalogueItem[],
): { lines: ResolvedLine[]; lineErrors: { index: number; code: LineErrorCode }[] } {
  const byId = new Map(catalogue.map((c) => [c.productId, c]));
  const lines: ResolvedLine[] = [];
  const lineErrors: { index: number; code: LineErrorCode }[] = [];

  cart.forEach((c, index) => {
    const fail = (code: LineErrorCode): void => {
      lineErrors.push({ index, code });
    };
    const item = byId.get(c.productId);
    if (!item) return fail('ITEM_UNAVAILABLE');
    if (!item.available) return fail('ITEM_86');
    if (!Number.isInteger(c.qty) || c.qty < 1) return fail('ITEM_UNAVAILABLE');

    let unitPrice = item.price;
    let variantId: string | null = null;
    let variantName: string | null = null;
    if (item.variants.length > 0) {
      if (!c.variantId) return fail('VARIANT_REQUIRED');
      const v = item.variants.find((x) => x.variantId === c.variantId);
      if (!v) return fail('VARIANT_INVALID');
      unitPrice = v.price;
      variantId = v.variantId;
      variantName = v.name;
    } else if (c.variantId) {
      return fail('VARIANT_INVALID');
    }

    const ids = c.modifierOptionIds ?? [];
    if (new Set(ids).size !== ids.length) return fail('OPTION_INVALID');
    const picked: { id: string; name: string; price: Dec }[] = [];
    for (const id of ids) {
      const opt = item.modifierGroups.flatMap((g) => g.options).find((o) => o.id === id);
      if (!opt) return fail('OPTION_INVALID');
      picked.push({ id: opt.id, name: opt.name, price: opt.price });
    }
    for (const g of item.modifierGroups) {
      const n = g.options.filter((o) => ids.includes(o.id)).length;
      if (n < g.min) return fail('OPTION_REQUIRED');
      if (g.max > 0 && n > g.max) return fail('OPTION_TOO_MANY');
    }
    lines.push({ productId: item.productId, variantId, name: item.name, variantName, qty: c.qty, unitPrice, modifiers: picked, taxRate: item.taxRate });
  });
  return { lines, lineErrors };
}

export interface CartQuote {
  quote: OwnQuote;
  taxRate: Dec;
  errors: string[];
}

/**
 * The own-ordering quote (D-3): `ownQuote` at the highest GST rate of the cart (packaging and delivery are taxed as
 * part of the composite supply, at the principal rate). An empty cart adds `EMPTY_CART`.
 */
export function quoteCart(
  lines: ResolvedLine[],
  mode: 'PICKUP' | 'DELIVERY',
  pincode: string | null,
  channel: OwnChannelConfig,
  fallbackRate: Dec | null,
): CartQuote {
  const taxRate = lines.reduce<Dec>((m, l) => (l.taxRate.gt(m) ? l.taxRate : m), ZERO);
  const rate = lines.length > 0 ? taxRate : fallbackRate ?? D(DEFAULT_FOOD_GST);
  const quote = ownQuote(
    {
      lines: lines.map((l) => ({
        unitPrice: l.unitPrice,
        qty: l.qty,
        modifiers: l.modifiers.map((m) => ({ price: m.price })),
      })),
      mode,
      pincode,
      channel,
    },
    rate,
  );
  const errors: string[] = [...quote.errors];
  if (lines.length === 0) errors.push('EMPTY_CART');
  return { quote, taxRate: rate, errors };
}

/** Line total (unit price plus modifiers, times qty), half-up to 2 dp: the same sum `ownQuote` uses. */
export function lineTotal(l: ResolvedLine): Dec {
  const mods = l.modifiers.reduce<Dec>((s, m) => s.add(m.price), ZERO);
  return l.unitPrice.add(mods).mul(l.qty).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);
}

export const money = (v: Dec): string => v.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP).toFixed(2);
