import { maskPhone, toExternalLines, boardOrder, anyUnmatched } from './online-order-view';
import { line, order } from './online-orders-test-kit';

describe('online-order-view', () => {
  it('masks phones keeping the first and last two digits', () => {
    expect(maskPhone('9876543210')).toBe('98******10');
    expect(maskPhone('+919876543210')).toBe('91********10');
    expect(maskPhone('12345')).toBe('*****');
    expect(maskPhone(null)).toBeNull();
    expect(maskPhone('')).toBeNull();
  });

  it('detects unmatched lines by missing product or a reason', () => {
    expect(anyUnmatched([line()])).toBe(false);
    expect(anyUnmatched([line({ productId: null })])).toBe(true);
    expect(anyUnmatched([line({ unmatchedReason: 'LIQUOR' })])).toBe(true);
  });

  it('builds external lines: option prices added to the unit price, unmatched option ids dropped', () => {
    const l = line({ variantId: 'v1', note: 'x', modifiers: [{ ref: 'a', modifierOptionId: 'o1', name: 'A', price: '1', qty: 1 }, { ref: 'b', modifierOptionId: null, name: 'B', price: '1', qty: 1 }] });
    expect(toExternalLines([l])).toEqual([{ productId: 'p-biryani', variantId: 'v1', qty: 2, unitPrice: '422.00', modifierOptionIds: ['o1'], note: 'x' }]);
  });

  it('orders the board: PLACED oldest first, then live and done newest first', () => {
    const t = (n: number) => new Date(1_000_000 + n);
    const rows = [
      order({ displayNumber: 'done', status: 'COMPLETED', createdAt: t(9) }),
      order({ displayNumber: 'prep-new', status: 'ACKNOWLEDGED', createdAt: t(8) }),
      order({ displayNumber: 'placed-new', status: 'PLACED', createdAt: t(7) }),
      order({ displayNumber: 'placed-old', status: 'PLACED', createdAt: t(1) }),
      order({ displayNumber: 'out', status: 'DISPATCHED', createdAt: t(3) }),
    ];
    expect(rows.sort(boardOrder).map((r) => r.displayNumber)).toEqual(['placed-old', 'placed-new', 'prep-new', 'out', 'done']);
  });
});
