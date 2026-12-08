import {
  InventoryContext,
  MenuContext,
  MenuData,
  PriceRuleContext,
  StaffContext,
  VendorContext,
  menuKey,
  norm,
  resolveCategory,
  resolveTaxClass,
  validateInventoryData,
  validateMenuData,
  validatePriceRuleData,
  validateStaffData,
  validateVendorData,
} from './change-set-builder';

/** Re-validation of a whole change set after an edit (duplicates and plan limits depend on the other rows). */

export interface ItemRow {
  id: string;
  row: number | null;
  entity: string;
  action: string;
  targetId: string | null;
  data: Record<string, unknown>;
  issues: string[];
  state: string;
}

export interface Revalidated {
  id: string;
  data: Record<string, unknown>;
  issues: string[];
  state: 'READY' | 'NEEDS_INPUT' | 'SKIPPED';
}

export type SetContext =
  | { kind: 'MENU'; ctx: MenuContext }
  | { kind: 'STAFF'; ctx: StaffContext }
  | { kind: 'INVENTORY_ITEMS'; ctx: InventoryContext }
  | { kind: 'VENDORS'; ctx: VendorContext }
  | { kind: 'PRICE_RULE'; ctx: PriceRuleContext };

const byRow = (a: ItemRow, b: ItemRow) => (a.row ?? Infinity) - (b.row ?? Infinity);
const stateFor = (issues: string[]) => (issues.length > 0 ? ('NEEDS_INPUT' as const) : ('READY' as const));

/** Items that are not NEW/APPLIED/UNDONE are re-checked; helper category items are left as they are. */
export function revalidate(sc: SetContext, items: ItemRow[]): Revalidated[] {
  const out: Revalidated[] = [];
  const live = items.filter((i) => i.entity !== 'category').sort(byRow);
  const skipped = (i: ItemRow): Revalidated => ({ id: i.id, data: i.data, issues: i.issues, state: 'SKIPPED' });

  if (sc.kind === 'MENU') {
    const keys = new Set<string>();
    for (const i of live) {
      if (i.action === 'SKIP') {
        out.push(skipped(i));
        continue;
      }
      const d = { ...(i.data as unknown as MenuData) };
      if (d.categoryName && !d.categoryId) d.categoryId = resolveCategory(d.categoryName, sc.ctx.categories)?.id ?? null;
      if (d.taxClassName && !d.taxClassId) d.taxClassId = resolveTaxClass(d.taxClassName, sc.ctx.taxClasses)?.id ?? null;
      const creating = i.action === 'CREATE';
      const issues = validateMenuData(d, sc.ctx, keys, creating);
      keys.add(menuKey(d));
      out.push({ id: i.id, data: d as unknown as Record<string, unknown>, issues, state: stateFor(issues) });
    }
    return out;
  }

  if (sc.kind === 'STAFF') {
    const taken = new Set<string>();
    let remaining = sc.ctx.remainingUsers;
    for (const i of live) {
      if (i.action === 'SKIP') {
        out.push(skipped(i));
        continue;
      }
      const d = { ...i.data };
      if (d.personaName && !d.personaId) {
        const p = sc.ctx.personas.find((x) => norm(x.key) === norm(String(d.personaName)) || norm(x.name) === norm(String(d.personaName)));
        if (p) d.personaId = p.id;
      }
      if (d.outletName && !d.outletId) {
        const o = sc.ctx.outlets.find((x) => norm(x.name) === norm(String(d.outletName)));
        if (o) d.outletId = o.id;
      }
      const issues = validateStaffData(d, sc.ctx, taken);
      taken.add(String(d.username));
      if (issues.length === 0 && remaining !== null) {
        if (remaining <= 0) issues.push('OVER_LIMIT');
        else remaining -= 1;
      }
      out.push({ id: i.id, data: d, issues, state: stateFor(issues) });
    }
    return out;
  }

  if (sc.kind === 'PRICE_RULE') {
    for (const i of live) {
      if (i.action === 'SKIP') out.push(skipped(i));
      else {
        const issues = validatePriceRuleData(i.data);
        out.push({ id: i.id, data: i.data, issues, state: stateFor(issues) });
      }
    }
    return out;
  }

  // INVENTORY_ITEMS and VENDORS: validator plus duplicate names in the set.
  const seen = new Set<string>();
  for (const i of live) {
    if (i.action === 'SKIP') {
      out.push(skipped(i));
      continue;
    }
    const issues = sc.kind === 'VENDORS' ? validateVendorData(i.data) : validateInventoryData(i.data);
    const key = norm(String(i.data.name ?? ''));
    if (key && seen.has(key)) issues.push('DUPLICATE');
    if (key) seen.add(key);
    out.push({ id: i.id, data: i.data, issues, state: stateFor(issues) });
  }
  return out;
}
