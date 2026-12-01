/** Minimal RFC 4180 CSV reader and the customer-import row rules. Pure: no I/O. */

/** Splits CSV text into rows of cells. Handles quotes, doubled quotes, CRLF/LF, a BOM and blank lines. */
export function parseCsv(input: string): string[][] {
  const text = input.charCodeAt(0) === 0xfeff ? input.slice(1) : input;
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let quoted = false;
  let touched = false; // the current row has any content (so a lone newline is a blank line)
  const endCell = () => {
    row.push(cell);
    cell = '';
  };
  const endRow = () => {
    endCell();
    if (touched || row.some((c) => c.length > 0)) rows.push(row);
    row = [];
    touched = false;
  };
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"') {
        if (text[i + 1] === '"') {
          cell += '"';
          i++;
        } else quoted = false;
      } else cell += ch;
      continue;
    }
    if (ch === '"' && cell === '') {
      quoted = true;
      touched = true;
    } else if (ch === ',') {
      endCell();
      touched = true;
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      endRow();
    } else {
      cell += ch;
      touched = true;
    }
  }
  if (quoted) throw new Error('Unterminated quoted value');
  if (touched || cell.length > 0 || row.length > 0) endRow();
  return rows;
}

export const IMPORT_HEADERS = ['name', 'mobile', 'email', 'birthday', 'whatsapp_consent', 'sms_consent', 'email_consent'] as const;
export type ImportHeader = (typeof IMPORT_HEADERS)[number];
export type ImportRecord = Partial<Record<ImportHeader, string>>;

/** Maps the header row to column indexes (case and spacing insensitive). Missing optional headers are fine. */
export function headerIndex(header: string[]): Map<ImportHeader, number> {
  const out = new Map<ImportHeader, number>();
  header.forEach((h, i) => {
    const key = h.trim().toLowerCase().replace(/[\s-]+/g, '_') as ImportHeader;
    if ((IMPORT_HEADERS as readonly string[]).includes(key) && !out.has(key)) out.set(key, i);
  });
  return out;
}

export function recordOf(cells: string[], idx: Map<ImportHeader, number>): ImportRecord {
  const rec: ImportRecord = {};
  for (const [key, i] of idx) rec[key] = (cells[i] ?? '').trim();
  return rec;
}

/** "YYYY-MM-DD" or "DD-MM" (year 2000 = unknown). Returns "YYYY-MM-DD" or null when invalid. */
export function parseBirthday(raw: string): string | null {
  const s = raw.trim();
  let y: number;
  let m: number;
  let d: number;
  let match = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(s);
  if (match) {
    [y, m, d] = [Number(match[1]), Number(match[2]), Number(match[3])];
  } else if ((match = /^(\d{1,2})-(\d{1,2})$/.exec(s))) {
    [y, m, d] = [2000, Number(match[2]), Number(match[1])];
  } else return null;
  const probe = new Date(Date.UTC(y, m - 1, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== m - 1 || probe.getUTCDate() !== d) return null;
  return `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}

export function parseFlag(raw: string | undefined): boolean {
  return ['1', 'true', 'yes', 'y'].includes((raw ?? '').trim().toLowerCase());
}

export const looksLikeEmail = (s: string) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s);
