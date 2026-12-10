import * as ExcelJS from 'exceljs';
import {
  EXPECTED,
  EXPECTED_APPLIED,
  EXPECTED_CATEGORIES,
  EXPECTED_ROWS,
  HEADERS,
  ISSUE_ROWS,
  MENU_ROWS,
  SHEET_NAME,
  UPDATE_NAMES,
  buildMenuWorkbook,
} from '../../../test/fixtures/ai/menu-fixture';

// Names that prisma/seed.ts creates for the default tenant (PRODUCT_DEFS, the Phase 3 paneer tikka, the sample products).
const SEEDED = [
  'House Whisky', 'Single Malt 12Y', 'Premium Lager 650 ml', 'Classic Mojito', 'Old Fashioned', 'House Red Wine', 'Virgin Mojito', 'Cola',
  'Chicken Wings (8 pc)', 'Masala Peanuts', 'Chicken Biryani', 'Paneer Butter Masala', 'Chocolate Brownie', 'Paneer Tikka', 'Coffee', 'Pizza', 'Water Bottle',
];

describe('AI menu fixture (exit test 9)', () => {
  it('has the expected counts', () => {
    expect(EXPECTED).toEqual({ new: 172, update: 10, needsInput: 4 });
    expect(EXPECTED.new + EXPECTED.update + EXPECTED.needsInput).toBe(EXPECTED_ROWS);
    expect(EXPECTED.new + EXPECTED.update).toBe(EXPECTED_APPLIED);
    expect(MENU_ROWS).toHaveLength(186);
    expect(new Set(MENU_ROWS.map((r) => r.category)).size).toBe(EXPECTED_CATEGORIES);
  });

  it('exactly 10 rows match seeded products, all of them listed in UPDATE_NAMES and priced', () => {
    const matches = MENU_ROWS.filter((r) => SEEDED.includes(r.name));
    expect(matches.map((r) => r.name).sort()).toEqual([...UPDATE_NAMES].sort());
    for (const r of matches) expect(r.rate !== undefined || r.ml60 !== undefined).toBe(true);
  });

  it('has four rows with issues: two without a price, one "N/A" and one duplicate', () => {
    const noPrice = MENU_ROWS.filter((r) => [r.rate, r.btlRate, r.ml30, r.ml60].every((v) => v === undefined));
    expect(noPrice).toHaveLength(2);
    expect(MENU_ROWS.filter((r) => r.rate === 'N/A')).toHaveLength(1);
    const keys = MENU_ROWS.map((r) => `${r.category}|${r.name}`);
    expect(keys.length - new Set(keys).size).toBe(1);
    expect(ISSUE_ROWS).toHaveLength(4);
  });

  it('builds a workbook with the headers and one row per menu row', async () => {
    const buffer = await buildMenuWorkbook();
    expect(Buffer.isBuffer(buffer)).toBe(true);
    const wb = new ExcelJS.Workbook();
    await wb.xlsx.load(buffer as unknown as ArrayBuffer);
    const sheet = wb.getWorksheet(SHEET_NAME)!;
    expect(sheet.rowCount).toBe(187);
    expect((sheet.getRow(1).values as unknown[]).slice(1)).toEqual([...HEADERS]);
    expect(sheet.getRow(ISSUE_ROWS[0]).getCell(1).value).toBe(MENU_ROWS[ISSUE_ROWS[0] - 2].name);
  });
});
