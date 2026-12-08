import { Cell, ParsedSheet } from './sheet-parser';

/** Pure builders: parsed sheet + mapping + lookups -> draft change set items with issues (PLAN 2.7). No I/O. */

export type DraftState = 'READY' | 'NEEDS_INPUT' | 'SKIPPED';
export interface DraftItem {
  row: number | null;
  entity: 'product' | 'category' | 'user' | 'stockItem' | 'vendor' | 'priceRule';
  action: 'CREATE' | 'UPDATE' | 'SKIP';
  targetId: string | null;
  data: Record<string, unknown>;
  issues: string[];
  state: DraftState;
}

export type Mapping = Record<string, string>;

export const norm = (s: string): string => s.toLowerCase().replace(/[^a-z0-9]+/g, '');
const str = (v: unknown): string | null => (v === null || v === undefined || String(v).trim() === '' ? null : String(v).trim());

/** null = empty, NaN = not a number. */
export function parseMoney(v: Cell | undefined): number | null {
  if (v === null || v === undefined) return null;
  if (typeof v === 'number') return Number.isFinite(v) && v >= 0 ? Math.round(v * 100) / 100 : NaN;
  const t = v.replace(/[₹,\s]|rs\.?|inr/gi, '');
  if (t === '') return null;
  if (!/^\d+(\.\d+)?$/.test(t)) return NaN;
  return Math.round(Number(t) * 100) / 100;
}

function numberOrNull(v: Cell | undefined): number | null {
  if (v === null || v === undefined) return null;
  const n = typeof v === 'number' ? v : Number(String(v).trim());
  return Number.isFinite(n) ? n : NaN;
}

const stateFor = (issues: string[]): DraftState => (issues.length > 0 ? 'NEEDS_INPUT' : 'READY');

/** Column index per target (first column wins) and the variant columns in sheet order. */
function columns(sheet: ParsedSheet, mapping: Mapping) {
  const byTarget = new Map<string, number>();
  const variants: { label: string; index: number }[] = [];
  sheet.headers.forEach((h, index) => {
    const target = mapping[h];
    if (!target || target === 'ignore') return;
    if (target.startsWith('variant_price:')) variants.push({ label: variantLabel(target.slice('variant_price:'.length)), index });
    else if (!byTarget.has(target)) byTarget.set(target, index);
  });
  return { byTarget, variants };
}

export function variantLabel(raw: string): string {
  const t = raw.trim();
  if (/^\d+(\.\d+)?\s*ml$/i.test(t)) return t.replace(/\s*ml$/i, ' ml').toLowerCase();
  return t.charAt(0).toUpperCase() + t.slice(1);
}

const mlOf = (label: string): number | null => {
  const m = /^(\d+(?:\.\d+)?) ml$/.exec(label);
  return m ? Number(m[1]) : null;
};

// ---------------------------------------------------------------------------------------------------------------------
// Menu
// ---------------------------------------------------------------------------------------------------------------------

export interface MenuContext {
  categories: { id: string; name: string }[];
  taxClasses: { id: string; name: string; code: string }[];
  products: { id: string; name: string }[];
  createMissingCategories: boolean;
}

export function resolveCategory(name: string, cats: { id: string; name: string }[]): { id: string; name: string } | null {
  const n = norm(name);
  const strip = (s: string) => (s.endsWith('s') ? s.slice(0, -1) : s);
  return cats.find((c) => norm(c.name) === n) ?? cats.find((c) => strip(norm(c.name)) === strip(n)) ?? null;
}

export function resolveTaxClass(label: string, classes: { id: string; name: string; code: string }[]): { id: string } | null {
  const n = norm(label);
  if (!n) return null;
  const exact = classes.filter((c) => norm(c.code) === n || norm(c.name) === n);
  if (exact.length === 1) return exact[0];
  const starts = classes.filter((c) => norm(c.name).startsWith(n) || norm(c.code).startsWith(n));
  return starts.length === 1 ? starts[0] : null;
}

const FOOD: Record<string, string> = { veg: 'VEG', vegetarian: 'VEG', v: 'VEG', nonveg: 'NON_VEG', nonvegetarian: 'NON_VEG', nv: 'NON_VEG', egg: 'EGG', eggetarian: 'EGG', ovo: 'EGG' };
export function parseFoodType(v: string): string | null {
  const n = norm(v);
  return FOOD[n] ?? (['VEG', 'NON_VEG', 'EGG'].includes(v.trim().toUpperCase()) ? v.trim().toUpperCase() : null);
}

export interface MenuData {
  name: string;
  description?: string | null;
  price: number | null;
  priceRaw?: string;
  categoryName?: string | null;
  categoryId?: string | null;
  taxClassName?: string | null;
  taxClassId?: string | null;
  foodType?: string | null;
  foodTypeRaw?: string;
  variants: { name: string; price: number }[];
  variantErrors?: string[];
}

/** Issues of a product item. `earlierKeys` holds category|name keys of rows above (duplicate check). */
export function validateMenuData(d: MenuData, ctx: MenuContext, earlierKeys: Set<string>, creating: boolean): string[] {
  const issues: string[] = [];
  if (!d.name || d.name.trim().length === 0) issues.push('NAME_MISSING');
  if (d.priceRaw !== undefined && d.price === null) issues.push('NOT_A_NUMBER');
  else if (d.variantErrors && d.variantErrors.length > 0) issues.push('NOT_A_NUMBER');
  else if (d.price === null || d.price === undefined || Number.isNaN(d.price)) issues.push('PRICE_MISSING');
  if (creating && d.categoryName && !d.categoryId) {
    const found = resolveCategory(d.categoryName, ctx.categories);
    if (!found && !ctx.createMissingCategories) issues.push('UNKNOWN_CATEGORY');
  }
  if (d.taxClassName && !d.taxClassId && !resolveTaxClass(d.taxClassName, ctx.taxClasses)) issues.push('UNKNOWN_TAX_CLASS');
  if (d.foodTypeRaw !== undefined && !d.foodType) issues.push('FOOD_TYPE_INVALID');
  if (creating && earlierKeys.has(`${norm(d.categoryName ?? '')}|${norm(d.name ?? '')}`)) issues.push('DUPLICATE');
  return issues;
}

export function menuKey(d: Pick<MenuData, 'name' | 'categoryName'>): string {
  return `${norm(d.categoryName ?? '')}|${norm(d.name ?? '')}`;
}

export function buildMenuItems(sheet: ParsedSheet, mapping: Mapping, ctx: MenuContext): DraftItem[] {
  const { byTarget, variants } = columns(sheet, mapping);
  const at = (row: Cell[], t: string): Cell => (byTarget.has(t) ? row[byTarget.get(t)!] ?? null : null);
  const byName = new Map(ctx.products.map((p) => [norm(p.name), p]));
  const products: DraftItem[] = [];
  const newCategories = new Map<string, string>();
  const keys = new Set<string>();

  sheet.rows.forEach((row, i) => {
    const name = str(at(row, 'item_name'));
    const rowNumber = sheet.rowNumbers[i];
    const categoryName = str(at(row, 'category'));
    const rawPrice = at(row, 'price');
    const price = parseMoney(rawPrice);
    const data: MenuData = { name: name ?? '', price: null, variants: [] };
    const variantErrors: string[] = [];
    if (price !== null) {
      if (Number.isNaN(price)) data.priceRaw = String(rawPrice);
      else data.price = price;
    }
    const vs: { name: string; price: number }[] = [];
    for (const v of variants) {
      const p = parseMoney(row[v.index]);
      if (p === null) continue;
      if (Number.isNaN(p)) variantErrors.push(v.label);
      else vs.push({ name: v.label, price: p });
    }
    vs.sort((a, b) => (mlOf(a.name) ?? Infinity) - (mlOf(b.name) ?? Infinity));
    data.variants = vs;
    if (variantErrors.length > 0) data.variantErrors = variantErrors;
    if (data.price === null && data.priceRaw === undefined && vs.length > 0) data.price = vs[0].price;
    if (categoryName) {
      data.categoryName = categoryName;
      const cat = resolveCategory(categoryName, ctx.categories);
      if (cat) data.categoryId = cat.id;
    }
    const taxLabel = str(at(row, 'tax_class'));
    if (taxLabel) {
      data.taxClassName = taxLabel;
      const tc = resolveTaxClass(taxLabel, ctx.taxClasses);
      if (tc) data.taxClassId = tc.id;
    }
    const foodRaw = str(at(row, 'food_type'));
    if (foodRaw) {
      const ft = parseFoodType(foodRaw);
      if (ft) data.foodType = ft;
      else data.foodTypeRaw = foodRaw;
    }
    const description = str(at(row, 'description'));
    if (description) data.description = description;

    if (!name && row.every((c) => c === null)) return;
    const existing = name ? byName.get(norm(name)) : undefined;
    const creating = !existing;
    const issues = validateMenuData(data, ctx, keys, creating);
    if (name) keys.add(menuKey(data));
    if (creating && data.categoryName && !data.categoryId && ctx.createMissingCategories) {
      const k = norm(data.categoryName);
      if (!newCategories.has(k)) newCategories.set(k, data.categoryName);
    }
    products.push({
      row: rowNumber,
      entity: 'product',
      action: creating ? 'CREATE' : 'UPDATE',
      targetId: existing?.id ?? null,
      data: data as unknown as Record<string, unknown>,
      issues,
      state: stateFor(issues),
    });
  });

  const categoryItems: DraftItem[] = [...newCategories.values()].map((n) => ({
    row: null,
    entity: 'category' as const,
    action: 'CREATE' as const,
    targetId: null,
    data: { name: n },
    issues: n.trim().length < 2 ? ['NAME_TOO_SHORT'] : [],
    state: n.trim().length < 2 ? ('NEEDS_INPUT' as const) : ('READY' as const),
  }));
  return [...categoryItems, ...products];
}

// ---------------------------------------------------------------------------------------------------------------------
// Staff
// ---------------------------------------------------------------------------------------------------------------------

export interface StaffContext {
  personas: { id: string; key: string; name: string }[];
  outlets: { id: string; name: string }[];
  /** Lower-case usernames and e-mails that already exist. */
  usernames: Set<string>;
  emails: Set<string>;
  /** How many more users the plan allows; null = unlimited. */
  remainingUsers: number | null;
}

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function deriveUsername(name: string, email: string | null): string {
  const base = (email ? email.split('@')[0] : name).toLowerCase().replace(/[^a-z0-9]+/g, '');
  return base.length >= 3 ? base.slice(0, 30) : `${base}user`.slice(0, 30);
}

export function buildStaffItems(sheet: ParsedSheet, mapping: Mapping, ctx: StaffContext): DraftItem[] {
  const { byTarget } = columns(sheet, mapping);
  const at = (row: Cell[], t: string): Cell => (byTarget.has(t) ? row[byTarget.get(t)!] ?? null : null);
  const taken = new Set(ctx.usernames);
  const takenEmails = new Set(ctx.emails);
  const items: DraftItem[] = [];
  let remaining = ctx.remainingUsers;

  sheet.rows.forEach((row, i) => {
    if (row.every((c) => c === null)) return;
    const issues: string[] = [];
    const name = str(at(row, 'name'));
    const email = str(at(row, 'email'));
    const explicit = str(at(row, 'username'));
    if (!name && !explicit) issues.push('NAME_MISSING');
    let username = (explicit ?? deriveUsername(name ?? '', email)).toLowerCase().replace(/\s+/g, '');
    if (username.length < 3) issues.push('USERNAME_TOO_SHORT');
    if (taken.has(username)) {
      if (explicit) issues.push('DUPLICATE');
      else {
        let n = 2;
        while (taken.has(`${username}${n}`)) n++;
        username = `${username}${n}`;
      }
    }
    if (email) {
      if (!EMAIL_RE.test(email)) issues.push('EMAIL_INVALID');
      else if (takenEmails.has(email.toLowerCase())) issues.push('DUPLICATE');
    }
    const data: Record<string, unknown> = { name: name ?? username, username };
    if (email) data.email = email;
    const phone = str(at(row, 'phone'));
    if (phone) data.phone = phone.slice(0, 20);
    const personaLabel = str(at(row, 'persona'));
    if (personaLabel) {
      const p = ctx.personas.find((x) => norm(x.key) === norm(personaLabel) || norm(x.name) === norm(personaLabel));
      if (p) {
        data.personaId = p.id;
        data.personaName = p.name;
      } else {
        data.personaName = personaLabel;
        issues.push('UNKNOWN_PERSONA');
      }
    }
    const outletLabel = str(at(row, 'outlet'));
    if (outletLabel) {
      const o = ctx.outlets.find((x) => norm(x.name) === norm(outletLabel));
      if (o) {
        data.outletId = o.id;
        data.outletName = o.name;
      } else {
        data.outletName = outletLabel;
        issues.push('UNKNOWN_OUTLET');
      }
    }
    if (issues.length === 0 && remaining !== null) {
      if (remaining <= 0) issues.push('OVER_LIMIT');
      else remaining -= 1;
    }
    taken.add(username);
    if (email) takenEmails.add(email.toLowerCase());
    items.push({ row: sheet.rowNumbers[i], entity: 'user', action: 'CREATE', targetId: null, data, issues, state: stateFor(issues) });
  });
  return items;
}

export function validateStaffData(d: Record<string, unknown>, ctx: StaffContext, takenByOthers: Set<string>): string[] {
  const issues: string[] = [];
  const username = String(d.username ?? '');
  if (username.length < 3) issues.push('USERNAME_TOO_SHORT');
  if (ctx.usernames.has(username) || takenByOthers.has(username)) issues.push('DUPLICATE');
  if (d.email && !EMAIL_RE.test(String(d.email))) issues.push('EMAIL_INVALID');
  if (d.personaName && !d.personaId) issues.push('UNKNOWN_PERSONA');
  if (d.outletName && !d.outletId) issues.push('UNKNOWN_OUTLET');
  return issues;
}

// ---------------------------------------------------------------------------------------------------------------------
// Inventory items
// ---------------------------------------------------------------------------------------------------------------------

export interface StockItemExisting {
  id: string;
  name: string;
  sku: string | null;
  categoryName: string | null;
  baseUnit: 'ML' | 'G' | 'PC';
  packSize: number;
  packName: string;
  purchaseUnitName: string;
  purchaseUnitQty: number;
  costingMethod: 'WEIGHTED_AVERAGE' | 'FIFO';
  preferredVendorId: string | null;
  isLiquor: boolean;
  isKeg: boolean;
  shelfLifeDays: number | null;
}

export interface InventoryContext {
  items: StockItemExisting[];
}

const UNITS: Record<string, { unit: 'ML' | 'G' | 'PC'; factor: number }> = {
  ml: { unit: 'ML', factor: 1 }, l: { unit: 'ML', factor: 1000 }, ltr: { unit: 'ML', factor: 1000 }, litre: { unit: 'ML', factor: 1000 }, liter: { unit: 'ML', factor: 1000 },
  g: { unit: 'G', factor: 1 }, gm: { unit: 'G', factor: 1 }, gram: { unit: 'G', factor: 1 }, kg: { unit: 'G', factor: 1000 },
  pc: { unit: 'PC', factor: 1 }, pcs: { unit: 'PC', factor: 1 }, piece: { unit: 'PC', factor: 1 }, nos: { unit: 'PC', factor: 1 }, unit: { unit: 'PC', factor: 1 },
};

const yes = (v: string) => ['yes', 'y', 'true', '1', 'liquor'].includes(v.trim().toLowerCase());

export function buildInventoryItems(sheet: ParsedSheet, mapping: Mapping, ctx: InventoryContext): DraftItem[] {
  const { byTarget } = columns(sheet, mapping);
  const at = (row: Cell[], t: string): Cell => (byTarget.has(t) ? row[byTarget.get(t)!] ?? null : null);
  const existing = new Map(ctx.items.map((i) => [norm(i.name), i]));
  const seen = new Set<string>();
  const out: DraftItem[] = [];
  sheet.rows.forEach((row, i) => {
    if (row.every((c) => c === null)) return;
    const issues: string[] = [];
    const name = str(at(row, 'item_name'));
    if (!name) issues.push('NAME_MISSING');
    const found = name ? existing.get(norm(name)) : undefined;
    const unitLabel = str(at(row, 'base_unit'));
    let unit: 'ML' | 'G' | 'PC' = found?.baseUnit ?? 'PC';
    let factor = 1;
    if (unitLabel) {
      const u = UNITS[unitLabel.toLowerCase()];
      if (u) {
        unit = u.unit;
        factor = u.factor;
      } else issues.push('UNKNOWN_UNIT');
    }
    const sizeRaw = numberOrNull(at(row, 'pack_size'));
    const qtyRaw = numberOrNull(at(row, 'purchase_unit_qty'));
    if ((sizeRaw !== null && (Number.isNaN(sizeRaw) || sizeRaw <= 0)) || (qtyRaw !== null && (Number.isNaN(qtyRaw) || qtyRaw <= 0))) issues.push('NOT_A_NUMBER');
    const data: Record<string, unknown> = {
      name: name ?? '',
      sku: str(at(row, 'sku')) ?? found?.sku ?? undefined,
      categoryName: str(at(row, 'category')) ?? found?.categoryName ?? undefined,
      baseUnit: unit,
      packSize: sizeRaw !== null && !Number.isNaN(sizeRaw) ? sizeRaw * factor : found?.packSize ?? factor,
      packName: str(at(row, 'pack_name'))?.slice(0, 20) ?? found?.packName ?? unitLabel?.slice(0, 20) ?? 'pc',
      purchaseUnitName: str(at(row, 'purchase_unit'))?.slice(0, 40) ?? found?.purchaseUnitName ?? 'Unit',
      purchaseUnitQty: qtyRaw !== null && !Number.isNaN(qtyRaw) ? qtyRaw : found?.purchaseUnitQty ?? 1,
      costingMethod: found?.costingMethod ?? 'WEIGHTED_AVERAGE',
      isLiquor: str(at(row, 'is_liquor')) ? yes(str(at(row, 'is_liquor'))!) : found?.isLiquor ?? false,
      isKeg: found?.isKeg ?? false,
      preferredVendorId: found?.preferredVendorId ?? null,
      shelfLifeDays: found?.shelfLifeDays ?? null,
    };
    const key = norm(name ?? '');
    if (name && seen.has(key)) issues.push('DUPLICATE');
    if (name) seen.add(key);
    out.push({ row: sheet.rowNumbers[i], entity: 'stockItem', action: found ? 'UPDATE' : 'CREATE', targetId: found?.id ?? null, data, issues, state: stateFor(issues) });
  });
  return out;
}

export function validateInventoryData(d: Record<string, unknown>): string[] {
  const issues: string[] = [];
  if (!String(d.name ?? '').trim()) issues.push('NAME_MISSING');
  for (const k of ['packSize', 'purchaseUnitQty']) if (!(Number(d[k]) > 0)) issues.push('NOT_A_NUMBER');
  if (!['ML', 'G', 'PC'].includes(String(d.baseUnit))) issues.push('UNKNOWN_UNIT');
  return issues;
}

// ---------------------------------------------------------------------------------------------------------------------
// Vendors
// ---------------------------------------------------------------------------------------------------------------------

export interface VendorExisting {
  id: string;
  name: string;
  contactName: string | null;
  phone: string | null;
  email: string | null;
  gstin: string | null;
  address: string | null;
  paymentTermsDays: number;
  isActive: boolean;
}

export interface VendorContext {
  vendors: VendorExisting[];
}

const GSTIN_RE = /^[0-9]{2}[A-Z0-9]{13}$/;

export function validateVendorData(d: Record<string, unknown>): string[] {
  const issues: string[] = [];
  if (!String(d.name ?? '').trim()) issues.push('NAME_MISSING');
  if (d.gstin && !GSTIN_RE.test(String(d.gstin))) issues.push('GSTIN_INVALID');
  if (d.email && !EMAIL_RE.test(String(d.email))) issues.push('EMAIL_INVALID');
  const t = d.paymentTermsDays;
  if (t !== undefined && t !== null && !(Number.isInteger(t) && (t as number) >= 0 && (t as number) <= 365)) issues.push('NOT_A_NUMBER');
  return issues;
}

export function buildVendorItems(sheet: ParsedSheet, mapping: Mapping, ctx: VendorContext): DraftItem[] {
  const { byTarget } = columns(sheet, mapping);
  const at = (row: Cell[], t: string): Cell => (byTarget.has(t) ? row[byTarget.get(t)!] ?? null : null);
  const existing = new Map(ctx.vendors.map((v) => [norm(v.name), v]));
  const seen = new Set<string>();
  const out: DraftItem[] = [];
  sheet.rows.forEach((row, i) => {
    if (row.every((c) => c === null)) return;
    const name = str(at(row, 'name'));
    const found = name ? existing.get(norm(name)) : undefined;
    const termsRaw = numberOrNull(at(row, 'payment_terms_days'));
    const data: Record<string, unknown> = {
      name: name ?? '',
      contactName: str(at(row, 'contact_name')) ?? found?.contactName ?? null,
      phone: str(at(row, 'phone'))?.slice(0, 40) ?? found?.phone ?? null,
      email: str(at(row, 'email')) ?? found?.email ?? null,
      gstin: str(at(row, 'gstin'))?.toUpperCase() ?? found?.gstin ?? null,
      address: str(at(row, 'address'))?.slice(0, 300) ?? found?.address ?? null,
      paymentTermsDays: termsRaw === null ? found?.paymentTermsDays ?? 30 : Number.isNaN(termsRaw) ? 'x' : termsRaw,
      isActive: found?.isActive ?? true,
    };
    const issues = validateVendorData(data);
    const key = norm(name ?? '');
    if (name && seen.has(key)) issues.push('DUPLICATE');
    if (name) seen.add(key);
    out.push({ row: sheet.rowNumbers[i], entity: 'vendor', action: found ? 'UPDATE' : 'CREATE', targetId: found?.id ?? null, data, issues, state: stateFor(issues) });
  });
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------
// Price rule
// ---------------------------------------------------------------------------------------------------------------------

export interface PriceRuleContext {
  categories: { id: string; name: string }[];
  products: { id: string; name: string }[];
}

export interface PriceRuleInput {
  name?: string;
  percentOff?: number;
  categoryNames?: string[];
  productNames?: string[];
  days?: number[];
  startTime?: string;
  endTime?: string;
  outletScope?: string;
}

const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d$/;

export function validatePriceRuleData(d: Record<string, unknown>): string[] {
  const issues: string[] = [];
  const pct = Number(d.percentOff);
  if (!(pct >= 0.01 && pct <= 100)) issues.push('PERCENT_INVALID');
  if (!TIME_RE.test(String(d.startTime)) || !TIME_RE.test(String(d.endTime))) issues.push('TIME_INVALID');
  else if (d.startTime === d.endTime) issues.push('TIME_WINDOW_EMPTY');
  const days = Array.isArray(d.days) ? (d.days as number[]) : [];
  if (days.length === 0 || days.some((x) => !Number.isInteger(x) || x < 0 || x > 6)) issues.push('DAYS_INVALID');
  const cats = Array.isArray(d.categoryIds) ? d.categoryIds : [];
  const prods = Array.isArray(d.productIds) ? d.productIds : [];
  if (cats.length + prods.length === 0) issues.push('UNKNOWN_CATEGORY');
  return issues;
}

export function buildPriceRuleItem(input: PriceRuleInput, ctx: PriceRuleContext): DraftItem {
  const categoryIds: string[] = [];
  const productIds: string[] = [];
  const unresolved: string[] = [];
  for (const term of [...(input.categoryNames ?? []), ...(input.productNames ?? [])]) {
    const cat = resolveCategory(term, ctx.categories);
    if (cat) {
      if (!categoryIds.includes(cat.id)) categoryIds.push(cat.id);
      continue;
    }
    const n = norm(term);
    const matches = ctx.products.filter((p) => norm(p.name).includes(n));
    if (matches.length > 0 && n.length >= 3) {
      for (const p of matches) if (!productIds.includes(p.id)) productIds.push(p.id);
    } else {
      unresolved.push(term);
    }
  }
  const data: Record<string, unknown> = {
    name: (input.name ?? 'Price rule').slice(0, 80),
    percentOff: input.percentOff,
    categoryIds,
    productIds: productIds.slice(0, 500),
    categoryNames: input.categoryNames ?? [],
    unresolved,
    days: input.days && input.days.length > 0 ? input.days : [0, 1, 2, 3, 4, 5, 6],
    startTime: input.startTime,
    endTime: input.endTime,
    outletScope: input.outletScope === 'ALL' ? 'ALL' : 'CURRENT',
  };
  const issues = validatePriceRuleData(data);
  return { row: null, entity: 'priceRule', action: 'CREATE', targetId: null, data, issues, state: stateFor(issues) };
}

// ---------------------------------------------------------------------------------------------------------------------
// Summary
// ---------------------------------------------------------------------------------------------------------------------

export interface ItemLike {
  entity: string;
  action: string;
  state: string;
}

/** New / Update / Needs input over the main entity (products, users, stock items, vendors, rules; not helper categories). */
export function summarize(items: ItemLike[]): { new: number; update: number; needsInput: number } {
  const main = items.filter((i) => i.entity !== 'category');
  return {
    new: main.filter((i) => i.action === 'CREATE' && i.state === 'READY').length,
    update: main.filter((i) => i.action === 'UPDATE' && i.state === 'READY').length,
    needsInput: main.filter((i) => i.state === 'NEEDS_INPUT').length,
  };
}
