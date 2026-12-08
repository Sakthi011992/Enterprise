import { Prisma } from '@prisma/client';
import { itemRef } from '../online-math';
import { MenuPayload } from '../providers/channel-provider';

/** Pure rules of the channel menu (docs/phase-10/PLAN.md 2.4): problems, liquor, and the publish payload. */

export type MenuProblem = 'NO_IMAGE' | 'NO_FOOD_TYPE' | 'NO_CATEGORY' | 'LIQUOR';
export type FoodType = 'VEG' | 'NON_VEG' | 'EGG';

type ClassRef = { isLiquor: boolean } | null | undefined;

/** The product's own tax class wins over its category's, as everywhere else. Liquor is never sold online (D-4). */
export function isLiquorProduct(p: { taxClass?: ClassRef; category?: { taxClass?: ClassRef } | null }): boolean {
  if (p.taxClass) return p.taxClass.isLiquor;
  return p.category?.taxClass?.isLiquor ?? false;
}

export function menuProblems(p: { hasImage: boolean; foodType: string | null; categoryId: string | null; liquor: boolean }): MenuProblem[] {
  const out: MenuProblem[] = [];
  if (!p.hasImage) out.push('NO_IMAGE');
  if (p.foodType !== 'VEG' && p.foodType !== 'NON_VEG' && p.foodType !== 'EGG') out.push('NO_FOOD_TYPE');
  if (!p.categoryId) out.push('NO_CATEGORY');
  if (p.liquor) out.push('LIQUOR');
  return out;
}

/** Problems that stop a publish. LIQUOR is not one: liquor rows are simply never sent. */
export function blockingProblems(problems: MenuProblem[]): MenuProblem[] {
  return problems.filter((x) => x !== 'LIQUOR');
}

/** Absolute image URL for a platform: relative upload paths get the public base URL when one is configured. */
export function absoluteImageUrl(url: string | null, base: string | undefined): string | null {
  if (!url) return null;
  if (/^https?:\/\//i.test(url)) return url;
  if (!base) return url;
  return `${base.replace(/\/+$/, '')}/${url.replace(/^\/+/, '')}`;
}

export interface PublishRow {
  productId: string;
  variantId: string | null;
  title: string;
  description: string | null;
  category: { id: string; name: string; sortOrder: number } | null;
  channelPrice: Prisma.Decimal;
  foodType: FoodType;
  imageUrl: string | null;
  available: boolean;
  sortOrder: number;
  /** Modifier group ids attached to the product. */
  groupIds: string[];
}

export interface PublishGroup {
  id: string;
  name: string;
  minSelect: number;
  maxSelect: number;
  options: { id: string; name: string; price: Prisma.Decimal }[];
}

/** Builds the provider-neutral menu from the rows that are listed and problem-free. Only groups in use are sent. */
export function buildMenuPayload(storeRefId: string, rows: PublishRow[], groups: PublishGroup[], imageBase?: string): MenuPayload {
  const groupById = new Map(groups.map((g) => [g.id, g]));
  const categories = new Map<string, { refId: string; name: string; sortOrder: number }>();
  const groupItems = new Map<string, string[]>();

  const items = rows.map((r) => {
    const ref = itemRef(r.productId, r.variantId);
    if (r.category && !categories.has(r.category.id)) {
      categories.set(r.category.id, { refId: r.category.id, name: r.category.name, sortOrder: r.category.sortOrder });
    }
    const used = [...new Set(r.groupIds)].filter((id) => groupById.has(id));
    for (const gid of used) groupItems.set(gid, [...(groupItems.get(gid) ?? []), ref]);
    return {
      refId: ref,
      title: r.title,
      description: r.description,
      price: r.channelPrice.toFixed(2),
      categoryRefId: r.category?.id ?? null,
      foodType: r.foodType,
      imageUrl: absoluteImageUrl(r.imageUrl, imageBase),
      sortOrder: r.sortOrder,
      available: r.available,
      optionGroupRefIds: used,
    };
  });

  const usedGroups = groups.filter((g) => groupItems.has(g.id));
  return {
    storeRefId,
    categories: [...categories.values()].sort((a, b) => a.sortOrder - b.sortOrder || a.name.localeCompare(b.name)),
    items,
    optionGroups: usedGroups.map((g) => ({
      refId: g.id,
      title: g.name,
      minSelect: g.minSelect,
      maxSelect: g.maxSelect,
      itemRefIds: groupItems.get(g.id) ?? [],
    })),
    options: usedGroups.flatMap((g) => g.options.map((o) => ({ refId: o.id, title: o.name, price: o.price.toFixed(2), groupRefIds: [g.id] }))),
  };
}

/** Splits `refs` into chunks of at most `size` (the provider takes up to 400 refs per toggle job). */
export function chunk<T>(refs: T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < refs.length; i += size) out.push(refs.slice(i, i + size));
  return out;
}
