import { Prisma } from '@prisma/client';
import { userName, cost6, money2, qty3, ymd } from '../inventory/inventory-views';
import { BatchRow, IndentRow, ItemRow, RecipeRow } from './supply.repository';

type Dec = Prisma.Decimal;

export interface OutletRef {
  id: string;
  name: string;
  code: string;
}

export interface IndentSummary {
  id: string;
  number: string;
  status: string;
  fromOutlet: OutletRef;
  toOutlet: OutletRef;
  toLocation: { id: string; name: string | null };
  fromLocation: { id: string; name: string | null } | null;
  /** "YYYY-MM-DD" */
  neededBy: string;
  note: string | null;
  rejectReason: string | null;
  isFranchise: boolean;
  supplyInvoiceNo: string | null;
  /** Franchise supplies: the invoice total (2 dp) once received, else null. */
  total: string | null;
  lineCount: number;
  createdBy: { id: string; name: string | null };
  createdAt: string;
  submittedAt: string | null;
  acceptedAt: string | null;
  dispatchedAt: string | null;
  receivedAt: string | null;
}

export interface IndentLineView {
  id: string;
  stockItemId: string;
  name: string;
  /** Lower-case base unit: "g", "ml", "pc". */
  unit: string;
  qtyRequested: string;
  qtyApproved: string | null;
  qtyDispatched: string | null;
  qtyReceived: string | null;
  /** qtyDispatched - qtyReceived once received, else null. */
  qtyShort: string | null;
  /** Supplier's cost per base unit (6 dp). Null for the franchise requester, who only sees the price. */
  unitCost: string | null;
  /** Billed price per base unit (6 dp), franchise indents after dispatch. */
  unitPrice: string | null;
  gstPercent: string | null;
  shortReason: string | null;
  note: string | null;
  /** On hand at the supplier (at `fromLocation` once dispatched, else the whole outlet). Null for the requester. */
  onHandFrom: string | null;
  /** On hand at the receiving location. */
  onHandTo: string;
}

export interface IndentDetail extends IndentSummary {
  subtotal: string | null;
  cgst: string | null;
  sgst: string | null;
  igst: string | null;
  lines: IndentLineView[];
}

export interface Lookups {
  outlets: Map<string, OutletRef>;
  locations: Map<string, string>;
  users: Map<string, string | null>;
}

const iso = (d: Date | null): string | null => (d ? d.toISOString() : null);
const unitOf = (item: ItemRow): string => item.baseUnit.toLowerCase();
const outletRef = (m: Map<string, OutletRef>, id: string): OutletRef => m.get(id) ?? { id, name: '', code: '' };

export function indentSummary(row: IndentRow, lk: Lookups): IndentSummary {
  return {
    id: row.id,
    number: row.number,
    status: row.status,
    fromOutlet: outletRef(lk.outlets, row.fromOutletId),
    toOutlet: outletRef(lk.outlets, row.toOutletId),
    toLocation: { id: row.toLocationId, name: lk.locations.get(row.toLocationId) ?? null },
    fromLocation: row.fromLocationId ? { id: row.fromLocationId, name: lk.locations.get(row.fromLocationId) ?? null } : null,
    neededBy: ymd(row.neededBy),
    note: row.note,
    rejectReason: row.rejectReason,
    isFranchise: row.isFranchise,
    supplyInvoiceNo: row.supplyInvoiceNo,
    total: row.total ? money2(row.total) : null,
    lineCount: row.lines.length,
    createdBy: { id: row.createdById, name: lk.users.get(row.createdById) ?? null },
    createdAt: row.createdAt.toISOString(),
    submittedAt: iso(row.submittedAt),
    acceptedAt: iso(row.acceptedAt),
    dispatchedAt: iso(row.dispatchedAt),
    receivedAt: iso(row.receivedAt),
  };
}

export interface DetailOptions {
  items: Map<string, ItemRow>;
  /** Keyed by stock item id; null hides the supplier's stock (requester side). */
  onHandFrom: Map<string, Dec> | null;
  onHandTo: Map<string, Dec>;
  /** Franchise requester: the supplier's cost is not shown. */
  hideCost: boolean;
}

export function indentDetail(row: IndentRow, lk: Lookups, o: DetailOptions): IndentDetail {
  const zero = new Prisma.Decimal(0);
  return {
    ...indentSummary(row, lk),
    subtotal: row.subtotal ? money2(row.subtotal) : null,
    cgst: row.cgst ? money2(row.cgst) : null,
    sgst: row.sgst ? money2(row.sgst) : null,
    igst: row.igst ? money2(row.igst) : null,
    lines: row.lines.map((l): IndentLineView => {
      const item = o.items.get(l.stockItemId);
      return {
        id: l.id,
        stockItemId: l.stockItemId,
        name: item?.name ?? '',
        unit: item ? unitOf(item) : '',
        qtyRequested: qty3(l.qtyRequested),
        qtyApproved: l.qtyApproved ? qty3(l.qtyApproved) : null,
        qtyDispatched: l.qtyDispatched ? qty3(l.qtyDispatched) : null,
        qtyReceived: l.qtyReceived ? qty3(l.qtyReceived) : null,
        qtyShort: l.qtyReceived && l.qtyDispatched ? qty3(l.qtyDispatched.minus(l.qtyReceived)) : null,
        unitCost: l.unitCost && !o.hideCost ? cost6(l.unitCost) : null,
        unitPrice: l.unitPrice ? cost6(l.unitPrice) : null,
        gstPercent: l.gstPercent ? l.gstPercent.toFixed(2) : null,
        shortReason: l.shortReason,
        note: l.note,
        onHandFrom: o.onHandFrom ? qty3(o.onHandFrom.get(l.stockItemId) ?? zero) : null,
        onHandTo: qty3(o.onHandTo.get(l.stockItemId) ?? zero),
      };
    }),
  };
}

export interface PickListRow {
  stockItemId: string;
  name: string;
  unit: string;
  qty: string;
  onHand: string;
  indents: number;
}

export interface RecipeView {
  id: string;
  outputStockItemId: string;
  outputName: string;
  unit: string;
  outputQty: string;
  note: string | null;
  active: boolean;
  /** Cost of one batch from the inputs' current average cost (2 dp), and per output unit (6 dp). */
  batchCost: string;
  unitCost: string;
  lines: { id: string; stockItemId: string; name: string; unit: string; qty: string; unitCost: string }[];
}

export function recipeView(row: RecipeRow, items: Map<string, ItemRow>): RecipeView {
  const out = items.get(row.outputStockItemId);
  const lines = row.lines.map((l) => {
    const item = items.get(l.stockItemId);
    return {
      id: l.id,
      stockItemId: l.stockItemId,
      name: item?.name ?? '',
      unit: item ? unitOf(item) : '',
      qty: qty3(l.qty),
      unitCost: cost6(item?.avgCost ?? new Prisma.Decimal(0)),
      raw: l.qty.mul(item?.avgCost ?? 0),
    };
  });
  const total = lines.reduce((a, l) => a.plus(l.raw), new Prisma.Decimal(0));
  return {
    id: row.id,
    outputStockItemId: row.outputStockItemId,
    outputName: out?.name ?? '',
    unit: out ? unitOf(out) : '',
    outputQty: qty3(row.outputQty),
    note: row.note,
    active: row.active,
    batchCost: money2(total),
    unitCost: cost6(row.outputQty.gt(0) ? total.div(row.outputQty) : new Prisma.Decimal(0)),
    lines: lines.map(({ raw: _raw, ...rest }) => rest),
  };
}

export interface BatchView {
  id: string;
  number: string;
  recipeId: string;
  outputStockItemId: string | null;
  outputName: string;
  unit: string;
  locationId: string;
  locationName: string | null;
  multiplier: string;
  outputQty: string;
  inputs: { stockItemId: string; name: string; qty: string; unitCost: string; cost: string }[];
  totalCost: string;
  unitCost: string;
  note: string | null;
  createdBy: { id: string; name: string | null };
  createdAt: string;
}

interface StoredInput {
  stockItemId: string;
  name: string;
  qty: string;
  unitCost: string;
  cost: string;
}

export function batchView(
  row: BatchRow,
  o: { recipes: Map<string, RecipeRow>; items: Map<string, ItemRow>; locations: Map<string, string>; users: Map<string, string | null> },
): BatchView {
  const recipe = o.recipes.get(row.recipeId);
  const out = recipe ? o.items.get(recipe.outputStockItemId) : undefined;
  const stored = Array.isArray(row.inputs) ? (row.inputs as unknown as StoredInput[]) : [];
  return {
    id: row.id,
    number: row.number,
    recipeId: row.recipeId,
    outputStockItemId: recipe?.outputStockItemId ?? null,
    outputName: out?.name ?? '',
    unit: out ? unitOf(out) : '',
    locationId: row.locationId,
    locationName: o.locations.get(row.locationId) ?? null,
    multiplier: row.multiplier.toFixed(3),
    outputQty: qty3(row.outputQty),
    inputs: stored.map((i) => ({
      stockItemId: i.stockItemId,
      name: i.name,
      qty: i.qty,
      unitCost: i.unitCost,
      cost: i.cost,
    })),
    totalCost: money2(row.totalCost),
    unitCost: cost6(row.unitCost),
    note: row.note,
    createdBy: { id: row.createdById, name: o.users.get(row.createdById) ?? null },
    createdAt: row.createdAt.toISOString(),
  };
}

export { userName };
