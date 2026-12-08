import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { DataExportRepository } from './data-export.repository';
import { buildZip, ZipEntry } from './zip-writer';

export const EXPORT_PAGE = 1000;
/** Per-table cap, to keep the in-memory zip bounded. */
export const EXPORT_MAX_ROWS = 100_000;

/** Column names never exported (secrets and hashes). */
const SECRET_KEY = /hash|secret|token|pin|password/i;

function cell(v: unknown): string {
  if (v === null || v === undefined) return '';
  let s: string;
  if (v instanceof Date) s = v.toISOString();
  else if (v instanceof Prisma.Decimal) s = v.toString();
  else if (typeof v === 'object') s = JSON.stringify(v);
  else s = String(v);
  // Neutralise spreadsheet formulas, then quote when needed.
  if (/^[=+@]/.test(s) || (/^-/.test(s) && /[^0-9.\-eE]/.test(s))) s = `'${s}`;
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

/** CSV with a header row from the union of keys of the rows (stable order); secret-looking columns are dropped. */
export function toCsv(rows: Record<string, unknown>[]): string {
  const keys: string[] = [];
  for (const r of rows) for (const k of Object.keys(r)) if (!keys.includes(k) && !SECRET_KEY.test(k)) keys.push(k);
  const lines = [keys.join(',')];
  for (const r of rows) lines.push(keys.map((k) => cell(r[k])).join(','));
  return `${lines.join('\r\n')}\r\n`;
}

/** The "download my data" zip: one CSV per main table. Built in memory (see zip-writer.ts). */
@Injectable()
export class DataExportService {
  constructor(private repo: DataExportRepository) {}

  async build(tenantId: string, now = new Date()): Promise<{ filename: string; body: Buffer }> {
    const entries: ZipEntry[] = [];
    for (const table of this.repo.readers()) {
      const rows: Record<string, unknown>[] = [];
      for (let skip = 0; skip < EXPORT_MAX_ROWS; skip += EXPORT_PAGE) {
        const page = await table.read({ tenantId, skip, take: EXPORT_PAGE });
        rows.push(...page);
        if (page.length < EXPORT_PAGE) break;
      }
      entries.push({ name: `${table.name}.csv`, data: toCsv(rows) });
    }
    entries.push({
      name: 'README.txt',
      data: `Data export generated ${now.toISOString()}.\r\nOne CSV per table. Secrets (password hashes, PINs, tokens) are not included.\r\n`,
    });
    return { filename: `data-export-${now.toISOString().slice(0, 10)}.zip`, body: buildZip(entries, now) };
  }
}
