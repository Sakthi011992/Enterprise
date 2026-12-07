import { renderBill, renderReport, renderTicket } from './print-renderer';
import { ECO_TAX_NOTE_PRINT } from '../orders/external-order';

/** Phase 10 N-D: KOT header of an online order, the section 9(5) note on the bill, the channel split on the Z report. */
const ticket = {
  kind: 'KOT' as const, seq: 7, station: 'KITCHEN', isCancellation: false, outletName: 'Main', orderNumber: 'SWG-4821',
  orderType: 'DELIVERY', tableName: null, staffName: 'Priya', printedAt: '05 Dec 2026, 19:10',
  items: [{ quantity: 2, name: 'Chicken Biryani', modifiers: [] as string[] }],
};

describe('KOT header of an online order', () => {
  it('shows channel, display number and instructions on one bold line, then the OTP', () => {
    const lines = renderTicket({ ...ticket, channel: { label: 'SWIGGY', number: 'SWG-4821', otp: '4417', instructions: 'less spicy' } }, 80).lines;
    const head = lines.find((l) => l.text.startsWith('SWIGGY #'))!;
    expect(head.text).toBe('SWIGGY #SWG-4821 - less spicy');
    expect(head.bold).toBe(true);
    expect(lines.find((l) => l.text === 'OTP: 4417')!.bold).toBe(true);
    expect(lines.every((l) => /^[\x20-\x7e]*$/.test(l.text))).toBe(true); // the print agent is ASCII only
  });

  it('without instructions or OTP it is just the channel and the number', () => {
    const lines = renderTicket({ ...ticket, channel: { label: 'ONLINE', number: 'W-0012', otp: null, instructions: ' ' } }, 80).lines.map((l) => l.text);
    expect(lines).toContain('ONLINE #W-0012');
    expect(lines.some((l) => l.startsWith('OTP'))).toBe(false);
  });

  it('wraps a long instruction on 58 mm paper', () => {
    const lines = renderTicket({ ...ticket, channel: { label: 'ZOMATO', number: 'ZOM-7712', instructions: 'ring the bell twice and leave it with the security guard' } }, 58).lines;
    expect(lines.every((l) => l.text.length <= 32)).toBe(true);
  });

  it('a POS ticket is unchanged', () => {
    const texts = renderTicket(ticket, 80).lines.map((l) => l.text);
    expect(texts.some((t) => t.includes('#SWG') || t.startsWith('OTP'))).toBe(false);
  });
});

describe('bill of an aggregator order', () => {
  const bill = {
    outletName: 'Main', orderNumber: 'SWG-4821', invoiceNumber: null, orderType: 'DELIVERY', tableName: null, staffName: null,
    printedAt: '05 Dec 2026, 19:10',
    items: [{ quantity: 1, name: 'Packaging charge', unitPrice: '30.00', gross: '30.00', modifiers: [] as string[] }],
    subtotal: '1245.00', discountTotal: '50.00', serviceCharge: '0', taxBreakdown: [], roundOff: '0', grandTotal: '1195.00',
  };

  it('carries the section 9(5) note and is a BILL, not a tax invoice', () => {
    const texts = renderBill({ ...bill, ecoTax: true }, 80).lines.map((l) => l.text);
    expect(texts).toContain(ECO_TAX_NOTE_PRINT);
    expect(texts).toContain('BILL');
    expect(texts.some((t) => t.includes('TAX INVOICE'))).toBe(false);
  });

  it('no note on an ordinary bill', () => {
    expect(renderBill(bill, 80).lines.map((l) => l.text)).not.toContain(ECO_TAX_NOTE_PRINT);
  });
});

describe('Z report channel split', () => {
  const totals = {
    businessDate: '2026-12-05',
    byPayment: [{ method: 'CASH', count: 1, amount: '500.00' }, { method: 'AGGREGATOR', count: 2, amount: '1595.00' }],
    channels: [
      { kind: 'POS', orders: 1, net: '500.00' },
      { kind: 'SWIGGY', orders: 1, net: '1195.00' },
      { kind: 'ZOMATO', orders: 1, net: '400.00' },
    ],
  };

  it('shows "Aggregators (Swiggy …, Zomato …)" and a By channel section', () => {
    const texts = renderReport({ kind: 'Z', outletName: 'Main', totals, printedAt: 'x' }, 80).lines.map((l) => l.text);
    expect(texts).toContain('Aggregators (Swiggy 1,195.00, Zomato 400.00)');
    expect(texts).toContain('By channel');
    expect(texts.some((t) => t.startsWith('Swiggy (1)') && t.endsWith('1,195.00'))).toBe(true);
    expect(texts.some((t) => t.startsWith('POS (1)'))).toBe(true);
  });

  it('without channels the report is as before', () => {
    const texts = renderReport({ kind: 'X', outletName: 'Main', totals: { businessDate: '2026-12-05' }, printedAt: 'x' }, 80).lines.map((l) => l.text);
    expect(texts).not.toContain('By channel');
    expect(texts.some((t) => t.startsWith('Aggregators'))).toBe(false);
  });
});
