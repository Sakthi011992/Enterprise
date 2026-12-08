/** Deterministic column mapping by header synonyms. Used by the Mock provider and as the fallback for real answers. */

export type MappingKind = 'MENU' | 'STAFF' | 'INVENTORY_ITEMS' | 'VENDORS';
export type Confidence = 'HIGH' | 'CHECK' | 'LOW';

export interface MappingSuggestion {
  header: string;
  target: string | null;
  confidence: Confidence;
}

export const MAPPING_KINDS: MappingKind[] = ['MENU', 'STAFF', 'INVENTORY_ITEMS', 'VENDORS'];

/** Fixed targets per kind (`variant_price:<label>` is open-ended and handled by isValidTarget). */
export const TARGETS: Record<MappingKind, string[]> = {
  MENU: ['item_name', 'category', 'price', 'tax_class', 'food_type', 'description', 'sku', 'ignore'],
  STAFF: ['name', 'username', 'phone', 'email', 'persona', 'outlet', 'ignore'],
  INVENTORY_ITEMS: ['item_name', 'sku', 'category', 'base_unit', 'pack_size', 'pack_name', 'purchase_unit', 'purchase_unit_qty', 'is_liquor', 'ignore'],
  VENDORS: ['name', 'contact_name', 'phone', 'email', 'gstin', 'address', 'payment_terms_days', 'ignore'],
};

export function isValidTarget(kind: MappingKind, target: string): boolean {
  if (TARGETS[kind].includes(target)) return true;
  return kind === 'MENU' && /^variant_price:.{1,40}$/.test(target);
}

export function normHeader(h: string): string {
  return h.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
}

/** headerSignature = sorted lowercased trimmed headers joined by '|'. */
export function headerSignature(headers: string[]): string {
  return headers.map((h) => h.trim().toLowerCase()).sort().join('|');
}

type Rule = { names: string[]; target: string; confidence: Confidence };

const MENU_RULES: Rule[] = [
  { names: ['item name', 'item', 'name', 'product', 'product name', 'dish', 'dish name', 'menu item'], target: 'item_name', confidence: 'HIGH' },
  { names: ['category', 'cat', 'group', 'section', 'item category'], target: 'category', confidence: 'HIGH' },
  { names: ['rate', 'price', 'mrp', 'selling price', 'amount', 'cost'], target: 'price', confidence: 'HIGH' },
  { names: ['btl rate', 'bottle rate', 'btl', 'bottle', 'btl price', 'bottle price'], target: 'variant_price:bottle', confidence: 'CHECK' },
  { names: ['pitcher', 'pitcher rate', 'pitcher price'], target: 'variant_price:pitcher', confidence: 'CHECK' },
  { names: ['veg non veg', 'veg nonveg', 'food type', 'veg', 'type', 'veg or non veg'], target: 'food_type', confidence: 'HIGH' },
  { names: ['tax', 'tax class', 'gst', 'tax type', 'tax category'], target: 'tax_class', confidence: 'HIGH' },
  { names: ['description', 'desc', 'details'], target: 'description', confidence: 'HIGH' },
  { names: ['sku', 'code', 'item code'], target: 'sku', confidence: 'HIGH' },
];

const STAFF_RULES: Rule[] = [
  { names: ['name', 'staff name', 'employee', 'employee name', 'full name'], target: 'name', confidence: 'HIGH' },
  { names: ['username', 'user name', 'login', 'user id'], target: 'username', confidence: 'HIGH' },
  { names: ['phone', 'mobile', 'mobile no', 'phone number', 'contact'], target: 'phone', confidence: 'HIGH' },
  { names: ['email', 'e mail', 'email id', 'mail'], target: 'email', confidence: 'HIGH' },
  { names: ['persona', 'role', 'designation', 'position', 'job title'], target: 'persona', confidence: 'CHECK' },
  { names: ['outlet', 'branch', 'location', 'store'], target: 'outlet', confidence: 'CHECK' },
];

const INVENTORY_RULES: Rule[] = [
  { names: ['item name', 'item', 'name', 'stock item', 'product', 'material'], target: 'item_name', confidence: 'HIGH' },
  { names: ['sku', 'code', 'item code'], target: 'sku', confidence: 'HIGH' },
  { names: ['category', 'group', 'cat'], target: 'category', confidence: 'HIGH' },
  { names: ['unit', 'base unit', 'uom'], target: 'base_unit', confidence: 'CHECK' },
  { names: ['pack size', 'size', 'pack qty'], target: 'pack_size', confidence: 'CHECK' },
  { names: ['pack', 'pack name', 'pack type'], target: 'pack_name', confidence: 'CHECK' },
  { names: ['purchase unit', 'buy unit', 'purchase uom'], target: 'purchase_unit', confidence: 'CHECK' },
  { names: ['purchase qty', 'purchase unit qty', 'units per purchase'], target: 'purchase_unit_qty', confidence: 'CHECK' },
  { names: ['liquor', 'is liquor', 'alcohol'], target: 'is_liquor', confidence: 'CHECK' },
];

const VENDOR_RULES: Rule[] = [
  { names: ['name', 'vendor', 'vendor name', 'supplier', 'supplier name', 'company'], target: 'name', confidence: 'HIGH' },
  { names: ['contact', 'contact name', 'contact person', 'person'], target: 'contact_name', confidence: 'CHECK' },
  { names: ['phone', 'mobile', 'phone number', 'mobile no'], target: 'phone', confidence: 'HIGH' },
  { names: ['email', 'e mail', 'email id'], target: 'email', confidence: 'HIGH' },
  { names: ['gstin', 'gst no', 'gst number', 'gst'], target: 'gstin', confidence: 'HIGH' },
  { names: ['address', 'location'], target: 'address', confidence: 'HIGH' },
  { names: ['payment terms', 'terms', 'credit days', 'payment days'], target: 'payment_terms_days', confidence: 'CHECK' },
];

const RULES: Record<MappingKind, Rule[]> = { MENU: MENU_RULES, STAFF: STAFF_RULES, INVENTORY_ITEMS: INVENTORY_RULES, VENDORS: VENDOR_RULES };

/** Maps one header. Unknown headers get `target: null`, LOW. */
export function suggestHeader(kind: MappingKind, header: string): MappingSuggestion {
  const n = normHeader(header);
  if (kind === 'MENU') {
    const ml = /^(\d+(?:\.\d+)?)\s*ml$/.exec(n.replace(/(\d)\s+ml/, '$1ml'));
    if (ml) return { header, target: `variant_price:${ml[1]} ml`, confidence: 'HIGH' };
  }
  for (const rule of RULES[kind]) {
    if (rule.names.includes(n)) return { header, target: rule.target, confidence: rule.confidence };
  }
  return { header, target: null, confidence: 'LOW' };
}

export function suggestMapping(kind: MappingKind, headers: string[]): MappingSuggestion[] {
  const used = new Set<string>();
  return headers.map((h) => {
    const s = suggestHeader(kind, h);
    // A second column for a single-valued target is only a guess.
    if (s.target && !s.target.startsWith('variant_price:') && s.target !== 'ignore') {
      if (used.has(s.target)) return { header: h, target: null, confidence: 'LOW' as Confidence };
      used.add(s.target);
    }
    return s;
  });
}
