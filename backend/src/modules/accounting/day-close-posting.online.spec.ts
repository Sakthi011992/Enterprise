import { Prisma } from '@prisma/client';
import { FakeAccountingRepo, OUTLET, setupMock, TENANT, totals } from './accounting-test-kit';
import { LedgerService } from './ledger.service';
import { AccountingPostingService } from './posting.service';
import { dayCloseLinesFrom, DayCloseFacts, paymentAccountKey, totalCredit, totalDebit } from './posting-rules';
import { CHARGE_PACKAGING, chargeSnapshot, zeroRated } from '../orders/external-order';

/** Phase 10 N-D: the AGGREGATOR tender and the packaging / delivery-fee charges in the day-close journal. */
const D = (v: number | string) => new Prisma.Decimal(v);
const tx = {} as any;
const revenueFor = (id: string | null) => (id === 'tc-food' ? { accountId: 'a-4100' } : { accountKey: 'SALES_OTHER' }) as any;

describe('paymentAccountKey', () => {
  it('AGGREGATOR goes to the aggregator receivable, not to Suspense', () => {
    expect(paymentAccountKey('AGGREGATOR')).toBe('AGGREGATOR_RECEIVABLE');
    expect(paymentAccountKey('CASH')).toBe('CASH');
    expect(paymentAccountKey('SOMETHING_NEW')).toBe('SUSPENSE');
  });
});

describe('DAY_CLOSE lines of an aggregator order', () => {
  // Swiggy: menu 1,165 after the 50 merchant discount + packaging 30, no tax, paid by AGGREGATOR 1,195.
  const facts = (): DayCloseFacts => ({
    orders: [
      {
        id: 'o1', status: 'CLOSED', customerId: null, serviceCharge: D(0), roundOff: D(0), grandTotal: D(1195), tax: [],
        itemsByClass: [{ taxClassId: 'tc-food', net: D(1165) }], charges: D(30),
      },
    ],
    payments: [{ orderId: 'o1', method: 'AGGREGATOR', amount: D(1195), tip: D(0), status: 'PAID', reference: null }],
    cashCounted: null,
    cashExpected: null,
  });

  it('Dr Aggregator receivable 1,195 / Cr food sales 1,165 + Delivery & packaging charges 30; balanced, no warnings', () => {
    const { lines, warnings } = dayCloseLinesFrom(facts(), { revenueFor });
    expect(warnings).toEqual([]);
    expect(lines.find((l) => l.accountKey === 'AGGREGATOR_RECEIVABLE')!.debit!.toFixed(2)).toBe('1195.00');
    expect(lines.find((l) => l.accountId === 'a-4100')!.credit!.toFixed(2)).toBe('1165.00');
    expect(lines.find((l) => l.accountKey === 'DELIVERY_CHARGES')!.credit!.toFixed(2)).toBe('30.00');
    expect(lines.some((l) => l.accountKey?.startsWith('GST_OUTPUT'))).toBe(false);
    expect(lines.some((l) => l.accountKey === 'SUSPENSE')).toBe(false);
    expect(totalDebit(lines).toFixed(2)).toBe(totalCredit(lines).toFixed(2));
  });

  it('an own order: charges are credited to Delivery & packaging charges and carry their GST output', () => {
    const own: DayCloseFacts = {
      orders: [
        {
          id: 'o2', status: 'CLOSED', customerId: null, serviceCharge: D(0), roundOff: D(0), grandTotal: D(777),
          tax: [{ name: 'CGST', amount: D('18.50') }, { name: 'SGST', amount: D('18.50') }],
          itemsByClass: [{ taxClassId: 'tc-food', net: D(680) }], charges: D(60),
        },
      ],
      payments: [{ orderId: 'o2', method: 'CASH', amount: D(777), tip: D(0), status: 'PAID', reference: null }],
      cashCounted: null,
      cashExpected: null,
    };
    const { lines, warnings } = dayCloseLinesFrom(own, { revenueFor });
    expect(warnings).toEqual([]);
    expect(lines.find((l) => l.accountKey === 'DELIVERY_CHARGES')!.credit!.toFixed(2)).toBe('60.00');
    expect(lines.find((l) => l.accountKey === 'GST_OUTPUT_CGST')!.credit!.toFixed(2)).toBe('18.50');
    expect(totalDebit(lines).toFixed(2)).toBe(totalCredit(lines).toFixed(2));
  });

  it('orders without charges are posted as before', () => {
    const f = facts();
    f.orders[0].charges = undefined;
    f.orders[0].itemsByClass = [{ taxClassId: 'tc-food', net: D(1195) }];
    const { lines } = dayCloseLinesFrom(f, { revenueFor });
    expect(lines.some((l) => l.accountKey === 'DELIVERY_CHARGES')).toBe(false);
  });

  it('a refund takes the charges out in proportion', () => {
    const f = facts();
    f.payments.push({ orderId: 'o1', method: 'AGGREGATOR', amount: D(-119.5), tip: D(0), status: 'REFUNDED', reference: null });
    const { lines } = dayCloseLinesFrom(f, { revenueFor });
    expect(lines.find((l) => l.accountKey === 'DELIVERY_CHARGES')!.credit!.toFixed(2)).toBe('27.00');
    expect(totalDebit(lines).toFixed(2)).toBe(totalCredit(lines).toFixed(2));
  });
});

describe('AccountingPostingService: packaging lines read from the order lines', () => {
  it('splits menu lines (by tax class) from the charge lines', async () => {
    const repo = new FakeAccountingRepo();
    const ledger = new LedgerService(repo as any, setupMock);
    const config = { get: async () => ({ revenueAccountByTaxClass: { tcf: 'a-4100' }, defaultPaymentTermsDays: 30 }) } as any;
    const svc = new AccountingPostingService(repo as any, ledger, config, { bind: jest.fn() } as any);
    repo.dayCloses.push({
      id: 'dc1', tenantId: TENANT, outletId: OUTLET, kind: 'Z', businessDate: new Date('2026-12-05T00:00:00Z'),
      totals: { net: '1195.00', cashExpected: '0.00' }, cashCounted: D(0), cashExpected: D(0), createdById: 'u1', lockedById: 'u2', journalId: null,
    });
    repo.orders.push({ id: 'o1', status: 'CLOSED', customerId: null, serviceCharge: D(0), roundOff: D(0), grandTotal: D(1195), taxBreakdown: [] });
    const eco = zeroRated({ taxClassId: 'tcf', code: 'GST5', name: 'GST', rate: '5.00', inclusive: false, isLiquor: false, components: [] });
    repo.items.push(
      { orderId: 'o1', taxClassId: 'tcf', grossAmount: D(1215), discountAmount: D(50), status: 'NEW', taxBreakdown: { snapshot: eco, components: [] } },
      { orderId: 'o1', taxClassId: null, grossAmount: D(30), discountAmount: D(0), status: 'SERVED', taxBreakdown: { snapshot: chargeSnapshot(CHARGE_PACKAGING, 'Packaging charge', null), components: [] } },
    );
    repo.payments.push({ orderId: 'o1', paymentMethod: 'AGGREGATOR', amount: D(1195), tipAmount: D(0), status: 'PAID', reference: null });

    await svc.onDayLocked(tx, 'dc1');
    const sales = repo.entries.find((e) => e.source === 'DAY_CLOSE')!;
    const net = (key: string) =>
      sales.lines
        .filter((l: any) => l.accountId === repo.idOf(key))
        .reduce((a: Prisma.Decimal, l: any) => a.plus(D(l.debit ?? 0)).minus(D(l.credit ?? 0)), D(0))
        .toFixed(2);
    expect(net('AGGREGATOR_RECEIVABLE')).toBe('1195.00');
    expect(net('DELIVERY_CHARGES')).toBe('-30.00');
    expect(totals(sales).debit.toFixed(2)).toBe(totals(sales).credit.toFixed(2));
  });
});
