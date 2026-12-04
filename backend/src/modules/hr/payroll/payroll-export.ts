import * as ExcelJS from 'exceljs';
import {
  PAYROLL_GENERIC_COLUMNS,
  PAYROLL_TALLY_COLUMNS,
  PAYROLL_ZOHO_COLUMNS,
  PayrollRow,
  tallyLines,
  toCsv,
} from '../hr-math';
import { PayrollFormat } from './payroll.dto';

export interface ExportFile {
  filename: string;
  contentType: string;
  body: Buffer | string;
}

export const XLSX_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
export const CSV_TYPE = 'text/csv; charset=utf-8';

/** Generic Excel workbook: one "Payroll" sheet with the generic columns (hours, overtime, leave, tips). */
export async function payrollXlsx(rows: readonly PayrollRow[]): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  wb.created = new Date();
  const ws = wb.addWorksheet('Payroll');
  ws.columns = PAYROLL_GENERIC_COLUMNS.map((c) => ({ header: c.header, key: c.header, width: Math.max(14, c.header.length + 2) }));
  for (const r of rows) ws.addRow(PAYROLL_GENERIC_COLUMNS.map((c) => c.value(r)));
  ws.getRow(1).font = { bold: true };
  ws.views = [{ state: 'frozen', ySplit: 1 }];
  const out = await wb.xlsx.writeBuffer();
  return Buffer.from(out as ArrayBuffer);
}

/** Builds the download for `format`: Excel, Tally attendance-import CSV (long format) or Zoho Payroll CSV. */
export async function buildPayrollFile(format: PayrollFormat, rows: readonly PayrollRow[], from: string, to: string): Promise<ExportFile> {
  const base = `payroll-${from}-to-${to}`;
  switch (format) {
    case 'tally':
      return { filename: `${base}-tally.csv`, contentType: CSV_TYPE, body: toCsv(tallyLines(rows, to), PAYROLL_TALLY_COLUMNS) };
    case 'zoho':
      return { filename: `${base}-zoho.csv`, contentType: CSV_TYPE, body: toCsv(rows, PAYROLL_ZOHO_COLUMNS) };
    default:
      return { filename: `${base}.xlsx`, contentType: XLSX_TYPE, body: await payrollXlsx(rows) };
  }
}
