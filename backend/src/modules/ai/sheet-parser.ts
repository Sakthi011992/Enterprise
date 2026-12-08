import * as ExcelJS from 'exceljs';

export type Cell = string | number | null;

export interface ParsedSheet {
  name: string;
  headers: string[];
  /** All data rows, aligned with `headers`. */
  rows: Cell[][];
  /** 1-based sheet row of each data row (the header row is the first non-empty row). */
  rowNumbers: number[];
}

export interface SheetPreview {
  name: string;
  headers: string[];
  rows: Cell[][];
  rowCount: number;
}

export const PREVIEW_ROWS = 50;

function cellValue(v: unknown): Cell {
  if (v === null || v === undefined) return null;
  if (typeof v === 'number') return v;
  if (typeof v === 'string') {
    const t = v.trim();
    return t === '' ? null : t;
  }
  if (typeof v === 'boolean') return v ? 'Yes' : 'No';
  if (v instanceof Date) return v.toISOString().slice(0, 10);
  if (typeof v === 'object') {
    const o = v as { result?: unknown; text?: unknown; richText?: { text: string }[] };
    if (o.richText) return cellValue(o.richText.map((r) => r.text).join(''));
    if (o.result !== undefined) return cellValue(o.result);
    if (o.text !== undefined) return cellValue(o.text);
  }
  return null;
}

const isEmptyRow = (cells: Cell[]) => cells.every((c) => c === null);

function toSheet(name: string, grid: { rowNumber: number; cells: Cell[] }[]): ParsedSheet | null {
  const nonEmpty = grid.filter((r) => !isEmptyRow(r.cells));
  if (nonEmpty.length === 0) return null;
  const [head, ...data] = nonEmpty;
  const width = Math.max(...nonEmpty.map((r) => r.cells.length));
  const headers = Array.from({ length: width }, (_, i) => {
    const h = head.cells[i];
    return h === null || h === undefined ? '' : String(h).trim();
  });
  // Trailing columns with no header and no data are dropped.
  let last = headers.length - 1;
  while (last >= 0 && headers[last] === '' && data.every((r) => (r.cells[last] ?? null) === null)) last--;
  const cut = last + 1;
  return {
    name,
    headers: headers.slice(0, cut).map((h, i) => (h === '' ? `Column ${i + 1}` : h)),
    rows: data.map((r) => Array.from({ length: cut }, (_, i) => r.cells[i] ?? null)),
    rowNumbers: data.map((r) => r.rowNumber),
  };
}

export async function parseXlsx(buffer: Buffer): Promise<ParsedSheet[]> {
  const wb = new ExcelJS.Workbook();
  await wb.xlsx.load(buffer as unknown as ArrayBuffer);
  const out: ParsedSheet[] = [];
  for (const ws of wb.worksheets) {
    const grid: { rowNumber: number; cells: Cell[] }[] = [];
    ws.eachRow({ includeEmpty: false }, (row, rowNumber) => {
      const cells: Cell[] = [];
      for (let c = 1; c <= ws.columnCount; c++) cells.push(cellValue(row.getCell(c).value));
      grid.push({ rowNumber, cells });
    });
    const sheet = toSheet(ws.name, grid);
    if (sheet) out.push(sheet);
  }
  return out;
}

/** Small RFC 4180 parser: quotes, doubled quotes, CRLF, BOM. */
export function parseCsvText(text: string): string[][] {
  const src = text.replace(/^﻿/, '');
  const rows: string[][] = [];
  let row: string[] = [];
  let field = '';
  let quoted = false;
  for (let i = 0; i < src.length; i++) {
    const ch = src[i];
    if (quoted) {
      if (ch === '"') {
        if (src[i + 1] === '"') {
          field += '"';
          i++;
        } else quoted = false;
      } else field += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') {
      row.push(field);
      field = '';
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && src[i + 1] === '\n') i++;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else field += ch;
  }
  if (field !== '' || row.length > 0) {
    row.push(field);
    rows.push(row);
  }
  return rows;
}

export function parseCsv(buffer: Buffer, name = 'Sheet1'): ParsedSheet[] {
  const grid = parseCsvText(buffer.toString('utf8')).map((cells, i) => ({
    rowNumber: i + 1,
    cells: cells.map((c) => cellValue(c)),
  }));
  const sheet = toSheet(name, grid);
  return sheet ? [sheet] : [];
}

export function previewOf(sheet: ParsedSheet): SheetPreview {
  return { name: sheet.name, headers: sheet.headers, rows: sheet.rows.slice(0, PREVIEW_ROWS), rowCount: sheet.rows.length };
}

/** Text table for the model (xlsx/csv are sent as text, PLAN 2.7). */
export function sheetAsText(p: SheetPreview): string {
  const lines = [`Sheet "${p.name}" (${p.rowCount} rows, first ${p.rows.length} shown)`, p.headers.join(' | ')];
  for (const r of p.rows) lines.push(r.map((c) => (c === null ? '' : String(c))).join(' | '));
  return lines.join('\n');
}
