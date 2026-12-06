import { resolveInvoiceHeader } from './invoice-header';

const outlet = { name: 'Pollachi', address: 'Main road', legalName: 'Green Valley Hospitality LLP', gstin: '33AAAAA0000A1Z5', stateCode: '33' };

describe('resolveInvoiceHeader', () => {
  it("uses the outlet's legal name and GSTIN", () => {
    expect(resolveInvoiceHeader('Namma Cafe', outlet)).toEqual({
      legalName: 'Green Valley Hospitality LLP',
      gstin: '33AAAAA0000A1Z5',
      outletName: 'Pollachi',
      address: 'Main road',
      stateCode: '33',
    });
  });

  it('falls back to the tenant name when the outlet has no legal name (or a blank one)', () => {
    expect(resolveInvoiceHeader('Namma Cafe', { ...outlet, legalName: null, gstin: null }).legalName).toBe('Namma Cafe');
    expect(resolveInvoiceHeader('Namma Cafe', { ...outlet, legalName: '  ' }).legalName).toBe('Namma Cafe');
  });

  it('works for an order without an outlet', () => {
    expect(resolveInvoiceHeader('Namma Cafe', null)).toEqual({ legalName: 'Namma Cafe', gstin: null, outletName: null, address: null, stateCode: null });
  });
});
