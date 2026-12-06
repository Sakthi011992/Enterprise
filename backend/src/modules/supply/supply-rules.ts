import { OutletOwnership, Prisma } from '@prisma/client';
import { gstSplit } from '../multi-outlet/multi-outlet-math';

// Pure supply rules (PLAN 2.5 and D-6 / D-7 / D-9). No I/O.

type Dec = Prisma.Decimal;
const ZERO = new Prisma.Decimal(0);

/** GST state code of an outlet: its own `stateCode`, else the first two digits of its GSTIN, else null. */
export function stateCodeOf(outlet: { stateCode: string | null; gstin: string | null }): string | null {
  const own = outlet.stateCode?.trim();
  if (own) return own;
  const m = /^(\d{2})/.exec((outlet.gstin ?? '').trim());
  return m ? m[1] : null;
}

/**
 * D-7: liquor never goes to a franchise, and between company outlets only when the tenant allows it
 * (`MultiOutletConfig.allowLiquorInterOutlet`). `toOwnership` is the requester's ownership.
 */
export function liquorBlocked(isLiquor: boolean, toOwnership: OutletOwnership, allowLiquorInterOutlet: boolean): boolean {
  if (!isLiquor) return false;
  if (toOwnership === 'FRANCHISE') return true;
  return !allowLiquorInterOutlet;
}

export interface BillLineInput {
  qtyReceived: Dec;
  unitPrice: Dec;
  gstPercent: Dec;
}

export interface BilledLine {
  price: Dec;
  cgst: Dec;
  sgst: Dec;
  igst: Dec;
  total: Dec;
}

export interface Bill {
  lines: BilledLine[];
  subtotal: Dec;
  cgst: Dec;
  sgst: Dec;
  igst: Dec;
  total: Dec;
}

/**
 * Supply invoice of a franchise indent (D-6): billed on the RECEIVED quantity. Per line, `price` is
 * qty x unitPrice rounded to 2 dp and GST is computed and split per line (`gstSplit`: CGST+SGST when the
 * franchisee is in the franchisor's state, else IGST); the invoice is the sum of its lines.
 * 20 x 180 x 1.10 = 3,960 + CGST 99 + SGST 99 = 4,158.
 */
export function billIndent(lines: BillLineInput[], fromState: string, toState: string | null): Bill {
  const out: Bill = { lines: [], subtotal: ZERO, cgst: ZERO, sgst: ZERO, igst: ZERO, total: ZERO };
  for (const l of lines) {
    const price = l.qtyReceived.mul(l.unitPrice).toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP);
    const g = gstSplit(price, l.gstPercent, fromState, toState);
    const total = price.add(g.cgst).add(g.sgst).add(g.igst);
    out.lines.push({ price, cgst: g.cgst, sgst: g.sgst, igst: g.igst, total });
    out.subtotal = out.subtotal.add(price);
    out.cgst = out.cgst.add(g.cgst);
    out.sgst = out.sgst.add(g.sgst);
    out.igst = out.igst.add(g.igst);
    out.total = out.total.add(total);
  }
  return out;
}

/** Totals of a recipe-less production: what a batch of `multiplier` consumes, 3 dp. */
export function scaleRecipe(lines: { stockItemId: string; qty: Dec }[], multiplier: Dec): { stockItemId: string; qty: Dec }[] {
  return lines.map((l) => ({ stockItemId: l.stockItemId, qty: l.qty.mul(multiplier).toDecimalPlaces(3, Prisma.Decimal.ROUND_HALF_UP) }));
}
