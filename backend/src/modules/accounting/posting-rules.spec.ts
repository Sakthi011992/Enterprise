import { Prisma } from '@prisma/client';
import {
  allocateProportional,
  billLines,
  billStatus,
  cogsLines,
  debitNoteLines,
  gstStateCode,
  inventorySplit,
  isInterState,
  movementValues,
  outputTaxKey,
  paymentAccountKey,
  totalCredit,
  totalDebit,
  wastageLines,
} from './posting-rules';

const D = (v: number | string) => new Prisma.Decimal(v);
const s = (v: Prisma.Decimal) => v.toFixed(2);

describe('allocateProportional', () => {
  it('adds up exactly, remainder to the heaviest weight', () => {
    const shares = allocateProportional(D('10.00'), [D(1), D(1), D(1)]);
    expect(s(shares.reduce((a, b) => a.plus(b), D(0)))).toBe('10.00');
    expect(shares.map(s).sort()).toEqual(['3.33', '3.33', '3.34']);
  });
  it('handles a negative weight (round-off) and all-zero weights', () => {
    expect(allocateProportional(D(100), [D(1000), D(-1)]).reduce((a, b) => a.plus(b), D(0)).toFixed(2)).toBe('100.00');
    expect(allocateProportional(D(5), [D(0), D(0)]).map(s)).toEqual(['5.00', '0.00']);
    expect(allocateProportional(D(5), [])).toEqual([]);
  });
});

describe('purchases', () => {
  it('splits GSTIN state codes and decides inter-state only with both codes', () => {
    expect(gstStateCode('33ABCDE1234F1Z5')).toBe('33');
    expect(gstStateCode('bad')).toBeNull();
    expect(isInterState('33ABCDE1234F1Z5', '29ABCDE1234F1Z5')).toBe(true);
    expect(isInterState('33ABCDE1234F1Z5', '33ABCDE1234F1Z5')).toBe(false);
    expect(isInterState('33ABCDE1234F1Z5', null)).toBe(false);
  });

  it('BILL: inventory + GST input against AP; the exit-test bill is 13,924', () => {
    const lines = billLines({ vendorId: 'v1', inventory: { liquor: D(0), other: D('11800') }, gst: D('2124'), interState: false });
    expect(s(totalDebit(lines))).toBe('13924.00');
    expect(s(totalCredit(lines))).toBe('13924.00');
    const get = (k: string) => lines.find((l) => l.accountKey === k)!;
    expect(s(get('INVENTORY_OTHER').debit!)).toBe('11800.00');
    expect(s(get('GST_INPUT_CGST').debit!)).toBe('1062.00');
    expect(s(get('GST_INPUT_SGST').debit!)).toBe('1062.00');
    expect(get('AP').partyType).toBe('VENDOR');
    expect(lines.some((l) => l.accountKey === 'GST_INPUT_IGST')).toBe(false);
  });

  it('BILL inter-state uses IGST; zero GST leaves no GST lines; odd paisa goes to CGST', () => {
    const inter = billLines({ vendorId: 'v', inventory: { liquor: D(100), other: D(0) }, gst: D('18'), interState: true });
    expect(inter.map((l) => l.accountKey)).toEqual(['INVENTORY_LIQUOR', 'GST_INPUT_IGST', 'AP']);
    const none = billLines({ vendorId: 'v', inventory: { liquor: D(100), other: D(0) }, gst: D(0), interState: false });
    expect(none).toHaveLength(2);
    const odd = billLines({ vendorId: 'v', inventory: { liquor: D(0), other: D(100) }, gst: D('0.05'), interState: false });
    expect(s(odd.find((l) => l.accountKey === 'GST_INPUT_CGST')!.debit!)).toBe('0.03');
  });

  it('inventorySplit follows the invoiced value of liquor vs other lines and always adds up', () => {
    const r = inventorySplit(D('1000.00'), [
      { liquor: true, value: D(300) },
      { liquor: false, value: D(700) },
    ]);
    expect([s(r.liquor), s(r.other)]).toEqual(['300.00', '700.00']);
    expect(inventorySplit(D(50), []).other.toFixed(2)).toBe('50.00');
    const odd = inventorySplit(D('100.00'), [{ liquor: true, value: D(1) }, { liquor: false, value: D(2) }]);
    expect(s(odd.liquor.plus(odd.other))).toBe('100.00');
  });

  it('DEBIT_NOTE: Dr AP vendor / Cr purchase returns', () => {
    const lines = debitNoteLines({ vendorId: 'v1', amount: D('590') });
    expect(lines.map((l) => l.accountKey)).toEqual(['AP', 'PURCHASE_RETURNS']);
    expect(s(totalDebit(lines))).toBe(s(totalCredit(lines)));
    expect(lines[0].partyId).toBe('v1');
  });

  it('bill status from total, debit notes and payments (13,924 - 590 - 10,000 = 3,334 due)', () => {
    expect(billStatus(D(13924), D(0), D(0))).toBe('OPEN');
    expect(billStatus(D(13924), D(590), D(10000))).toBe('PARTLY_PAID');
    expect(billStatus(D(13924), D(590), D(13334))).toBe('PAID');
  });
});

describe('stock journals', () => {
  const mv = (type: string, qty: number, cost: number, item: string) => ({ type, qty: D(qty), unitCost: D(cost), stockItemId: item });
  const liquor = new Set(['rum']);

  it('COGS nets sales and reversals, wastage is separate, liquor by the item flag', () => {
    const v = movementValues(
      [mv('SALE', -2, 100, 'rum'), mv('SALE', -1, 50, 'rice'), mv('SALE_REVERSAL', 1, 50, 'rice'), mv('WASTAGE', -3, 10, 'rice'), mv('RECEIPT', 10, 5, 'rice')],
      liquor,
    );
    expect([s(v.cogs.liquor), s(v.cogs.other)]).toEqual(['200.00', '0.00']);
    expect([s(v.wastage.liquor), s(v.wastage.other)]).toEqual(['0.00', '30.00']);
  });

  it('COGS and WASTAGE lines balance; a negative net flips sides', () => {
    const c = cogsLines({ liquor: D(200), other: D('75.50') });
    expect(c.map((l) => l.accountKey)).toEqual(['COGS_LIQUOR', 'INVENTORY_LIQUOR', 'COGS_OTHER', 'INVENTORY_OTHER']);
    expect(s(totalDebit(c))).toBe(s(totalCredit(c)));
    const w = wastageLines({ liquor: D(10), other: D(30) });
    expect(s(w[0].debit!)).toBe('40.00');
    expect(s(totalDebit(w))).toBe(s(totalCredit(w)));
    const flipped = cogsLines({ liquor: D(-20), other: D(0) });
    expect(flipped.find((l) => l.accountKey === 'COGS_LIQUOR')!.credit!.toFixed(2)).toBe('20.00');
    expect(cogsLines({ liquor: D(0), other: D(0) })).toEqual([]);
  });
});

describe('day close keys', () => {
  it('maps tax components and payment methods', () => {
    expect(outputTaxKey('CGST')).toBe('GST_OUTPUT_CGST');
    expect(outputTaxKey(' sgst ')).toBe('GST_OUTPUT_SGST');
    expect(outputTaxKey('IGST')).toBe('GST_OUTPUT_IGST');
    expect(outputTaxKey('VAT')).toBe('GST_OUTPUT_IGST');
    expect(paymentAccountKey('CASH')).toBe('CASH');
    expect(paymentAccountKey('UPI')).toBe('UPI_CLEARING');
    for (const m of ['CARD', 'CREDIT_CARD', 'DEBIT_CARD']) expect(paymentAccountKey(m)).toBe('CARD_CLEARING');
    expect(paymentAccountKey('HOUSE_ACCOUNT')).toBe('AR_HOUSE');
    expect(paymentAccountKey('LOYALTY')).toBe('LOYALTY_EXPENSE');
    expect(paymentAccountKey('MYSTERY')).toBe('SUSPENSE');
  });
});
