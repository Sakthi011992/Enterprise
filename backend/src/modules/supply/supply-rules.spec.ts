import { Prisma } from '@prisma/client';
import { billIndent, liquorBlocked, scaleRecipe, stateCodeOf } from './supply-rules';

const D = (v: number | string) => new Prisma.Decimal(v);

describe('supply rules', () => {
  it('franchise supply: 20 x 180 x 1.10 = 3,960 + CGST 99 + SGST 99 = 4,158', () => {
    const b = billIndent([{ qtyReceived: D(20), unitPrice: D(198), gstPercent: D(5) }], '33', '33');
    expect([b.subtotal, b.cgst, b.sgst, b.igst, b.total].map((x) => x.toFixed(2))).toEqual(['3960.00', '99.00', '99.00', '0.00', '4158.00']);
  });
  it('inter-state is IGST; no destination state counts as intra-state', () => {
    const b = billIndent([{ qtyReceived: D(20), unitPrice: D(198), gstPercent: D(5) }], '33', '29');
    expect(b.igst.toFixed(2)).toBe('198.00');
    expect(b.cgst.toFixed(2)).toBe('0.00');
    expect(billIndent([{ qtyReceived: D(20), unitPrice: D(198), gstPercent: D(5) }], '33', null).cgst.toFixed(2)).toBe('99.00');
  });
  it('rounds and taxes per line and bills only what was received', () => {
    const b = billIndent(
      [
        { qtyReceived: D(18), unitPrice: D(198), gstPercent: D(5) },
        { qtyReceived: D(0), unitPrice: D(50), gstPercent: D(12) },
      ],
      '33',
      '33',
    );
    expect(b.subtotal.toFixed(2)).toBe('3564.00');
    expect(b.total.toFixed(2)).toBe('3742.20');
    expect(b.lines).toHaveLength(2);
  });
  it('liquor: never to a franchise, company outlets only when allowed', () => {
    expect(liquorBlocked(true, 'FRANCHISE', true)).toBe(true);
    expect(liquorBlocked(true, 'COMPANY_OWNED', false)).toBe(true);
    expect(liquorBlocked(true, 'COMPANY_OWNED', true)).toBe(false);
    expect(liquorBlocked(false, 'FRANCHISE', false)).toBe(false);
  });
  it('state code: own code, else GSTIN prefix, else null', () => {
    expect(stateCodeOf({ stateCode: '29', gstin: '33AAAAA0000A1Z5' })).toBe('29');
    expect(stateCodeOf({ stateCode: null, gstin: '33AAAAA0000A1Z5' })).toBe('33');
    expect(stateCodeOf({ stateCode: ' ', gstin: null })).toBeNull();
  });
  it('scales a recipe', () => {
    expect(scaleRecipe([{ stockItemId: 'a', qty: D(6000) }], D('1.5'))[0].qty.toString()).toBe('9000');
  });
});
