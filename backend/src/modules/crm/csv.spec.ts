import { headerIndex, looksLikeEmail, parseBirthday, parseCsv, parseFlag, recordOf } from './csv';

describe('parseCsv', () => {
  it('reads plain rows with LF and CRLF, skips blank lines and a BOM', () => {
    expect(parseCsv('﻿a,b\r\n1,2\n\n3,4\n')).toEqual([['a', 'b'], ['1', '2'], ['3', '4']]);
  });
  it('handles quoted commas, doubled quotes and newlines inside quotes', () => {
    expect(parseCsv('name,notes\n"Rao, S","said ""hi""\nthere"\n')).toEqual([['name', 'notes'], ['Rao, S', 'said "hi"\nthere']]);
  });
  it('keeps empty cells and a final row without a newline', () => {
    expect(parseCsv('a,,c\n,,')).toEqual([['a', '', 'c'], ['', '', '']]);
  });
  it('rejects an unterminated quote', () => {
    expect(() => parseCsv('a,"b\n')).toThrow();
  });
});

describe('import helpers', () => {
  it('maps headers regardless of case and ignores unknown columns', () => {
    const idx = headerIndex(['Name', ' Mobile ', 'WhatsApp-Consent', 'junk']);
    expect([...idx.keys()]).toEqual(['name', 'mobile', 'whatsapp_consent']);
    expect(recordOf(['Anita', ' 98765 43210', 'yes', 'x'], idx)).toEqual({ name: 'Anita', mobile: '98765 43210', whatsapp_consent: 'yes' });
  });
  it('parses birthdays in both formats and rejects impossible dates', () => {
    expect(parseBirthday('1990-11-22')).toBe('1990-11-22');
    expect(parseBirthday('22-11')).toBe('2000-11-22');
    expect(parseBirthday('29-02')).toBe('2000-02-29');
    expect(parseBirthday('1999-02-29')).toBeNull();
    expect(parseBirthday('31-04')).toBeNull();
    expect(parseBirthday('soon')).toBeNull();
  });
  it('reads flags and emails', () => {
    expect(['1', 'Yes', 'TRUE', 'y'].every(parseFlag)).toBe(true);
    expect(['', '0', 'no', undefined].some(parseFlag)).toBe(false);
    expect(looksLikeEmail('a@b.in')).toBe(true);
    expect(looksLikeEmail('a@b')).toBe(false);
  });
});
