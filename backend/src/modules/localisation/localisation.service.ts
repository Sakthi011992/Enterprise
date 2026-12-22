import { BadRequestException, Injectable } from '@nestjs/common';
import { PrismaService } from '../../prisma/prisma.service';
import * as ExcelJS from 'exceljs';
import { parseXlsx } from '../ai/sheet-parser';

@Injectable()
export class LocalisationService {
  constructor(private prisma: PrismaService) {}

  async getBundle(locale: string): Promise<Record<string, string>> {
    const values = await this.prisma.translationValue.findMany({
      where: { locale },
      include: { key: true },
    });
    const result: Record<string, string> = {};
    for (const v of values) result[v.key.key] = v.value;
    return result;
  }

  async get(key: string, locale: string): Promise<string> {
    const row = await this.prisma.translationValue.findFirst({
      where: { key: { key }, locale },
    });
    if (row) return row.value;
    if (locale !== 'en') return this.get(key, 'en');
    return key;
  }

  async upsertKey(key: string, description?: string) {
    return this.prisma.translationKey.upsert({
      where: { key },
      create: { key, description },
      update: { description },
    });
  }

  async upsertValue(key: string, locale: string, value: string) {
    const keyRow = await this.upsertKey(key);
    return this.prisma.translationValue.upsert({
      where: { keyId_locale: { keyId: keyRow.id, locale } },
      create: { keyId: keyRow.id, locale, value },
      update: { value },
    });
  }

  async exportExcel(locale: string): Promise<Buffer> {
    const keys = await this.prisma.translationKey.findMany({
      include: { values: { where: { locale } } },
      orderBy: { key: 'asc' },
    });
    const rows = keys.map((k) => ({
      key: k.key,
      description: k.description ?? '',
      value: k.values[0]?.value ?? '',
    }));
    // exceljs instead of the unmaintained xlsx package (Dec 2026).
    const wb = new ExcelJS.Workbook();
    const ws = wb.addWorksheet(locale.slice(0, 31) || 'Sheet1');
    ws.columns = [
      { header: 'key', key: 'key' },
      { header: 'description', key: 'description' },
      { header: 'value', key: 'value' },
    ];
    ws.addRows(rows);
    return Buffer.from(await wb.xlsx.writeBuffer());
  }

  /** Reads the first sheet: a "key" column and a "value" column (header names, any case). */
  async importExcel(buffer: Buffer, locale: string) {
    const rows = await readKeyValueRows(buffer);
    let created = 0;
    let updated = 0;
    for (const row of rows) {
      if (!row.key) continue;
      const existing = await this.prisma.translationValue.findFirst({
        where: { key: { key: row.key }, locale },
      });
      await this.upsertValue(row.key, locale, row.value ?? '');
      existing ? updated++ : created++;
    }
    return { created, updated };
  }

  async setUserLocale(userId: string, locale: string) {
    return this.prisma.userLocalePreference.upsert({
      where: { userId },
      create: { userId, locale },
      update: { locale },
    });
  }
}

/** Rows of { key, value } from the first sheet of an .xlsx file (exceljs; Dec 2026). */
export async function readKeyValueRows(buffer: Buffer): Promise<{ key: string; value: string }[]> {
  let sheets;
  try {
    sheets = await parseXlsx(buffer);
  } catch {
    throw new BadRequestException('That spreadsheet could not be read');
  }
  const sheet = sheets[0];
  if (!sheet) return [];
  const col = (name: string) => sheet.headers.findIndex((h) => String(h).trim().toLowerCase() === name);
  const k = col('key');
  const v = col('value');
  if (k < 0) throw new BadRequestException('The first sheet needs a "key" column');
  const text = (c: unknown) => (c === null || c === undefined ? '' : String(c));
  return sheet.rows.map((r) => ({ key: text(r[k]).trim(), value: v < 0 ? '' : text(r[v]) }));
}
