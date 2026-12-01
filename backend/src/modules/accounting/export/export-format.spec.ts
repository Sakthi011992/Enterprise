import { Prisma } from '@prisma/client';
import { tallyXml } from '../accounting-math';
import { AccountLookup, CSV_HEADER, ExportJournal, journalsCsv, ledgerNameOf, partyKey, PartyLookup, toTallyVouchers, voucherKind } from './export-format';

const D = (v: number | string) => new Prisma.Decimal(v);

const accounts: AccountLookup = new Map([
  ['a-cash', { code: '1010', name: 'Cash in drawer', tallyName: null }],
  ['a-card', { code: '1040', name: 'Card clearing', tallyName: 'HDFC Card Receipts' }],
  ['a-food', { code: '4100', name: 'Food sales', tallyName: 'Food Sales' }],
  ['a-ap', { code: '2010', name: 'Accounts payable', tallyName: '  ' }],
  ['a-inv', { code: '1110', name: 'Inventory — food & other', tallyName: null }],
  ['a-bank', { code: '1030', name: 'Bank', tallyName: null }],
]);
const parties: PartyLookup = new Map([[partyKey('VENDOR', 'v1'), 'Sunrise Traders & Co'], [partyKey('CUSTOMER', 'c1'), 'Hotel Grand (corporate)']]);

const line = (accountId: string, debit: number, credit: number, extra: Partial<ExportJournal['lines'][number]> = {}) => ({
  accountId,
  debit: D(debit),
  credit: D(credit),
  partyType: null,
  partyId: null,
  ...extra,
});

const journals: ExportJournal[] = [
  { number: 'JV-000001', date: '2026-11-20', source: 'DAY_CLOSE', narration: 'Day close 2026-11-20', lines: [line('a-cash', 38450, 0), line('a-card', 92300, 0), line('a-food', 0, 130750)] },
  { number: 'JV-000002', date: '2026-11-10', source: 'BILL', narration: 'GRN-0101', lines: [line('a-inv', 11800, 0), line('a-ap', 0, 11800, { partyType: 'VENDOR', partyId: 'v1' })] },
  { number: 'JV-000003', date: '2026-11-12', source: 'VENDOR_PAYMENT', narration: 'VP-0019 NEFT', lines: [line('a-ap', 10000, 0, { partyType: 'VENDOR', partyId: 'v1' }), line('a-bank', 0, 10000)] },
  { number: 'JV-000004', date: '2026-11-25', source: 'HOUSE_SETTLEMENT', narration: 'Settlement', lines: [line('a-bank', 15500, 0), line('a-ap', 0, 15500, { partyType: 'CUSTOMER', partyId: 'c1' })] },
  { number: 'JV-000005', date: '2026-11-26', source: 'EXPENSE', narration: 'Electricity', lines: [line('a-inv', 100, 0), line('a-bank', 0, 100)] },
  { number: 'JV-000006', date: '2026-11-27', source: 'DAY_CLOSE', narration: 'Reversal of day close', reversalOfId: 'j1', lines: [line('a-food', 5, 0), line('a-cash', 0, 5)] },
];

describe('voucherKind', () => {
  it('maps DAY_CLOSE to Sales, BILL to Purchase, VENDOR_PAYMENT to Payment, HOUSE_SETTLEMENT to Receipt, the rest to Journal', () => {
    expect(voucherKind('DAY_CLOSE')).toBe('SALES');
    expect(voucherKind('BILL')).toBe('PURCHASE');
    expect(voucherKind('VENDOR_PAYMENT')).toBe('PAYMENT');
    expect(voucherKind('HOUSE_SETTLEMENT')).toBe('RECEIPT');
    for (const s of ['MANUAL', 'COGS', 'WASTAGE', 'DEBIT_NOTE', 'EXPENSE', 'CASH_MOVEMENT', 'BANK_MATCH', 'OPENING'] as const) {
      expect(voucherKind(s)).toBe('JOURNAL');
    }
  });
});

describe('ledgerNameOf', () => {
  it('uses the vendor or customer name for party lines', () => {
    expect(ledgerNameOf({ accountId: 'a-ap', partyType: 'VENDOR', partyId: 'v1' }, accounts, parties)).toBe('Sunrise Traders & Co');
    expect(ledgerNameOf({ accountId: 'a-ap', partyType: 'CUSTOMER', partyId: 'c1' }, accounts, parties)).toBe('Hotel Grand (corporate)');
  });

  it('uses tallyName, falling back to the name when it is blank or missing, and to the id for an unknown account', () => {
    const none = { partyType: null, partyId: null };
    expect(ledgerNameOf({ accountId: 'a-card', ...none }, accounts, parties)).toBe('HDFC Card Receipts');
    expect(ledgerNameOf({ accountId: 'a-ap', ...none }, accounts, parties)).toBe('Accounts payable');
    expect(ledgerNameOf({ accountId: 'a-cash', ...none }, accounts, parties)).toBe('Cash in drawer');
    expect(ledgerNameOf({ accountId: 'zzz', ...none }, accounts, parties)).toBe('Unknown account zzz');
  });

  it('falls back to the account when the party is not found', () => {
    expect(ledgerNameOf({ accountId: 'a-ap', partyType: 'VENDOR', partyId: 'gone' }, accounts, parties)).toBe('Accounts payable');
  });
});

describe('toTallyVouchers + tallyXml', () => {
  const vouchers = toTallyVouchers(journals, accounts, parties);

  it('builds one voucher per journal with the mapped kinds; a reversal is always a Journal', () => {
    expect(vouchers.map((v) => [v.number, v.kind])).toEqual([
      ['JV-000001', 'SALES'],
      ['JV-000002', 'PURCHASE'],
      ['JV-000003', 'PAYMENT'],
      ['JV-000004', 'RECEIPT'],
      ['JV-000005', 'JOURNAL'],
      ['JV-000006', 'JOURNAL'],
    ]);
  });

  it('writes Sales, Purchase, Payment, Receipt and Journal vouchers with Tally ledger names, escaped', () => {
    const xml = tallyXml(vouchers, { companyName: 'Pilot Bar & Kitchen', salesVoucherType: 'Sales', purchaseVoucherType: 'Purchase' });

    for (const t of ['Sales', 'Purchase', 'Payment', 'Receipt', 'Journal']) expect(xml).toContain(`<VOUCHERTYPENAME>${t}</VOUCHERTYPENAME>`);
    expect(xml).toContain('<SVCURRENTCOMPANY>Pilot Bar &amp; Kitchen</SVCURRENTCOMPANY>');
    expect(xml).toContain('<LEDGERNAME>HDFC Card Receipts</LEDGERNAME>');
    expect(xml).toContain('<LEDGERNAME>Food Sales</LEDGERNAME>');
    expect(xml).toContain('<LEDGERNAME>Sunrise Traders &amp; Co</LEDGERNAME>');
    expect(xml).toContain('<LEDGERNAME>Hotel Grand (corporate)</LEDGERNAME>');
    expect(xml).toContain('<DATE>20261120</DATE>');
    expect(xml).toContain('<AMOUNT>-92300.00</AMOUNT>');
    expect(xml).toContain('<AMOUNT>130750.00</AMOUNT>');
  });

  it('uses the configured Sales and Purchase voucher type names', () => {
    const xml = tallyXml(vouchers.slice(0, 2), { salesVoucherType: 'Restaurant Sales', purchaseVoucherType: 'Stock Purchase' });

    expect(xml).toContain('VCHTYPE="Restaurant Sales"');
    expect(xml).toContain('VCHTYPE="Stock Purchase"');
  });

  it('keeps every voucher balanced in Tally terms (debits negative, credits positive, sum zero)', () => {
    for (const v of vouchers) {
      const total = v.entries.reduce((a, e) => a.plus(new Prisma.Decimal(e.credit ?? 0)).minus(new Prisma.Decimal(e.debit ?? 0)), D(0));
      expect(total.isZero()).toBe(true);
    }
  });
});

describe('journalsCsv', () => {
  const csv = journalsCsv(journals, accounts, parties);
  const rows = csv.trimEnd().split('\r\n');

  it('has the header and one row per journal line', () => {
    expect(rows[0]).toBe(CSV_HEADER.join(','));
    expect(CSV_HEADER).toEqual(['Date', 'Number', 'Source', 'Account code', 'Account name', 'Debit', 'Credit', 'Party', 'Narration']);
    expect(rows).toHaveLength(1 + journals.reduce((n, j) => n + j.lines.length, 0));
    expect(csv.endsWith('\r\n')).toBe(true);
  });

  it('writes 2-decimal amounts without separators, party names and quoted text', () => {
    expect(rows[1]).toBe('2026-11-20,JV-000001,DAY_CLOSE,1010,Cash in drawer,38450.00,0.00,,Day close 2026-11-20');
    expect(rows.find((r) => r.includes('JV-000002') && r.includes('2010'))).toBe('2026-11-10,JV-000002,BILL,2010,Accounts payable,0.00,11800.00,Sunrise Traders & Co,GRN-0101');
  });

  it('quotes cells with commas, quotes and newlines, and defuses formulas', () => {
    const out = journalsCsv(
      [{ number: 'JV-1', date: '2026-11-01', source: 'MANUAL', narration: 'Rent, "Nov"\nline 2', lines: [line('a-cash', 1, 0, { memo: 'x' }), line('a-bank', 0, 1)] }],
      new Map([['a-cash', { code: '1010', name: '=HYPERLINK("x")', tallyName: null }], ['a-bank', { code: '1030', name: 'Bank', tallyName: null }]]),
      parties,
    );

    expect(out).toContain('"\'=HYPERLINK(""x"")"');
    expect(out).toContain('"Rent, ""Nov""\nline 2"');
  });

  it('is just the header for no journals', () => {
    expect(journalsCsv([], accounts, parties)).toBe(CSV_HEADER.join(',') + '\r\n');
  });
});
