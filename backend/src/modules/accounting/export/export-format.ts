import { JournalSource, Prisma } from '@prisma/client';
import { isoDate, money, TallyVoucher, TallyVoucherKind } from '../accounting-math';

export interface ExportAccount {
  code: string;
  name: string;
  tallyName: string | null;
}

export interface ExportJournal {
  number: string;
  date: Date | string;
  source: JournalSource;
  narration: string;
  reversalOfId?: string | null;
  lines: {
    accountId: string;
    debit: Prisma.Decimal | number | string;
    credit: Prisma.Decimal | number | string;
    partyType: string | null;
    partyId: string | null;
    memo?: string | null;
  }[];
}

export type AccountLookup = Map<string, ExportAccount>;
/** Key `${partyType}:${partyId}` to the vendor or customer name. */
export type PartyLookup = Map<string, string>;

export const partyKey = (type: string, id: string) => `${type}:${id}`;

/** DAY_CLOSE is Sales, BILL is Purchase, VENDOR_PAYMENT is Payment, HOUSE_SETTLEMENT is Receipt, the rest Journal. */
export function voucherKind(source: JournalSource): TallyVoucherKind {
  switch (source) {
    case 'DAY_CLOSE':
      return 'SALES';
    case 'BILL':
      return 'PURCHASE';
    case 'VENDOR_PAYMENT':
      return 'PAYMENT';
    case 'HOUSE_SETTLEMENT':
      return 'RECEIPT';
    default:
      return 'JOURNAL';
  }
}

/** The Tally ledger name of a line: the vendor or customer name for party lines, else `tallyName ?? name`. */
export function ledgerNameOf(
  line: { accountId: string; partyType: string | null; partyId: string | null },
  accounts: AccountLookup,
  parties: PartyLookup,
): string {
  if (line.partyType && line.partyId) {
    const party = parties.get(partyKey(line.partyType, line.partyId));
    if (party) return party;
  }
  const a = accounts.get(line.accountId);
  return (a?.tallyName?.trim() || a?.name) ?? `Unknown account ${line.accountId}`;
}

/** Journals as Tally vouchers. A reversing entry is always a Journal voucher, whatever its source. */
export function toTallyVouchers(journals: ExportJournal[], accounts: AccountLookup, parties: PartyLookup): TallyVoucher[] {
  return journals.map((j) => ({
    kind: j.reversalOfId ? 'JOURNAL' : voucherKind(j.source),
    date: j.date,
    number: j.number,
    narration: j.narration,
    entries: j.lines.map((l) => ({ ledgerName: ledgerNameOf(l, accounts, parties), debit: l.debit, credit: l.credit })),
  }));
}

// A cell that starts with one of these is read as a formula by spreadsheets.
const FORMULA_START = /^[=+\-@\t\r]/;

function cell(value: string): string {
  const safe = FORMULA_START.test(value) ? `'${value}` : value;
  return /[",\r\n]/.test(safe) ? `"${safe.replace(/"/g, '""')}"` : safe;
}

export const CSV_HEADER = ['Date', 'Number', 'Source', 'Account code', 'Account name', 'Debit', 'Credit', 'Party', 'Narration'];

/** One row per journal line: date, number, source, account code, account name, debit, credit, party, narration. */
export function journalsCsv(journals: ExportJournal[], accounts: AccountLookup, parties: PartyLookup): string {
  const rows: string[] = [CSV_HEADER.join(',')];
  for (const j of journals) {
    for (const l of j.lines) {
      const a = accounts.get(l.accountId);
      const party = l.partyType && l.partyId ? parties.get(partyKey(l.partyType, l.partyId)) ?? '' : '';
      rows.push(
        [
          isoDate(j.date),
          cell(j.number),
          j.source,
          cell(a?.code ?? ''),
          cell(a?.name ?? `Unknown account ${l.accountId}`),
          money(l.debit).toFixed(2),
          money(l.credit).toFixed(2),
          cell(party),
          cell(j.narration),
        ].join(','),
      );
    }
  }
  return rows.join('\r\n') + '\r\n';
}
