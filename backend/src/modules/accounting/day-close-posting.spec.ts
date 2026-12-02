import { Prisma } from '@prisma/client';
import { RESERVATION_DEPOSIT_REFERENCE, TAB_DEPOSIT_REFERENCE } from '../payments/payment-references';
import { codeOf, FakeAccountingRepo, OUTLET, setupMock, TENANT, totals } from './accounting-test-kit';
import { LedgerService } from './ledger.service';
import { AccountingPostingService } from './posting.service';
import { DayCloseFacts, DayOrderFact, DayPaymentFact, dayCloseLinesFrom } from './posting-rules';

const D = (v: number | string) => new Prisma.Decimal(v);
const tx = {} as any;

type OrderOpts = {
  status?: string;
  customerId?: string | null;
  serviceCharge?: number;
  roundOff?: number;
  grandTotal?: number;
  items: [string | null, number][];
  tax?: [string, number][];
};
const order = (id: string, o: OrderOpts): DayOrderFact => ({
  id,
  status: (o.status ?? 'PAID') as DayOrderFact['status'],
  customerId: o.customerId ?? null,
  serviceCharge: D(o.serviceCharge ?? 0),
  roundOff: D(o.roundOff ?? 0),
  grandTotal: D(o.grandTotal ?? 0),
  tax: (o.tax ?? []).map(([name, amount]) => ({ name, amount: D(amount) })),
  itemsByClass: o.items.map(([taxClassId, net]) => ({ taxClassId, net: D(net) })),
});
type PayOpts = { status?: string; reference?: string | null; tip?: number };
const pay = (orderId: string, method: string, amount: number, extra: PayOpts = {}): DayPaymentFact => ({
  orderId,
  method,
  amount: D(amount),
  tip: D(extra.tip ?? 0),
  status: (extra.status ?? 'PAID') as DayPaymentFact['status'],
  reference: extra.reference ?? null,
});

/** A whole demo day: every payment method, partial and full refunds, tips, loyalty, both deposit kinds, house charge, VAT, round-off, cash short 330. */
function demoDay(): DayCloseFacts {
  return {
    orders: [
      order('o1', { items: [['tc-food', 1000]], tax: [['CGST', 25], ['SGST', 25]], serviceCharge: 50, grandTotal: 1100 }),
      order('o2', { items: [['tc-liq', 2000]], tax: [['VAT', 240]], grandTotal: 2240 }),
      order('o3', { items: [['tc-bev', 500]], tax: [['CGST', 12.5], ['SGST', 12.5]], grandTotal: 525 }),
      order('o4', { items: [['tc-food', 800.3]], tax: [['CGST', 20.01], ['SGST', 20.01]], roundOff: -0.32, grandTotal: 840, customerId: 'c-hotel' }),
      order('o5', { items: [[null, 400]], tax: [['CGST', 10], ['SGST', 10]], grandTotal: 420 }),
      order('o6', { items: [['tc-food', 600]], tax: [['CGST', 15], ['SGST', 15]], grandTotal: 630 }),
      order('o7', { items: [['tc-food', 1000]], tax: [['CGST', 25], ['SGST', 25]], grandTotal: 1050 }),
      order('o8', { status: 'REFUNDED', items: [['tc-food', 200]], tax: [['CGST', 5], ['SGST', 5]], grandTotal: 210 }),
    ],
    payments: [
      pay('o1', 'CASH', 1000, { tip: 20 }),
      pay('o1', 'UPI', 100),
      pay('o2', 'CARD', 2240, { tip: 50 }),
      pay('o3', 'LOYALTY', 25),
      pay('o3', 'CASH', 500),
      pay('o4', 'HOUSE_ACCOUNT', 840),
      pay('o5', 'CASH', 420, { reference: TAB_DEPOSIT_REFERENCE }),
      pay('o6', 'CARD', 500, { reference: RESERVATION_DEPOSIT_REFERENCE }),
      pay('o6', 'CASH', 130),
      pay('o7', 'UPI', 1050),
      pay('o7', 'UPI', -210, { status: 'REFUNDED' }),
      pay('o8', 'CASH', 210),
      pay('o8', 'CASH', -210, { status: 'REFUNDED' }),
    ],
    cashExpected: D(2070),
    cashCounted: D(1740),
  };
}

const revenueFor = (id: string | null) =>
  ({ 'tc-food': { accountId: 'a-4100' }, 'tc-liq': { accountId: 'a-4200' }, 'tc-bev': { accountId: 'a-4300' } } as any)[id ?? ''] ?? { accountKey: 'SALES_OTHER' };

function net(lines: any[], key: string, repo: FakeAccountingRepo): string {
  const id = repo.idOf(key);
  const t = lines
    .filter((l) => (l.accountId ?? repo.idOf(l.accountKey)) === id)
    .reduce((a, l) => a.plus(D(l.debit ?? 0)).minus(D(l.credit ?? 0)), D(0));
  return t.toFixed(2);
}

describe('DAY_CLOSE posting: full demo day', () => {
  it('balances to the paisa with no warning, and posts every figure to the right account', async () => {
    const repo = new FakeAccountingRepo();
    const { lines, warnings } = dayCloseLinesFrom(demoDay(), { revenueFor });
    expect(warnings).toEqual([]);

    const ledger = new LedgerService(repo as any, setupMock);
    const entry = await ledger.post(tx, { tenantId: TENANT, outletId: OUTLET, date: '2026-11-20', source: 'DAY_CLOSE', sourceId: 'dc1', narration: 'Sales', lines });
    const t = totals(entry);
    expect(t.debit.toFixed(2)).toBe(t.credit.toFixed(2));
    expect(t.debit.toFixed(2)).toBe('6995.32');

    // net = debit - credit
    const n = (k: string) => net(lines, k, repo);
    expect(n('CASH')).toBe('1740.00'); // 2,070 from sales - 330 short
    expect(n('CASH_SHORT_OVER')).toBe('330.00');
    expect(n('UPI_CLEARING')).toBe('940.00'); // 1,150 less the 210 refund
    expect(n('CARD_CLEARING')).toBe('2290.00'); // 2,240 + 50 card tip; the 500 deposit line is not card money
    expect(n('CUSTOMER_DEPOSITS')).toBe('500.00');
    expect(n('LOYALTY_EXPENSE')).toBe('25.00');
    expect(n('AR_HOUSE')).toBe('840.00');
    expect(n('TIPS_PAYABLE')).toBe('-70.00');
    expect(n('SALES_FOOD')).toBe('-3200.30'); // 1,000 + 800.30 + 600 + 800 (o7 less its refund share) + 0 (o8 refunded)
    expect(n('SALES_LIQUOR')).toBe('-2000.00');
    expect(n('SALES_BEVERAGE')).toBe('-500.00');
    expect(n('SALES_OTHER')).toBe('-400.00'); // unmapped tax class falls back
    expect(n('SERVICE_CHARGE')).toBe('-50.00');
    expect(n('GST_OUTPUT_CGST')).toBe('-102.51');
    expect(n('GST_OUTPUT_SGST')).toBe('-102.51');
    expect(n('GST_OUTPUT_IGST')).toBe('-240.00'); // VAT
    expect(n('ROUND_OFF')).toBe('0.32'); // a debit: the day rounded down
    expect(n('SUSPENSE')).toBe('0.00');
  });

  it('puts house charges on the customer sub-ledger and tips on the method that took them', () => {
    const { lines } = dayCloseLinesFrom(demoDay(), { revenueFor });
    const house = lines.find((l) => l.accountKey === 'AR_HOUSE')!;
    expect(house.partyType).toBe('CUSTOMER');
    expect(house.partyId).toBe('c-hotel');
    expect(lines.find((l) => l.accountKey === 'CARD_CLEARING')!.debit!.toFixed(2)).toBe('2290.00');
  });

  it('cash over posts Dr CASH / Cr CASH_SHORT_OVER; no counted figure posts no difference', () => {
    const repo = new FakeAccountingRepo();
    const over = dayCloseLinesFrom({ ...demoDay(), cashCounted: D(2100) }, { revenueFor }).lines;
    expect(net(over, 'CASH_SHORT_OVER', repo)).toBe('-30.00');
    expect(net(over, 'CASH', repo)).toBe('2100.00');
    const none = dayCloseLinesFrom({ ...demoDay(), cashCounted: null }, { revenueFor });
    expect(net(none.lines, 'CASH_SHORT_OVER', repo)).toBe('0.00');
    expect(none.warnings).toEqual([]);
  });

  it('an unbalanced day posts the residual to SUSPENSE with a warning, never throws', () => {
    const repo = new FakeAccountingRepo();
    const facts = demoDay();
    // money taken on an order that never reached a paid status: no revenue for it
    facts.orders.push(order('o9', { status: 'PARTIALLY_PAID', items: [['tc-food', 100]], grandTotal: 100 }));
    facts.payments.push(pay('o9', 'CASH', 40));
    facts.cashExpected = D(2110);
    facts.cashCounted = D(2110 - 330);
    const r = dayCloseLinesFrom(facts, { revenueFor });
    expect(r.warnings).toHaveLength(1);
    expect(r.warnings[0].code).toBe('UNBALANCED_TO_SUSPENSE');
    expect(r.warnings[0].amount).toBe('40.00');
    expect(net(r.lines, 'SUSPENSE', repo)).toBe('-40.00'); // credit
    const dr = r.lines.reduce((a, l) => a.plus(l.debit ?? 0), D(0));
    const cr = r.lines.reduce((a, l) => a.plus(l.credit ?? 0), D(0));
    expect(dr.toFixed(2)).toBe(cr.toFixed(2));
  });

  it('a legacy refund (positive row marked REFUNDED) takes the order out of revenue and payments', () => {
    const repo = new FakeAccountingRepo();
    const facts: DayCloseFacts = {
      orders: [order('a', { status: 'REFUNDED', items: [['tc-food', 100]], tax: [['CGST', 2.5], ['SGST', 2.5]], grandTotal: 105 })],
      payments: [pay('a', 'CASH', 105, { status: 'REFUNDED' })],
      cashExpected: null,
      cashCounted: null,
    };
    const r = dayCloseLinesFrom(facts, { revenueFor });
    expect(r.lines).toEqual([]);
    expect(r.warnings).toEqual([]);
    expect(net(r.lines, 'CASH', repo)).toBe('0.00');
  });

  it('an empty day gives no lines', () => {
    expect(dayCloseLinesFrom({ orders: [], payments: [], cashCounted: D(0), cashExpected: D(0) }, { revenueFor })).toEqual({ lines: [], warnings: [] });
  });
});

// ---------------------------------------------------------------------------
// The service: loads the day, posts DAY_CLOSE + COGS + WASTAGE, idempotent, unlock then re-lock
// ---------------------------------------------------------------------------

function serviceSetup() {
  const repo = new FakeAccountingRepo();
  const ledger = new LedgerService(repo as any, setupMock);
  const config = { get: async () => ({ revenueAccountByTaxClass: { tcf: 'a-4100', tcg: 'a-1000' }, defaultPaymentTermsDays: 30 }) } as any;
  const hooks = { bind: jest.fn() } as any;
  const svc = new AccountingPostingService(repo as any, ledger, config, hooks);

  repo.dayCloses.push({
    id: 'dc1', tenantId: TENANT, outletId: OUTLET, kind: 'Z', businessDate: new Date('2026-11-20T00:00:00Z'),
    totals: { net: '1050.00', cashExpected: '1050.00' }, cashCounted: D(1020), cashExpected: D(1050), createdById: 'u1', lockedById: 'u2', journalId: null,
  });
  repo.orders.push({
    id: 'o1', status: 'PAID', customerId: null, serviceCharge: D(0), roundOff: D(0), grandTotal: D(1050),
    taxBreakdown: [{ name: 'CGST', rate: '2.50', amount: '25.00' }, { name: 'SGST', rate: '2.50', amount: '25.00' }],
  });
  repo.items.push(
    { orderId: 'o1', taxClassId: 'tcf', grossAmount: D(900), discountAmount: D(0), status: 'SERVED' },
    { orderId: 'o1', taxClassId: 'tcg', grossAmount: D(100), discountAmount: D(0), status: 'SERVED' }, // mapped to a group account: falls back
    { orderId: 'o1', taxClassId: 'tcf', grossAmount: D(999), discountAmount: D(0), status: 'VOIDED' },
  );
  repo.payments.push({ orderId: 'o1', paymentMethod: 'CASH', amount: D(1050), tipAmount: D(0), status: 'PAID', reference: null });
  repo.liquor.add('rum');
  repo.movements.push(
    { type: 'SALE', qty: D(-2), unitCost: D(100), stockItemId: 'rum' },
    { type: 'SALE', qty: D(-1), unitCost: D(50), stockItemId: 'rice' },
    { type: 'SALE_REVERSAL', qty: D(1), unitCost: D(50), stockItemId: 'rice' },
    { type: 'WASTAGE', qty: D(-3), unitCost: D(10), stockItemId: 'rice' },
  );
  return { repo, ledger, svc, hooks };
}

describe('AccountingPostingService.onDayLocked', () => {
  it('posts the three journals, links the day close and ignores voided items', async () => {
    const { repo, svc } = serviceSetup();
    const r = await svc.onDayLocked(tx, 'dc1');
    expect(r.warnings).toEqual([]);
    expect(r.journalId).not.toBeNull();
    expect(repo.dayCloses[0].journalId).toBe(r.journalId);
    expect(repo.entries.map((e) => e.source).sort()).toEqual(['COGS', 'DAY_CLOSE', 'WASTAGE']);

    const sales = repo.entries.find((e) => e.source === 'DAY_CLOSE')!;
    const lines = sales.lines.map((l: any) => ({ ...l, accountId: l.accountId }));
    expect(net(lines, 'SALES_FOOD', repo)).toBe('-900.00');
    expect(net(lines, 'SALES_OTHER', repo)).toBe('-100.00');
    expect(net(lines, 'CASH', repo)).toBe('1020.00');
    expect(net(lines, 'CASH_SHORT_OVER', repo)).toBe('30.00');

    const cogs = repo.entries.find((e) => e.source === 'COGS')!;
    expect(net(cogs.lines, 'COGS_LIQUOR', repo)).toBe('200.00');
    expect(net(cogs.lines, 'INVENTORY_LIQUOR', repo)).toBe('-200.00');
    expect(net(cogs.lines, 'COGS_OTHER', repo)).toBe('0.00');
    const waste = repo.entries.find((e) => e.source === 'WASTAGE')!;
    expect(net(waste.lines, 'WASTAGE', repo)).toBe('30.00');
    expect(net(waste.lines, 'INVENTORY_OTHER', repo)).toBe('-30.00');
    for (const e of repo.entries) expect(totals(e).debit.toFixed(2)).toBe(totals(e).credit.toFixed(2));
  });

  it('is idempotent: locking again returns the same journals', async () => {
    const { repo, svc } = serviceSetup();
    const a = await svc.onDayLocked(tx, 'dc1');
    const b = await svc.onDayLocked(tx, 'dc1');
    expect(b.journalId).toBe(a.journalId);
    expect(b.cogsJournalId).toBe(a.cogsJournalId);
    expect(repo.entries).toHaveLength(3);
  });

  it('posts into a locked day (the lock is what triggers it), and re-posts after the journals were reversed (unlock + relock)', async () => {
    const { repo, ledger, svc } = serviceSetup();
    repo.lock(OUTLET, '2026-11-20');
    const a = await svc.onDayLocked(tx, 'dc1');
    for (const src of ['DAY_CLOSE', 'COGS', 'WASTAGE'] as const) await ledger.reverseBySource(tx, TENANT, src, 'dc1', 'unlock');
    const b = await svc.onDayLocked(tx, 'dc1');
    expect(b.journalId).not.toBe(a.journalId);
    expect(repo.dayCloses[0].journalId).toBe(b.journalId);
    expect(repo.entries.filter((e) => !e.reversalOfId)).toHaveLength(6);
  });

  it('warns when the orders do not add up to the Z total, but still posts', async () => {
    const { repo, svc } = serviceSetup();
    repo.dayCloses[0].totals = { net: '999.00' };
    const r = await svc.onDayLocked(tx, 'dc1');
    expect(r.warnings.map((w) => w.code)).toEqual(['TOTALS_MISMATCH']);
    expect(r.journalId).not.toBeNull();
  });

  it('an empty day posts nothing and a missing day close is a 404', async () => {
    const { repo, svc } = serviceSetup();
    repo.orders = [];
    repo.payments = [];
    repo.items = [];
    repo.movements = [];
    repo.dayCloses[0].cashCounted = null;
    const r = await svc.onDayLocked(tx, 'dc1');
    expect(r.journalId).toBeNull();
    expect(repo.entries).toHaveLength(0);
    expect(await codeOf(svc.onDayLocked(tx, 'nope'))).toBe('DAY_CLOSE_NOT_FOUND');
  });

  it('ignores a day close that is not a Z', async () => {
    const { repo, svc } = serviceSetup();
    repo.dayCloses[0].kind = 'X';
    expect((await svc.onDayLocked(tx, 'dc1')).journalId).toBeNull();
  });
});

describe('AccountingPostingService.assertOpen', () => {
  it('throws DAY_LOCKED only for a locked outlet-day, by date or by instant', async () => {
    const { repo, svc } = serviceSetup();
    repo.lock(OUTLET, '2026-11-20');
    expect(await codeOf(svc.assertOpen(OUTLET, '2026-11-20'))).toBe('DAY_LOCKED');
    expect(await codeOf(svc.assertOpen(OUTLET, new Date('2026-11-20T00:00:00Z')))).toBe('DAY_LOCKED');
    expect(await codeOf(svc.assertOpen(OUTLET, '2026-11-21'))).toBeNull();
    expect(await codeOf(svc.assertOpen('other', '2026-11-20'))).toBeNull();
    // 22:00 on 20 Nov IST and 02:00 on 21 Nov IST both belong to business date 20 Nov (05:00 cut-off)
    expect(await codeOf(svc.assertOpenAt(OUTLET, new Date('2026-11-20T16:30:00Z')))).toBe('DAY_LOCKED');
    expect(await codeOf(svc.assertOpenAt(OUTLET, new Date('2026-11-20T20:30:00Z')))).toBe('DAY_LOCKED');
    expect(await codeOf(svc.assertOpenAt(OUTLET, new Date('2026-11-21T01:00:00Z')))).toBeNull(); // 06:30 IST on the 21st
  });
});
