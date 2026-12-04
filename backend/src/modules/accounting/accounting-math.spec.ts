import { HttpException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import {
  AccountBalance,
  ageingBuckets,
  allocatePayment,
  assertBalanced,
  bankMatchScore,
  bestMatches,
  denominationTotal,
  money,
  parseBankCsv,
  parseBankCsvDetailed,
  parseBankDate,
  plFrom,
  splitGst,
  splitGstAmount,
  tallyXml,
  trialBalance,
} from './accounting-math';

const f = (d: Prisma.Decimal | null) => (d === null ? null : d.toFixed(2));
const codeOf = (fn: () => unknown): { status: number; code: string } => {
  try {
    fn();
  } catch (e) {
    const r = (e as HttpException).getResponse() as any;
    return { status: (e as HttpException).getStatus(), code: r.code };
  }
  throw new Error('expected failure');
};
const allocs = (a: { billId: string; amount: Prisma.Decimal }[]) => a.map((x) => `${x.billId}:${x.amount.toFixed(2)}`);

describe('money', () => {
  it('rounds half up to 2 dp', () => {
    expect(f(money('1.005'))).toBe('1.01');
    expect(f(money('1.004'))).toBe('1.00');
    expect(f(money(null))).toBe('0.00');
    expect(f(money(12))).toBe('12.00');
  });
});

describe('assertBalanced', () => {
  it('accepts a balanced journal and returns its total', () => {
    expect(f(assertBalanced([{ debit: '100.10' }, { credit: '60.05' }, { credit: '40.05' }]))).toBe('100.10');
  });

  it('is exact to the paisa (no float drift)', () => {
    expect(f(assertBalanced([{ debit: '0.1' }, { debit: '0.2' }, { credit: '0.3' }]))).toBe('0.30');
  });

  it('rejects a difference of one paisa', () => {
    expect(codeOf(() => assertBalanced([{ debit: '100.00' }, { credit: '99.99' }]))).toEqual({
      status: 400,
      code: 'JOURNAL_UNBALANCED',
    });
  });

  it('needs at least two lines', () => {
    expect(codeOf(() => assertBalanced([]))).toEqual({ status: 400, code: 'JOURNAL_UNBALANCED' });
    expect(codeOf(() => assertBalanced([{ debit: 5 }]))).toEqual({ status: 400, code: 'JOURNAL_UNBALANCED' });
  });

  it('needs exactly one side per line', () => {
    expect(codeOf(() => assertBalanced([{ debit: 5, credit: 5 }, { credit: 0, debit: 0 }]))).toEqual({
      status: 400,
      code: 'JOURNAL_UNBALANCED',
    });
    expect(codeOf(() => assertBalanced([{ debit: 5 }, { debit: 0, credit: 0 }, { credit: 5 }]))).toEqual({
      status: 400,
      code: 'JOURNAL_UNBALANCED',
    });
  });

  it('rejects negative amounts', () => {
    expect(codeOf(() => assertBalanced([{ debit: -5 }, { credit: -5 }]))).toEqual({ status: 400, code: 'JOURNAL_UNBALANCED' });
  });

  it('rounds each line to 2 dp before comparing', () => {
    expect(f(assertBalanced([{ debit: '10.004' }, { credit: '10.00' }]))).toBe('10.00');
  });
});

describe('denominationTotal', () => {
  it('adds notes by face value plus the coins amount', () => {
    expect(f(denominationTotal({ '500': 58, '200': 31, '100': 0, coins: '120.00' }))).toBe('35320.00');
  });

  it('accepts counts as numeric strings and ignores blanks', () => {
    expect(f(denominationTotal({ '500': '2', '50': '', '20': null, coins: 0 }))).toBe('1000.00');
  });

  it('is zero for an empty count', () => {
    expect(f(denominationTotal({}))).toBe('0.00');
  });

  it('rejects a fractional or negative count', () => {
    expect(codeOf(() => denominationTotal({ '500': 1.5 }))).toEqual({ status: 400, code: 'DENOMINATION_INVALID' });
    expect(codeOf(() => denominationTotal({ '500': -1 }))).toEqual({ status: 400, code: 'DENOMINATION_INVALID' });
  });

  it('rejects an unknown key and bad coins', () => {
    expect(codeOf(() => denominationTotal({ abc: 1 }))).toEqual({ status: 400, code: 'DENOMINATION_INVALID' });
    expect(codeOf(() => denominationTotal({ '0': 1 }))).toEqual({ status: 400, code: 'DENOMINATION_INVALID' });
    expect(codeOf(() => denominationTotal({ coins: 'x' }))).toEqual({ status: 400, code: 'DENOMINATION_INVALID' });
    expect(codeOf(() => denominationTotal({ coins: '-1' }))).toEqual({ status: 400, code: 'DENOMINATION_INVALID' });
  });
});

describe('ageingBuckets', () => {
  const asOf = '2026-11-30';
  const b = (items: { dueDate: string; outstanding: string }[]) => {
    const r = ageingBuckets(items, asOf);
    return [f(r.current), f(r.d1_30), f(r.d31_60), f(r.d61_90), f(r.d90p)];
  };

  it('puts not-yet-due and due-today in current', () => {
    expect(b([{ dueDate: '2026-12-15', outstanding: '3334.00' }, { dueDate: '2026-11-30', outstanding: '10.00' }])).toEqual([
      '3344.00', '0.00', '0.00', '0.00', '0.00',
    ]);
  });

  it('buckets by days past due at every boundary', () => {
    expect(
      b([
        { dueDate: '2026-11-29', outstanding: '1' }, // 1 day
        { dueDate: '2026-10-31', outstanding: '2' }, // 30
        { dueDate: '2026-10-30', outstanding: '4' }, // 31
        { dueDate: '2026-10-01', outstanding: '8' }, // 60
        { dueDate: '2026-09-30', outstanding: '16' }, // 61
        { dueDate: '2026-09-01', outstanding: '32' }, // 90
        { dueDate: '2026-08-31', outstanding: '64' }, // 91
      ]),
    ).toEqual(['0.00', '3.00', '12.00', '48.00', '64.00']);
  });

  it('ignores settled items and accepts Date inputs', () => {
    const r = ageingBuckets(
      [{ dueDate: new Date('2026-11-20T00:00:00Z'), outstanding: 0 }, { dueDate: new Date('2026-11-20T00:00:00Z'), outstanding: '5.5' }],
      new Date('2026-11-30T00:00:00Z'),
    );
    expect(f(r.d1_30)).toBe('5.50');
    expect(f(r.current)).toBe('0.00');
  });
});

describe('allocatePayment', () => {
  const bills = [
    { id: 'b-late', outstanding: '5000.00', dueDate: '2026-12-20' },
    { id: 'b-old', outstanding: '3000.00', dueDate: '2026-11-01' },
    { id: 'b-mid', outstanding: '2000.00', dueDate: '2026-11-15' },
  ];

  it('goes oldest due first when nothing is explicit', () => {
    expect(allocs(allocatePayment('4000.00', bills))).toEqual(['b-old:3000.00', 'b-mid:1000.00']);
  });

  it('pays a bill in full and a partial remainder', () => {
    expect(allocs(allocatePayment('10000.00', bills))).toEqual(['b-old:3000.00', 'b-mid:2000.00', 'b-late:5000.00']);
  });

  it('applies explicit lines first, then spreads the rest oldest first', () => {
    expect(allocs(allocatePayment('4500.00', bills, [{ billId: 'b-late', amount: '2500.00' }]))).toEqual([
      'b-late:2500.00', 'b-old:2000.00',
    ]);
  });

  it('merges an explicit bill topped up by the remainder into one entry', () => {
    expect(allocs(allocatePayment('3500.00', bills, [{ billId: 'b-old', amount: '1000.00' }]))).toEqual([
      'b-old:3000.00', 'b-mid:500.00',
    ]);
  });

  it('takes a fully explicit split as given', () => {
    expect(allocs(allocatePayment('3000.00', bills, [{ billId: 'b-late', amount: '1000.00' }, { billId: 'b-mid', amount: '2000.00' }]))).toEqual([
      'b-late:1000.00', 'b-mid:2000.00',
    ]);
  });

  it('keeps input order for equal due dates', () => {
    const tie = [
      { id: 'x', outstanding: '10', dueDate: '2026-11-01' },
      { id: 'y', outstanding: '10', dueDate: '2026-11-01' },
    ];
    expect(allocs(allocatePayment('15', tie))).toEqual(['x:10.00', 'y:5.00']);
  });

  it('refuses a payment above the total outstanding', () => {
    expect(codeOf(() => allocatePayment('10000.01', bills))).toEqual({ status: 400, code: 'OVERPAYMENT' });
  });

  it('refuses an explicit line above its bill', () => {
    expect(codeOf(() => allocatePayment('4000', bills, [{ billId: 'b-old', amount: '3000.01' }]))).toEqual({
      status: 400,
      code: 'OVERPAYMENT',
    });
  });

  it('refuses explicit lines above the payment, unknown or repeated bills', () => {
    expect(codeOf(() => allocatePayment('100', bills, [{ billId: 'b-old', amount: '200' }]))).toEqual({
      status: 400,
      code: 'ALLOCATION_MISMATCH',
    });
    expect(codeOf(() => allocatePayment('100', bills, [{ billId: 'nope', amount: '50' }]))).toEqual({
      status: 400,
      code: 'ALLOCATION_INVALID',
    });
    expect(
      codeOf(() => allocatePayment('100', bills, [{ billId: 'b-old', amount: '10' }, { billId: 'b-old', amount: '10' }])),
    ).toEqual({ status: 400, code: 'ALLOCATION_INVALID' });
    expect(codeOf(() => allocatePayment('100', bills, [{ billId: 'b-old', amount: '0' }]))).toEqual({
      status: 400,
      code: 'ALLOCATION_INVALID',
    });
  });

  it('refuses a non-positive payment and ignores settled bills', () => {
    expect(codeOf(() => allocatePayment('0', bills))).toEqual({ status: 400, code: 'VALIDATION_FAILED' });
    expect(codeOf(() => allocatePayment('1', [{ id: 'z', outstanding: '0', dueDate: '2026-11-01' }]))).toEqual({
      status: 400,
      code: 'OVERPAYMENT',
    });
  });
});

describe('splitGst', () => {
  const s = (g: { cgst: Prisma.Decimal; sgst: Prisma.Decimal; igst: Prisma.Decimal }) => [f(g.cgst), f(g.sgst), f(g.igst)];

  it('halves intra-state GST', () => {
    expect(s(splitGst('11800.00', 18, false))).toEqual(['1062.00', '1062.00', '0.00']);
  });

  it('gives the odd paisa to CGST', () => {
    expect(s(splitGstAmount('0.05', false))).toEqual(['0.03', '0.02', '0.00']);
    expect(s(splitGst('100.50', 5, false))).toEqual(['2.52', '2.51', '0.00']); // 5.025 -> 5.03 -> 2.52 / 2.51
  });

  it('puts everything in IGST between states', () => {
    expect(s(splitGst('11800.00', 18, true))).toEqual(['0.00', '0.00', '2124.00']);
    expect(s(splitGstAmount('2124', true))).toEqual(['0.00', '0.00', '2124.00']);
  });

  it('always adds back to the rounded GST', () => {
    const g = splitGst('333.33', 18, false);
    expect(f(g.cgst.plus(g.sgst))).toBe('60.00');
  });

  it('handles zero and rejects negatives', () => {
    expect(s(splitGst('0', 18, false))).toEqual(['0.00', '0.00', '0.00']);
    expect(codeOf(() => splitGst('-1', 18, false))).toEqual({ status: 400, code: 'VALIDATION_FAILED' });
    expect(codeOf(() => splitGst('1', -1, false))).toEqual({ status: 400, code: 'VALIDATION_FAILED' });
    expect(codeOf(() => splitGstAmount('-1', true))).toEqual({ status: 400, code: 'VALIDATION_FAILED' });
  });
});

describe('bankMatchScore', () => {
  const line = { id: 'l', date: '2026-11-24', amount: '10000.00', direction: 'OUT' as const, description: 'NEFT-SUNRISE TRADERS-HDFC123456', reference: 'HDFC123456' };

  it('scores a same-day, same-reference match 100', () => {
    expect(bankMatchScore(line, { id: 'c', date: '2026-11-24', amount: '10000', direction: 'OUT', narration: 'Payment to Sunrise Traders', reference: 'HDFC123456' })).toBe(100);
  });

  it('decays by 5 per day up to 3 days, then drops the date part', () => {
    const c = (date: string) => ({ id: 'c', date, amount: '10000.00' });
    const noText = { ...line, description: null, reference: null };
    expect(bankMatchScore(noText, c('2026-11-24'))).toBe(80);
    expect(bankMatchScore(noText, c('2026-11-25'))).toBe(75);
    expect(bankMatchScore(noText, c('2026-11-21'))).toBe(65);
    expect(bankMatchScore(noText, c('2026-11-20'))).toBe(50);
  });

  it('scores word overlap on narration, ignoring banking noise', () => {
    const bank = { id: 'l', date: '2026-11-24', amount: 500, description: 'UPI-COURIER WALA-123' };
    expect(bankMatchScore(bank, { id: 'c', date: '2026-11-24', amount: 500, narration: 'Courier wala 123' })).toBe(100);
    expect(bankMatchScore(bank, { id: 'c', date: '2026-11-24', amount: 500, narration: 'Courier wala charges' })).toBe(93); // 2 of 3 words
    expect(bankMatchScore(bank, { id: 'c', date: '2026-11-24', amount: 500, narration: 'Ice supplier' })).toBe(80);
    expect(bankMatchScore({ ...bank, description: 'NEFT' }, { id: 'c', date: '2026-11-24', amount: 500, narration: 'NEFT payment' })).toBe(80);
  });

  it('a different amount can never reach the threshold', () => {
    expect(bankMatchScore(line, { id: 'c', date: '2026-11-24', amount: '10000.01', direction: 'OUT', narration: 'Sunrise Traders', reference: 'HDFC123456' })).toBe(50);
  });

  it('opposite directions score 0', () => {
    expect(bankMatchScore(line, { id: 'c', date: '2026-11-24', amount: '10000.00', direction: 'IN' })).toBe(0);
  });

  it('accepts Date inputs', () => {
    expect(bankMatchScore({ id: 'l', date: new Date('2026-11-24T00:00:00Z'), amount: 1 }, { id: 'c', date: new Date('2026-11-24T00:00:00Z'), amount: 1 })).toBe(80);
  });
});

describe('bestMatches', () => {
  it('pairs one to one, best score first, at or above 70', () => {
    const lines = [
      { id: 'L1', date: '2026-11-24', amount: '10000.00', description: 'NEFT Sunrise Traders' },
      { id: 'L2', date: '2026-11-24', amount: '10000.00', description: 'something else' },
      { id: 'L3', date: '2026-11-25', amount: '62400.00', description: 'Electricity bill' },
      { id: 'L4', date: '2026-11-25', amount: '77.00', description: 'unknown' },
    ];
    const cands = [
      { id: 'C1', date: '2026-11-24', amount: '10000.00', narration: 'Payment to Sunrise Traders' },
      { id: 'C2', date: '2026-11-26', amount: '62400.00', narration: 'Electricity' },
    ];
    expect(bestMatches(lines, cands)).toEqual([
      { lineId: 'L1', candidateId: 'C1', score: 100 },
      { lineId: 'L3', candidateId: 'C2', score: 95 },
    ]);
  });

  it('breaks ties by input order and never reuses a candidate', () => {
    const lines = [
      { id: 'A', date: '2026-11-24', amount: 100 },
      { id: 'B', date: '2026-11-24', amount: 100 },
    ];
    expect(bestMatches(lines, [{ id: 'C', date: '2026-11-24', amount: 100 }])).toEqual([{ lineId: 'A', candidateId: 'C', score: 80 }]);
  });

  it('returns nothing below the threshold', () => {
    expect(bestMatches([{ id: 'A', date: '2026-11-20', amount: 100 }], [{ id: 'C', date: '2026-11-24', amount: 100 }])).toEqual([]);
    expect(bestMatches([], [])).toEqual([]);
  });
});

describe('parseBankDate', () => {
  it('reads the supported formats', () => {
    expect(parseBankDate('20/11/2026')).toBe('2026-11-20');
    expect(parseBankDate('20-11-2026')).toBe('2026-11-20');
    expect(parseBankDate('2026-11-20')).toBe('2026-11-20');
    expect(parseBankDate('2026/11/20')).toBe('2026-11-20');
    expect(parseBankDate('20-Nov-26')).toBe('2026-11-20');
    expect(parseBankDate('20-nov-2026')).toBe('2026-11-20');
    expect(parseBankDate('20 Nov 2026')).toBe('2026-11-20');
    expect(parseBankDate('20/11/26')).toBe('2026-11-20');
    expect(parseBankDate('01.12.2026')).toBe('2026-12-01');
    expect(parseBankDate('5/3/99')).toBe('1999-03-05');
  });

  it('rejects non-dates', () => {
    expect(parseBankDate('31/02/2026')).toBeNull();
    expect(parseBankDate('13/13/2026')).toBeNull();
    expect(parseBankDate('hello')).toBeNull();
    expect(parseBankDate('20-Foo-26')).toBeNull();
    expect(parseBankDate('')).toBeNull();
  });
});

describe('parseBankCsv', () => {
  const summary = (text: string, mapping?: any) =>
    parseBankCsv(text, mapping).map((r) => [r.date, r.description, r.reference, f(r.debit), f(r.credit), f(r.balance)]);

  it('reads an HDFC export (with account preamble and a footer)', () => {
    const csv = [
      'Account Name: DEMO RESTAURANT,,,,,,',
      'Statement From: 01/11/2026 To: 30/11/2026,,,,,,',
      'Date,Narration,Chq./Ref.No.,Value Dt,Withdrawal Amt.,Deposit Amt.,Closing Balance',
      '24/11/26,NEFT DR-HDFC0000001-SUNRISE TRADERS,N324260012345,24/11/26,"10,000.00",,"1,52,340.55"',
      '25/11/26,"ECS/TPSL, ELECTRICITY",000000000123,25/11/26,"62,400.00",,89940.55',
      '26/11/26,POS SETTLEMENT EDC 92300,0000EDC001,26/11/26,,"91,610.00","1,81,550.55"',
      ',,,,,,',
      '********* STATEMENT SUMMARY ********,,,,,,',
    ].join('\r\n');
    expect(summary(csv)).toEqual([
      ['2026-11-24', 'NEFT DR-HDFC0000001-SUNRISE TRADERS', 'N324260012345', '10000.00', '0.00', '152340.55'],
      ['2026-11-25', 'ECS/TPSL, ELECTRICITY', '000000000123', '62400.00', '0.00', '89940.55'],
      ['2026-11-26', 'POS SETTLEMENT EDC 92300', '0000EDC001', '0.00', '91610.00', '181550.55'],
    ]);
  });

  it('reads an ICICI export (BOM, trailing-space amount headers)', () => {
    const csv = [
      '﻿S No.,Value Date,Transaction Date,Cheque Number,Transaction Remarks,Withdrawal Amount (INR ),Deposit Amount (INR ),Balance (INR )',
      '1,24-Nov-2026,24-Nov-2026,,UPI/6123/Courier Wala,200.00,0.00,"5,800.00"',
      '2,26-Nov-2026,26-Nov-2026,,NEFT-Hotel Grand,0.00,"15,500.00","21,300.00"',
    ].join('\n');
    expect(summary(csv)).toEqual([
      ['2026-11-24', 'UPI/6123/Courier Wala', null, '200.00', '0.00', '5800.00'],
      ['2026-11-26', 'NEFT-Hotel Grand', null, '0.00', '15500.00', '21300.00'],
    ]);
  });

  it('reads an SBI export', () => {
    const csv = [
      'Txn Date,Value Date,Description,Ref No./Cheque No.,Debit,Credit,Balance',
      '24 Nov 2026,24 Nov 2026,"TO TRANSFER-UPI/DR/6123/ICE SUPPLIER,",UPI6123,"1,800.00",,"98,200.00 CR"',
      '25 Nov 2026,25 Nov 2026,BY TRANSFER-NEFT*HOTEL GRAND*,NEFT55,,"15,500.00","1,13,700.00"',
    ].join('\n');
    expect(summary(csv)).toEqual([
      ['2026-11-24', 'TO TRANSFER-UPI/DR/6123/ICE SUPPLIER,', 'UPI6123', '1800.00', '0.00', '98200.00'],
      ['2026-11-25', 'BY TRANSFER-NEFT*HOTEL GRAND*', 'NEFT55', '0.00', '15500.00', '113700.00'],
    ]);
  });

  it('reads a generic export with a signed amount column and ISO dates', () => {
    const csv = ['Date,Description,Reference,Amount,Balance', '2026-11-24,Rent,R-1,-45000,10000', '2026-11-25,Sales,,2500.50,12500.50'].join('\n');
    expect(summary(csv)).toEqual([
      ['2026-11-24', 'Rent', 'R-1', '45000.00', '0.00', '10000.00'],
      ['2026-11-25', 'Sales', null, '0.00', '2500.50', '12500.50'],
    ]);
  });

  it('reads a generic Debit / Credit export', () => {
    const csv = 'Date,Description,Ref,Debit,Credit,Balance\n24-11-2026,Gas,G1,"1,200.00",,\n';
    expect(summary(csv)).toEqual([['2026-11-24', 'Gas', 'G1', '1200.00', '0.00', null]]);
  });

  it('handles quotes, escaped quotes and a newline inside a quoted field', () => {
    const csv = 'Date,Narration,Debit,Credit\n24/11/2026,"Say ""hi""\nsecond line",10,\n';
    const rows = parseBankCsv(csv);
    expect(rows.length).toBe(1);
    expect(rows[0].description).toBe('Say "hi" second line');
  });

  it('detects semicolon and tab delimiters', () => {
    expect(summary('Date;Narration;Debit;Credit\n24/11/2026;Gas;10;')[0][3]).toBe('10.00');
    expect(summary('Date\tNarration\tDebit\tCredit\n24/11/2026\tGas\t\t7')[0][4]).toBe('7.00');
  });

  it('reports bad rows instead of failing the file', () => {
    const csv = [
      'Date,Narration,Debit,Credit',
      '24/11/2026,ok,10,',
      '31/02/2026,bad date,10,',
      '25/11/2026,bad amount,abc,',
      '26/11/2026,both,5,5',
      '27/11/2026,none,,',
      '28/11/2026,negative,-5,',
      '',
      ',,,',
    ].join('\n');
    const r = parseBankCsvDetailed(csv);
    expect(r.rows.length).toBe(1);
    expect(r.errors.map((e) => e.line)).toEqual([3, 4, 5, 6, 7]);
    expect(r.errors[0].message).toBe('Unreadable date "31/02/2026"');
  });

  it('honours an explicit mapping', () => {
    const csv = 'When,Memo,Out,In\n24/11/2026,Gas,10,\n';
    expect(summary(csv, { date: 'When', description: 'Memo', debit: 'Out', credit: 'In' })).toEqual([['2026-11-24', 'Gas', null, '10.00', '0.00', null]]);
  });

  it('accepts parentheses and Dr/Cr suffixes in amounts', () => {
    const csv = 'Date,Narration,Debit,Credit,Balance\n24/11/2026,x,"1,000.00",,"(500.00)"\n25/11/2026,y,,10,"20.00 Dr"\n';
    expect(summary(csv).map((r) => r[5])).toEqual(['-500.00', '-20.00']);
  });

  it('throws when no header row can be found', () => {
    expect(codeOf(() => parseBankCsv('foo,bar\n1,2'))).toEqual({ status: 400, code: 'BANK_CSV_UNRECOGNISED' });
    expect(codeOf(() => parseBankCsv(''))).toEqual({ status: 400, code: 'BANK_CSV_UNRECOGNISED' });
  });

  it('falls back to the value date when there is no transaction date', () => {
    expect(summary('Value Date,Narration,Debit,Credit\n24/11/2026,x,1,')[0][0]).toBe('2026-11-24');
  });
});

describe('plFrom and trialBalance', () => {
  const acc = (code: string, name: string, systemKey: string | null = null) => ({ code, name, systemKey });
  const balances: AccountBalance[] = [
    { account: acc('4100', 'Food sales', 'SALES_FOOD'), type: 'INCOME', debit: 0, credit: '300000.00' },
    { account: acc('4200', 'Liquor sales', 'SALES_LIQUOR'), type: 'INCOME', debit: 0, credit: '200000.00' },
    { account: acc('4950', 'Discounts given', 'DISCOUNTS'), type: 'INCOME', debit: '10000.00', credit: 0 },
    { account: acc('5000', 'COGS liquor', 'COGS_LIQUOR'), type: 'EXPENSE', debit: '60000.00', credit: 0 },
    { account: acc('5010', 'COGS other', 'COGS_OTHER'), type: 'EXPENSE', debit: '90000.00', credit: 0 },
    { account: acc('5100', 'Wastage', 'WASTAGE'), type: 'EXPENSE', debit: '5000.00', credit: 0 },
    { account: acc('5200', 'Purchase returns', 'PURCHASE_RETURNS'), type: 'EXPENSE', debit: 0, credit: '590.00' },
    { account: acc('6010', 'Utilities', 'EXP_UTILITIES'), type: 'EXPENSE', debit: '62400.00', credit: 0 },
    { account: acc('6020', 'Rent', 'EXP_RENT'), type: 'EXPENSE', debit: '40000.00', credit: 0 },
    { account: acc('6110', 'Cash short / over', 'CASH_SHORT_OVER'), type: 'EXPENSE', debit: '330.00', credit: 0 },
    { account: acc('6090', 'Other', 'EXP_OTHER'), type: 'EXPENSE', debit: 0, credit: 0 },
    { account: acc('1010', 'Cash', 'CASH'), type: 'ASSET', debit: '100000.00', credit: 0 },
  ];

  it('builds income, cost of sales, gross profit, expenses and net profit', () => {
    const pl = plFrom(balances);
    expect(pl.income.map((l) => `${l.account.code}:${f(l.amount)}`)).toEqual(['4100:300000.00', '4200:200000.00', '4950:-10000.00']);
    expect(pl.cogs.map((l) => `${l.account.code}:${f(l.amount)}`)).toEqual(['5000:60000.00', '5010:90000.00', '5100:5000.00', '5200:-590.00']);
    expect(pl.expenses.map((l) => `${l.account.code}:${f(l.amount)}`)).toEqual(['6010:62400.00', '6020:40000.00', '6110:330.00']);
    expect(f(pl.totalIncome)).toBe('490000.00');
    expect(f(pl.totalCogs)).toBe('154410.00');
    expect(f(pl.grossProfit)).toBe('335590.00');
    expect(f(pl.totalExpenses)).toBe('102730.00');
    expect(f(pl.netProfit)).toBe('232860.00');
    expect(pl.grossMarginPct).toBe(68.49);
  });

  it('has a null margin without income and handles an empty book', () => {
    const pl = plFrom([]);
    expect(pl.grossMarginPct).toBeNull();
    expect(f(pl.netProfit)).toBe('0.00');
    expect(pl.income).toEqual([]);
  });

  it('classifies cost of sales by 5xxx code when there is no system key', () => {
    const pl = plFrom([{ account: { code: '5300', name: 'Custom COGS' }, type: 'EXPENSE', debit: 10, credit: 0 }]);
    expect(pl.cogs.length).toBe(1);
    expect(f(pl.netProfit)).toBe('-10.00');
  });

  it('trial balance puts net balances in one column and totals match', () => {
    const tb = trialBalance([
      { account: acc('1010', 'Cash'), type: 'ASSET', debit: '500.00', credit: '100.00' },
      { account: acc('2010', 'AP'), type: 'LIABILITY', debit: 0, credit: '250.00' },
      { account: acc('4100', 'Food'), type: 'INCOME', debit: 0, credit: '150.00' },
      { account: acc('9999', 'Zero'), type: 'EXPENSE', debit: '5', credit: '5' },
    ]);
    expect(tb.rows.map((r) => `${r.account.code}:${f(r.debit)}/${f(r.credit)}`)).toEqual(['1010:400.00/0.00', '2010:0.00/250.00', '4100:0.00/150.00']);
    expect(f(tb.totalDebit)).toBe('400.00');
    expect(f(tb.totalCredit)).toBe('400.00');
    expect(tb.balanced).toBe(true);
  });

  it('trial balance flags an imbalance', () => {
    const tb = trialBalance([{ account: acc('1010', 'Cash'), type: 'ASSET', debit: '10', credit: 0 }]);
    expect(tb.balanced).toBe(false);
  });
});

describe('tallyXml', () => {
  const config = { companyName: 'Pegs & Bottles <Demo>', salesVoucherType: 'Sales', purchaseVoucherType: 'Purchase' };

  it('produces the exact import envelope for a small voucher set', () => {
    const xml = tallyXml(
      [
        {
          kind: 'SALES',
          date: '2026-11-20',
          number: 'JV-000001',
          narration: 'Day close 20 Nov',
          entries: [
            { ledgerName: 'Cash in drawer', debit: '38120.00' },
            { ledgerName: 'Food sales', credit: '36304.76' },
            { ledgerName: 'GST output - CGST', credit: '907.62' },
            { ledgerName: 'GST output - SGST', credit: '907.62' },
          ],
        },
        {
          kind: 'PAYMENT',
          date: new Date('2026-11-24T00:00:00Z'),
          entries: [
            { ledgerName: 'Sunrise Traders', debit: 10000 },
            { ledgerName: 'Bank', credit: 10000 },
            { ledgerName: 'Zero line', debit: 0, credit: 0 },
          ],
        },
      ],
      config,
    );
    expect(xml).toBe(
      [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<ENVELOPE>',
        '  <HEADER>',
        '    <TALLYREQUEST>Import Data</TALLYREQUEST>',
        '  </HEADER>',
        '  <BODY>',
        '    <IMPORTDATA>',
        '      <REQUESTDESC>',
        '        <REPORTNAME>Vouchers</REPORTNAME>',
        '        <STATICVARIABLES>',
        '          <SVCURRENTCOMPANY>Pegs &amp; Bottles &lt;Demo&gt;</SVCURRENTCOMPANY>',
        '        </STATICVARIABLES>',
        '      </REQUESTDESC>',
        '      <REQUESTDATA>',
        '        <TALLYMESSAGE xmlns:UDF="TallyUDF">',
        '          <VOUCHER VCHTYPE="Sales" ACTION="Create" OBJVIEW="Accounting Voucher View">',
        '            <DATE>20261120</DATE>',
        '            <VOUCHERTYPENAME>Sales</VOUCHERTYPENAME>',
        '            <VOUCHERNUMBER>JV-000001</VOUCHERNUMBER>',
        '            <NARRATION>Day close 20 Nov</NARRATION>',
        '            <ALLLEDGERENTRIES.LIST>',
        '              <LEDGERNAME>Cash in drawer</LEDGERNAME>',
        '              <ISDEEMEDPOSITIVE>Yes</ISDEEMEDPOSITIVE>',
        '              <AMOUNT>-38120.00</AMOUNT>',
        '            </ALLLEDGERENTRIES.LIST>',
        '            <ALLLEDGERENTRIES.LIST>',
        '              <LEDGERNAME>Food sales</LEDGERNAME>',
        '              <ISDEEMEDPOSITIVE>No</ISDEEMEDPOSITIVE>',
        '              <AMOUNT>36304.76</AMOUNT>',
        '            </ALLLEDGERENTRIES.LIST>',
        '            <ALLLEDGERENTRIES.LIST>',
        '              <LEDGERNAME>GST output - CGST</LEDGERNAME>',
        '              <ISDEEMEDPOSITIVE>No</ISDEEMEDPOSITIVE>',
        '              <AMOUNT>907.62</AMOUNT>',
        '            </ALLLEDGERENTRIES.LIST>',
        '            <ALLLEDGERENTRIES.LIST>',
        '              <LEDGERNAME>GST output - SGST</LEDGERNAME>',
        '              <ISDEEMEDPOSITIVE>No</ISDEEMEDPOSITIVE>',
        '              <AMOUNT>907.62</AMOUNT>',
        '            </ALLLEDGERENTRIES.LIST>',
        '          </VOUCHER>',
        '        </TALLYMESSAGE>',
        '        <TALLYMESSAGE xmlns:UDF="TallyUDF">',
        '          <VOUCHER VCHTYPE="Payment" ACTION="Create" OBJVIEW="Accounting Voucher View">',
        '            <DATE>20261124</DATE>',
        '            <VOUCHERTYPENAME>Payment</VOUCHERTYPENAME>',
        '            <ALLLEDGERENTRIES.LIST>',
        '              <LEDGERNAME>Sunrise Traders</LEDGERNAME>',
        '              <ISDEEMEDPOSITIVE>Yes</ISDEEMEDPOSITIVE>',
        '              <AMOUNT>-10000.00</AMOUNT>',
        '            </ALLLEDGERENTRIES.LIST>',
        '            <ALLLEDGERENTRIES.LIST>',
        '              <LEDGERNAME>Bank</LEDGERNAME>',
        '              <ISDEEMEDPOSITIVE>No</ISDEEMEDPOSITIVE>',
        '              <AMOUNT>10000.00</AMOUNT>',
        '            </ALLLEDGERENTRIES.LIST>',
        '          </VOUCHER>',
        '        </TALLYMESSAGE>',
        '      </REQUESTDATA>',
        '    </IMPORTDATA>',
        '  </BODY>',
        '</ENVELOPE>',
      ].join('\n'),
    );
  });

  it('uses the configured Sales / Purchase voucher type names and maps the other kinds', () => {
    const xml = tallyXml(
      [
        { kind: 'SALES', date: '2026-11-01', entries: [] },
        { kind: 'PURCHASE', date: '2026-11-01', entries: [] },
        { kind: 'RECEIPT', date: '2026-11-01', entries: [] },
        { kind: 'JOURNAL', date: '2026-11-01', entries: [] },
      ],
      { companyName: '', salesVoucherType: 'Restaurant Sales', purchaseVoucherType: 'Stock Purchase' },
    );
    expect(xml).toContain('<VOUCHERTYPENAME>Restaurant Sales</VOUCHERTYPENAME>');
    expect(xml).toContain('<VOUCHERTYPENAME>Stock Purchase</VOUCHERTYPENAME>');
    expect(xml).toContain('<VOUCHERTYPENAME>Receipt</VOUCHERTYPENAME>');
    expect(xml).toContain('<VOUCHERTYPENAME>Journal</VOUCHERTYPENAME>');
    expect(xml).not.toContain('SVCURRENTCOMPANY');
  });

  it('escapes ledger names, narration and numbers, and strips control characters', () => {
    const xml = tallyXml(
      [{ kind: 'JOURNAL', date: '2026-11-01', number: 'A&B', narration: 'x < y "q" \'s\'\u0001', entries: [{ ledgerName: 'R&D <x>', debit: 1 }] }],
      {},
    );
    expect(xml).toContain('<VOUCHERNUMBER>A&amp;B</VOUCHERNUMBER>');
    expect(xml).toContain('<NARRATION>x &lt; y &quot;q&quot; &apos;s&apos;</NARRATION>');
    expect(xml).toContain('<LEDGERNAME>R&amp;D &lt;x&gt;</LEDGERNAME>');
  });

  it('defaults the voucher type names without config and is valid for no vouchers', () => {
    const xml = tallyXml([]);
    expect(xml).toContain('<REQUESTDATA>\n      </REQUESTDATA>');
    expect(tallyXml([{ kind: 'SALES', date: '2026-11-01', entries: [] }])).toContain('VCHTYPE="Sales"');
  });
});
