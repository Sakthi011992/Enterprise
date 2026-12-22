/**
 * Translations import/export use exceljs (the xlsx package was dropped, Dec 2026).
 * Export, then import the same file: every key comes back with its value.
 */
import * as ExcelJS from 'exceljs';
import { LocalisationService, readKeyValueRows } from './localisation.service';

function fakePrisma() {
  const values = new Map<string, string>();
  const prisma: any = {
    translationKey: {
      findMany: jest.fn(async () => [
        { key: 'menu.title', description: 'Menu header', values: [{ value: 'मेन्यू' }] },
        { key: 'pay.cta', description: null, values: [] },
      ]),
      upsert: jest.fn(async ({ where }: any) => ({ id: where.key })),
    },
    translationValue: {
      findFirst: jest.fn(async ({ where }: any) => (values.has(where.key.key) ? { id: 'x' } : null)),
      upsert: jest.fn(async ({ create }: any) => {
        values.set(create.keyId, create.value);
        return create;
      }),
    },
  };
  return { prisma, values };
}

describe('translations spreadsheet', () => {
  it('exports a sheet with key, description and value columns that imports back', async () => {
    const { prisma, values } = fakePrisma();
    const svc = new LocalisationService(prisma);
    const file = await svc.exportExcel('hi');
    const rows = await readKeyValueRows(file);
    expect(rows).toEqual([
      { key: 'menu.title', value: 'मेन्यू' },
      { key: 'pay.cta', value: '' },
    ]);
    const result = await svc.importExcel(file, 'hi');
    expect(result).toEqual({ created: 2, updated: 0 });
    expect(values.get('menu.title')).toBe('मेन्यू');
  });

  it('finds the key and value columns by name in any order and case, and turns numbers into text', async () => {
    const wb = new ExcelJS.Workbook();
    const ws = wb.addWorksheet('hi');
    ws.addRow(['VALUE', 'Key']);
    ws.addRow([42, 'table.count']);
    const rows = await readKeyValueRows(Buffer.from(await wb.xlsx.writeBuffer()));
    expect(rows).toEqual([{ key: 'table.count', value: '42' }]);
  });

  it('refuses a file that is not a spreadsheet, or has no key column, with 400', async () => {
    await expect(readKeyValueRows(Buffer.from('not a zip'))).rejects.toMatchObject({ status: 400 });
    const wb = new ExcelJS.Workbook();
    wb.addWorksheet('x').addRow(['name', 'value']);
    wb.getWorksheet('x')!.addRow(['a', 'b']);
    await expect(readKeyValueRows(Buffer.from(await wb.xlsx.writeBuffer()))).rejects.toMatchObject({ status: 400 });
  });
});
