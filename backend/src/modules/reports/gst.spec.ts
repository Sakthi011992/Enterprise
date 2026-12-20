import { gstSummary, monthBounds } from './gst';

const gst5 = (cgst: number, sgst: number) => ({
  snapshot: { code: 'GST5', name: 'GST 5%', rate: '5.00', isLiquor: false },
  components: [{ name: 'CGST', amount: String(cgst) }, { name: 'SGST', amount: String(sgst) }],
});
const vat = (amount: number) => ({
  snapshot: { code: 'VAT_LIQUOR', name: 'VAT 20% (liquor)', rate: '20.00', isLiquor: true },
  components: [{ name: 'VAT', amount: String(amount) }],
});

describe('gstSummary', () => {
  it('groups by tax class, keeps liquor VAT out of GST and counts untaxed lines', () => {
    const s = gstSummary([
      { lineTotal: 367.5, taxAmount: 17.5, breakdown: gst5(8.75, 8.75) },
      { lineTotal: 210, taxAmount: 10, breakdown: gst5(5, 5) },
      { lineTotal: 1080, taxAmount: 180, breakdown: vat(180) },
      { lineTotal: 100, taxAmount: 0, breakdown: null },
    ]);
    expect(s.rows.map((r) => r.key)).toEqual(['GST5', 'VAT_LIQUOR']);
    expect(s.rows[0]).toMatchObject({ taxable: 550, cgst: 13.75, sgst: 13.75, totalTax: 27.5, lines: 2 });
    expect(s.totals).toMatchObject({ taxable: 550, outputGst: 27.5, nonGstTax: 180, nonGstTaxable: 900 });
    expect(s.linesWithoutTax).toBe(1);
    expect(s.totals.unsplitTax).toBe(0);
  });

  it('keeps tax that is not split into CGST / SGST apart from liquor VAT', () => {
    const legacy = {
      snapshot: { code: 'LEGACY', name: 'Tax', rate: '18.00', isLiquor: false },
      components: [{ name: 'TAX', amount: '18.00' }],
    };
    const s = gstSummary([
      { lineTotal: 118, taxAmount: 18, breakdown: legacy },
      { lineTotal: 1080, taxAmount: 180, breakdown: vat(180) },
    ]);
    expect(s.totals).toMatchObject({ outputGst: 0, unsplitTax: 18, nonGstTax: 180, taxable: 100 });
  });
});

describe('monthBounds', () => {
  it('gives the month and the next, across a year end', () => {
    expect(monthBounds('2026-12')).toEqual({ first: '2026-12-01', next: '2027-01-01' });
    expect(monthBounds('2026-13')).toBeNull();
    expect(monthBounds('nov')).toBeNull();
  });
});
