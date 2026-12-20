/**
 * GST summary for a month, built from the tax snapshot on each bill line
 * (`OrderItem.taxBreakdown`). Pure functions so the maths is tested without a
 * database. Liquor is under state VAT, not GST, so it is kept apart.
 */

export interface GstLineFact {
  /** Line total including tax, rupees. */
  lineTotal: number;
  /** Tax on the line, rupees. */
  taxAmount: number;
  /** The `taxBreakdown` JSON from the line, or null when it has none. */
  breakdown: unknown;
}

export interface GstRateRow {
  key: string;
  name: string;
  rate: number;
  isLiquor: boolean;
  taxable: number;
  cgst: number;
  sgst: number;
  igst: number;
  /** VAT, cess or anything that is not CGST / SGST / IGST. */
  other: number;
  totalTax: number;
  lines: number;
}

export interface GstSummary {
  rows: GstRateRow[];
  totals: {
    taxable: number;
    outputGst: number;
    cgst: number;
    sgst: number;
    igst: number;
    /** Liquor VAT (state tax, not GST) and its taxable value. */
    nonGstTax: number;
    nonGstTaxable: number;
    /** Tax on non-liquor lines that is not split into CGST / SGST / IGST (older bills, cess). */
    unsplitTax: number;
  };
  /** Lines sold with no tax class snapshot. */
  linesWithoutTax: number;
}

const r2 = (v: number) => Math.round(v * 100) / 100;
const num = (v: unknown) => {
  const n = typeof v === 'number' ? v : Number.parseFloat(String(v ?? ''));
  return Number.isFinite(n) ? n : 0;
};

interface Snapshot {
  code?: string;
  name?: string;
  rate?: unknown;
  isLiquor?: boolean;
}

/** Groups bill lines by tax class and sums taxable value and each tax part. */
export function gstSummary(lines: GstLineFact[]): GstSummary {
  const byKey = new Map<string, GstRateRow>();
  let linesWithoutTax = 0;
  for (const l of lines) {
    const b = (l.breakdown ?? null) as { snapshot?: Snapshot; components?: { name?: string; amount?: unknown }[] } | null;
    const snap = b?.snapshot;
    if (!snap) {
      linesWithoutTax++;
      continue;
    }
    const key = snap.code ?? snap.name ?? 'UNKNOWN';
    let row = byKey.get(key);
    if (!row) {
      row = {
        key,
        name: snap.name ?? key,
        rate: num(snap.rate),
        isLiquor: snap.isLiquor === true,
        taxable: 0,
        cgst: 0,
        sgst: 0,
        igst: 0,
        other: 0,
        totalTax: 0,
        lines: 0,
      };
      byKey.set(key, row);
    }
    row.lines++;
    row.taxable += l.lineTotal - l.taxAmount;
    for (const c of b?.components ?? []) {
      const amount = num(c.amount);
      const name = String(c.name ?? '').toUpperCase();
      if (name === 'CGST') row.cgst += amount;
      else if (name === 'SGST' || name === 'UTGST') row.sgst += amount;
      else if (name === 'IGST') row.igst += amount;
      else row.other += amount;
      row.totalTax += amount;
    }
  }
  const rows = [...byKey.values()]
    .map((r) => ({ ...r, taxable: r2(r.taxable), cgst: r2(r.cgst), sgst: r2(r.sgst), igst: r2(r.igst), other: r2(r.other), totalTax: r2(r.totalTax) }))
    .sort((a, b) => Number(a.isLiquor) - Number(b.isLiquor) || a.rate - b.rate || a.name.localeCompare(b.name));
  const gst = rows.filter((r) => !r.isLiquor);
  const sum = (xs: GstRateRow[], f: (r: GstRateRow) => number) => r2(xs.reduce((a, r) => a + f(r), 0));
  return {
    rows,
    totals: {
      taxable: sum(gst, (r) => r.taxable),
      cgst: sum(gst, (r) => r.cgst),
      sgst: sum(gst, (r) => r.sgst),
      igst: sum(gst, (r) => r.igst),
      outputGst: sum(gst, (r) => r.cgst + r.sgst + r.igst),
      nonGstTax: sum(rows.filter((r) => r.isLiquor), (r) => r.totalTax),
      nonGstTaxable: sum(rows.filter((r) => r.isLiquor), (r) => r.taxable),
      unsplitTax: sum(gst, (r) => r.other),
    },
    linesWithoutTax,
  };
}

/** "2026-11" -> first day "2026-11-01" and the next month's first day. Null when malformed. */
export function monthBounds(month: string): { first: string; next: string } | null {
  const m = /^(\d{4})-(\d{2})$/.exec(month);
  if (!m) return null;
  const y = Number(m[1]);
  const mo = Number(m[2]);
  if (mo < 1 || mo > 12) return null;
  const first = `${m[1]}-${m[2]}-01`;
  const next = new Date(Date.UTC(y, mo, 1)).toISOString().slice(0, 10);
  return { first, next };
}
