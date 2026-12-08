import { Prisma } from '@prisma/client';
import { OnlineLine, parseItemRef, UnmatchedReason } from '../online-math';
import { ParsedItem } from './urbanpiper-payload';

/**
 * Maps the items of an aggregator order to our products (D-6: item refs are our ids). Pure: the caller loads the
 * catalog facts it needs. A line is *matched* when it names an active, listed, non-liquor product (and a variant of
 * it when the ref has one); anything else keeps its payload data and an `unmatchedReason`, and blocks accept until
 * staff map it or reject the order.
 */
export interface CatalogProduct {
  id: string;
  isActive: boolean;
  deleted: boolean;
  /** `Product.channels` contains DELIVERY. */
  onDelivery: boolean;
  liquor: boolean;
  /** The outlet lists the product (ProductOutlet.listed, default true). */
  outletListed: boolean;
  /** Active variant ids. */
  variantIds: string[];
  /** Modifier groups attached to the product. */
  groupIds: string[];
}

export interface CatalogOption {
  id: string;
  groupId: string;
  isActive: boolean;
}

export interface Catalog {
  products: Map<string, CatalogProduct>;
  options: Map<string, CatalogOption>;
  /** `OnlineChannelItem` rows with listed = false, as `<productId>|<variantId or empty>`. */
  unlisted: Set<string>;
}

const D = (v: Prisma.Decimal | number | string) => new Prisma.Decimal(v);
const round2 = (v: Prisma.Decimal) => v.toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);

export const unlistedKey = (productId: string, variantId: string | null): string => `${productId}|${variantId ?? ''}`;

export function mapLines(items: ParsedItem[], catalog: Catalog): OnlineLine[] {
  return items.map((item) => {
    const { productId, variantId: refVariant } = item.ref ? parseItemRef(item.ref) : { productId: '', variantId: null };
    const product = productId ? catalog.products.get(productId) : undefined;
    let variantId = refVariant;
    let unitPrice = item.price;

    // Options first: some platforms send a size as an option (a variant ref of this very product). Fold it into the line.
    const modifiers: OnlineLine['modifiers'] = [];
    let optionProblem = false;
    for (const o of item.options) {
      const opt = o.ref ? catalog.options.get(o.ref) : undefined;
      if (opt && opt.isActive && (!product || product.groupIds.includes(opt.groupId))) {
        modifiers.push({ ref: o.ref, modifierOptionId: opt.id, name: o.title, price: o.price.toFixed(2), qty: o.qty });
        continue;
      }
      const asVariant = o.ref && product && !variantId ? parseItemRef(o.ref) : null;
      if (asVariant && asVariant.productId === product!.id && asVariant.variantId && product!.variantIds.includes(asVariant.variantId)) {
        variantId = asVariant.variantId;
        unitPrice = unitPrice.add(o.price);
        continue;
      }
      modifiers.push({ ref: o.ref, modifierOptionId: null, name: o.title, price: o.price.toFixed(2), qty: o.qty });
      optionProblem = true;
    }

    let reason: UnmatchedReason | null = null;
    if (!product || !product.isActive || product.deleted) reason = 'UNKNOWN_ITEM';
    else if (variantId && !product.variantIds.includes(variantId)) reason = 'UNKNOWN_ITEM';
    else if (!variantId && product.variantIds.length > 0) reason = 'UNKNOWN_ITEM'; // listed per variant: a bare product ref is not one of ours
    else if (product.liquor) reason = 'LIQUOR';
    else if (!product.onDelivery || !product.outletListed || catalog.unlisted.has(unlistedKey(product.id, variantId))) reason = 'NOT_ON_CHANNEL';
    else if (optionProblem) reason = 'UNKNOWN_OPTION';

    const perUnit = modifiers.reduce((sum, m) => sum.add(D(m.price).mul(m.qty)), unitPrice);
    return {
      ref: item.ref,
      productId: reason === null ? product!.id : null,
      variantId: reason === null ? variantId : null,
      name: item.title,
      qty: item.qty,
      unitPrice: unitPrice.toFixed(2),
      total: round2(perUnit.mul(item.qty)).toFixed(2),
      modifiers,
      note: item.note,
      unmatchedReason: reason,
    };
  });
}

/** The ids the catalog lookup needs for a set of items. */
export function catalogKeys(items: ParsedItem[]): { productIds: string[]; optionIds: string[] } {
  const productIds = new Set<string>();
  const optionIds = new Set<string>();
  for (const it of items) {
    if (it.ref) productIds.add(parseItemRef(it.ref).productId);
    for (const o of it.options) {
      if (!o.ref) continue;
      optionIds.add(o.ref);
      productIds.add(parseItemRef(o.ref).productId); // an option may be a variant ref of another product id
    }
  }
  return { productIds: [...productIds], optionIds: [...optionIds] };
}

