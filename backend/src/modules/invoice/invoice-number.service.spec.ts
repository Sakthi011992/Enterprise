import { InvoiceNumberService, invoiceSeriesKey } from './invoice-number.service';

function fakeTx() {
  const counters = new Map<string, number>();
  const upsert = jest.fn(async ({ where, create, update }: any) => {
    const w = where.countryProfileId_seriesKey_periodKey;
    const key = `${w.countryProfileId}|${w.seriesKey}|${w.periodKey}`;
    const next = counters.has(key) ? counters.get(key)! + update.lastSeq.increment : create.lastSeq;
    counters.set(key, next);
    return { ...w, lastSeq: next };
  });
  return { tx: { invoiceCounter: { upsert } } as any, upsert };
}

describe('invoiceSeriesKey', () => {
  it('is "<tenantId>:<outletId>", legacy without an outlet', () => {
    expect(invoiceSeriesKey('t1', 'o1')).toBe('t1:o1');
    expect(invoiceSeriesKey('t1', null)).toBe('t1:legacy');
    expect(invoiceSeriesKey('t1', undefined)).toBe('t1:legacy');
  });
});

describe('InvoiceNumberService', () => {
  const svc = new InvoiceNumberService();

  it('numbers each outlet series on its own, gap-free', async () => {
    const { tx } = fakeTx();
    const main = invoiceSeriesKey('t1', 'main');
    const roof = invoiceSeriesKey('t1', 'roof');
    const year = String(new Date().getFullYear());
    expect(await svc.next(tx, 'p1', roof, 'RTB', 'CALENDAR_YEAR')).toBe(`RTB/${year}/000001`);
    expect(await svc.next(tx, 'p1', main, 'INV', 'CALENDAR_YEAR')).toBe(`INV/${year}/000001`);
    expect(await svc.next(tx, 'p1', roof, 'RTB', 'CALENDAR_YEAR')).toBe(`RTB/${year}/000002`);
    expect(await svc.next(tx, 'p1', main, 'INV', 'CALENDAR_YEAR')).toBe(`INV/${year}/000002`);
  });

  it('two tenants with the same prefix do not share a counter', async () => {
    const { tx } = fakeTx();
    const a = await svc.next(tx, 'p1', invoiceSeriesKey('tA', 'o1'), 'INV', 'NEVER');
    const b = await svc.next(tx, 'p1', invoiceSeriesKey('tB', 'o1'), 'INV', 'NEVER');
    expect(a).toBe('INV/000001');
    expect(b).toBe('INV/000001');
  });

  it('uses the financial year (April to March) in the number', async () => {
    jest.useFakeTimers().setSystemTime(new Date(2027, 1, 10)); // February 2027 belongs to FY 2026-27
    const { tx } = fakeTx();
    expect(await svc.next(tx, 'p1', 't:o', 'INV', 'FINANCIAL_YEAR')).toBe('INV/2026-27/000001');
    jest.setSystemTime(new Date(2027, 3, 1)); // April 2027 starts FY 2027-28
    expect(await svc.next(tx, 'p1', 't:o', 'INV', 'FINANCIAL_YEAR')).toBe('INV/2027-28/000001');
    jest.useRealTimers();
  });

  it('asks the database for one atomic upsert per number', async () => {
    const { tx, upsert } = fakeTx();
    await svc.next(tx, 'p1', 't:o', 'INV', 'NEVER');
    expect(upsert).toHaveBeenCalledTimes(1);
    expect(upsert.mock.calls[0][0].where).toEqual({
      countryProfileId_seriesKey_periodKey: { countryProfileId: 'p1', seriesKey: 't:o', periodKey: '' },
    });
  });
});
