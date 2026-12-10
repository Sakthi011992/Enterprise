import { buildZip, crc32 } from './zip-writer';
import { toCsv } from './data-export.service';
import { Prisma } from '@prisma/client';

/** Reads a stored zip back: central directory first, then each local file, checking the CRC. */
function readZip(buf: Buffer): Record<string, string> {
  const end = buf.length - 22;
  expect(buf.readUInt32LE(end)).toBe(0x06054b50);
  const count = buf.readUInt16LE(end + 10);
  let p = buf.readUInt32LE(end + 16);
  const out: Record<string, string> = {};
  for (let i = 0; i < count; i++) {
    expect(buf.readUInt32LE(p)).toBe(0x02014b50);
    const crc = buf.readUInt32LE(p + 16);
    const size = buf.readUInt32LE(p + 24);
    const nameLen = buf.readUInt16LE(p + 28);
    const offset = buf.readUInt32LE(p + 42);
    const name = buf.subarray(p + 46, p + 46 + nameLen).toString('utf8');
    expect(buf.readUInt32LE(offset)).toBe(0x04034b50);
    const lNameLen = buf.readUInt16LE(offset + 26);
    const data = buf.subarray(offset + 30 + lNameLen, offset + 30 + lNameLen + size);
    expect(crc32(data)).toBe(crc);
    out[name] = data.toString('utf8');
    p += 46 + nameLen;
  }
  return out;
}

describe('zip writer', () => {
  it('computes the standard CRC-32', () => {
    expect(crc32(Buffer.from('123456789'))).toBe(0xcbf43926);
    expect(crc32(Buffer.alloc(0))).toBe(0);
  });

  it('writes a readable store-only archive with UTF-8 names', () => {
    const zip = buildZip([
      { name: 'a.csv', data: 'x,y\r\n1,2\r\n' },
      { name: 'dir/ü.csv', data: Buffer.from('é') },
      { name: 'empty.txt', data: '' },
    ]);
    expect(readZip(zip)).toEqual({ 'a.csv': 'x,y\r\n1,2\r\n', 'dir/ü.csv': 'é', 'empty.txt': '' });
  });

  it('writes an empty archive', () => {
    expect(buildZip([]).length).toBe(22);
  });
});

describe('toCsv', () => {
  it('writes a header, quotes commas, quotes and newlines, and formats dates, decimals and JSON', () => {
    const csv = toCsv([
      { id: 'a', note: 'x, "y"', at: new Date('2026-12-08T10:00:00Z'), amount: new Prisma.Decimal('12.50'), meta: { k: 1 }, none: null },
      { id: 'b', note: 'line\nbreak', extra: true },
    ]);
    const lines = csv.split('\r\n');
    expect(lines[0]).toBe('id,note,at,amount,meta,none,extra');
    expect(lines[1]).toBe('a,"x, ""y""",2026-12-08T10:00:00.000Z,12.5,"{""k"":1}",,');
    expect(lines[2]).toBe('b,"line\nbreak",,,,,true');
  });

  it('drops secret columns and neutralises spreadsheet formulas', () => {
    const csv = toCsv([{ id: 'a', passwordHash: 'zzz', keyHash: 'k', staffPin: '1', name: '=SUM(A1)', delta: '-5' }]);
    expect(csv.split('\r\n')[0]).toBe('id,name,delta');
    expect(csv.split('\r\n')[1]).toBe("a,'=SUM(A1),-5");
  });

  it('is just a newline for no rows', () => {
    expect(toCsv([])).toBe('\r\n');
  });
});
