import { normalizeGstin, parseDateOnly, resolveStateCode } from './outlet-rules';

describe('normalizeGstin', () => {
  it('upper-cases a valid GSTIN and keeps undefined / clears blank', () => {
    expect(normalizeGstin('33aaaaa0000a1z5')).toBe('33AAAAA0000A1Z5');
    expect(normalizeGstin(undefined)).toBeUndefined();
    expect(normalizeGstin(null)).toBeNull();
    expect(normalizeGstin('  ')).toBeNull();
  });

  it.each(['33AAAAA0000A1Z', '3AAAAAA0000A1Z5X', 'AA1AAAA0000A1Z5', '33AAAAA0000A1Z-'])('refuses %s with GSTIN_INVALID', (v) => {
    expect(() => normalizeGstin(v)).toThrow(expect.objectContaining({ status: 400, response: expect.objectContaining({ code: 'GSTIN_INVALID' }) }));
  });
});

describe('resolveStateCode', () => {
  it('defaults to the first 2 digits of a new GSTIN', () => {
    expect(resolveStateCode(undefined, '33AAAAA0000A1Z5')).toBe('33');
  });
  it('lets an explicit code win and validates it', () => {
    expect(resolveStateCode('29', '33AAAAA0000A1Z5')).toBe('29');
    expect(() => resolveStateCode('3X', null)).toThrow(expect.objectContaining({ response: expect.objectContaining({ code: 'STATE_CODE_INVALID' }) }));
  });
  it('leaves it alone without a GSTIN and clears on null', () => {
    expect(resolveStateCode(undefined, undefined)).toBeUndefined();
    expect(resolveStateCode(null, null)).toBeNull();
  });
});

describe('parseDateOnly', () => {
  it('parses a real date and refuses an impossible one', () => {
    expect(parseDateOnly('2026-11-01').toISOString()).toBe('2026-11-01T00:00:00.000Z');
    expect(() => parseDateOnly('2026-02-31')).toThrow(expect.objectContaining({ response: expect.objectContaining({ code: 'DATE_INVALID' }) }));
  });
});
