import { Prisma } from '@prisma/client';
import { DEFAULT_CHART } from '../accounting-config/default-chart';
import { entryInBook } from './book';

const D = (v: Prisma.Decimal | number | string | null | undefined) => new Prisma.Decimal(v ?? 0);

/** Error code of a rejected promise (apiError body), or null when it resolved. */
export async function codeOf(p: Promise<unknown>): Promise<string | null> {
  try {
    await p;
    return null;
  } catch (e) {
    const r = (e as { getResponse?: () => { code?: string } }).getResponse?.();
    return r?.code ?? `ERR:${(e as Error).message}`;
  }
}

export const TENANT = 't1';
export const OUTLET = 'o1';

/**
 * In-memory stand-in for AccountingRepository: the default chart, journals, day locks, counters and the purchase /
 * day-close reads the posting service needs. Mirrors the semantics the services rely on (unique source slot,
 * ordering, tenant filter ignored: one tenant).
 */
export class FakeAccountingRepo {
  accounts: any[] = [];
  entries: any[] = [];
  locked = new Set<string>(); // `${outletId}|${yyyy-mm-dd}`
  counters = new Map<string, number>();
  seq = 0;
  // purchase / day close data
  grns: any[] = [];
  grnLineRows: any[] = [];
  liquor = new Set<string>();
  vendors: any[] = [];
  bills: any[] = [];
  debitNotes: any[] = [];
  dayCloses: any[] = [];
  orders: any[] = [];
  payments: any[] = [];
  items: any[] = [];
  movements: any[] = [];
  timezone = 'Asia/Kolkata';

  constructor() {
    const idByCode = new Map<string, string>();
    for (const d of DEFAULT_CHART) {
      const id = `a-${d.code}`;
      idByCode.set(d.code, id);
      this.accounts.push({
        id,
        tenantId: TENANT,
        code: d.code,
        name: d.name,
        type: d.type,
        parentId: d.parentCode ? idByCode.get(d.parentCode) ?? null : null,
        isGroup: d.isGroup === true,
        systemKey: d.systemKey ?? null,
        tallyName: null,
        active: true,
      });
    }
  }

  idOf(key: string): string {
    return this.accounts.find((a) => a.systemKey === key).id;
  }

  transaction = async <T>(fn: (tx: unknown) => Promise<T>) => fn({});
  lockJournalNumbering = async () => undefined;

  // accounts
  listAccounts = async () => this.accounts.map((a) => ({ ...a }));
  accountsWithSystemKey = async () => this.accounts.filter((a) => a.systemKey).map((a) => ({ id: a.id, systemKey: a.systemKey }));
  accountsByIds = async (_t: string, ids: string[]) => this.accounts.filter((a) => ids.includes(a.id)).map((a) => ({ ...a }));
  findAccount = async (_t: string, id: string) => this.accounts.find((a) => a.id === id) ?? null;
  findAccountByCode = async (_t: string, code: string) => this.accounts.find((a) => a.code === code) ?? null;
  createAccount = async (data: any) => {
    const row = { id: `a-new-${++this.seq}`, systemKey: null, active: true, ...data };
    this.accounts.push(row);
    return { ...row };
  };
  updateAccount = async (id: string, data: any) => {
    const a = this.accounts.find((x) => x.id === id);
    Object.assign(a, data);
    return { ...a };
  };
  accountHasPostings = async (_t: string, id: string) => this.entries.some((e) => e.lines.some((l: any) => l.accountId === id));

  // journals
  lastJournalNumber = async () => this.entries.map((e) => e.number).sort().pop() ?? null;
  findEntryBySource = async (_tx: unknown, _t: string, source: string, sourceId: string) =>
    this.entries.find((e) => e.source === source && e.sourceId === sourceId) ?? null;
  findEntryById = async (id: string) => this.entries.find((e) => e.id === id) ?? null;
  findReversalOf = async (_tx: unknown, _t: string, id: string) => this.entries.find((e) => e.reversalOfId === id) ?? null;
  createEntry = async (_tx: unknown, e: any) => {
    if (e.sourceId && this.entries.some((x) => x.source === e.source && x.sourceId === e.sourceId)) {
      throw Object.assign(new Error('unique'), { code: 'P2002', meta: { target: ['tenantId', 'source', 'sourceId'] } });
    }
    const row = {
      id: `e-${++this.seq}`,
      createdAt: new Date('2026-11-21T00:00:00Z'),
      ...e,
      lines: e.lines.map((l: any, i: number) => ({ id: `l-${this.seq}-${i}`, entryId: `e-${this.seq}`, tenantId: e.tenantId, bankLineId: null, ...l })),
    };
    this.entries.push(row);
    return row;
  };
  retireSourceId = async (_tx: unknown, id: string, sourceId: string) => {
    this.entries.find((e) => e.id === id).sourceId = sourceId;
  };
  listEntries = async (_t: string, f: any, skip: number, take: number) => {
    let rows = this.entries.filter(
      (e) => (!f.source || e.source === f.source) && (!f.outletId || e.outletId === f.outletId) && (!f.book || entryInBook(f.book, e.outletId)) && (!f.from || e.date >= f.from) && (!f.to || e.date <= f.to),
    );
    rows = [...rows].sort((a, b) => (b.date.getTime() - a.date.getTime()) || (a.number < b.number ? 1 : -1));
    return { rows: rows.slice(skip, skip + take), total: rows.length };
  };
  reversedIdsAmong = async (_t: string, ids: string[]) => new Set(this.entries.filter((e) => e.reversalOfId && ids.includes(e.reversalOfId)).map((e) => e.reversalOfId));

  private lineRows(ids: string[] | null, f: { from?: Date; to?: Date; before?: Date; outletId?: string; partyId?: string; book?: any }) {
    const out: any[] = [];
    for (const e of this.entries) {
      if (f.outletId && e.outletId !== f.outletId) continue;
      if (f.book && !entryInBook(f.book, e.outletId)) continue;
      if (f.from && e.date < f.from) continue;
      if (f.to && e.date > f.to) continue;
      if (f.before && !(e.date < f.before)) continue;
      for (const l of e.lines) {
        if (ids && !ids.includes(l.accountId)) continue;
        if (f.partyId && l.partyId !== f.partyId) continue;
        out.push({ ...l, entry: e });
      }
    }
    return out;
  }
  balancesByAccount = async (_t: string, f: any) => {
    const m = new Map<string, { accountId: string; debit: Prisma.Decimal; credit: Prisma.Decimal }>();
    for (const l of this.lineRows(null, f)) {
      const cur = m.get(l.accountId) ?? { accountId: l.accountId, debit: D(0), credit: D(0) };
      cur.debit = cur.debit.plus(D(l.debit));
      cur.credit = cur.credit.plus(D(l.credit));
      m.set(l.accountId, cur);
    }
    return [...m.values()];
  };
  sumBefore = async (_t: string, ids: string[], before: Date, f: any) => {
    const rows = this.lineRows(ids, { before, ...f });
    return { debit: rows.reduce((a, l) => a.plus(D(l.debit)), D(0)), credit: rows.reduce((a, l) => a.plus(D(l.credit)), D(0)) };
  };
  ledgerLines = async (_t: string, ids: string[], f: any) =>
    this.lineRows(ids, f).sort((a, b) => (a.entry.date.getTime() - b.entry.date.getTime()) || (a.entry.number < b.entry.number ? -1 : a.entry.number > b.entry.number ? 1 : 0));

  // locks, outlet, counters
  isDayLocked = async (outletId: string, date: Date) => this.locked.has(`${outletId}|${date.toISOString().slice(0, 10)}`);
  isAnyDayLocked = async (_t: string, date: Date) => [...this.locked].some((k) => k.endsWith(`|${date.toISOString().slice(0, 10)}`));
  lock(outletId: string, date: string) {
    this.locked.add(`${outletId}|${date}`);
  }
  outletTimezone = async () => this.timezone;
  /** Phase 9: outlet id -> ownership (absent = unknown outlet). */
  ownerships = new Map<string, string>();
  outletOwnership = async (id: string) => (this.ownerships.get(id) as any) ?? null;
  franchiseOutletIds = async () => [...this.ownerships].filter(([, o]) => o === 'FRANCHISE').map(([id]) => id);
  nextCounter = async (_tx: unknown, _t: string, key: string) => {
    const n = (this.counters.get(key) ?? 0) + 1;
    this.counters.set(key, n);
    return n;
  };

  // purchases
  findGrn = async (_tx: unknown, id: string) => this.grns.find((g) => g.id === id) ?? null;
  grnLines = async (_tx: unknown, grnId: string) => this.grnLineRows.filter((l) => l.grnId === grnId);
  liquorItemIds = async (_tx: unknown, ids: string[]) => new Set(ids.filter((i) => this.liquor.has(i)));
  findVendor = async (_tx: unknown, id: string) => this.vendors.find((v) => v.id === id) ?? null;
  findBillByGrn = async (_tx: unknown, _t: string, grnId: string) => this.bills.find((b) => b.grnId === grnId) ?? null;
  createBill = async (_tx: unknown, data: any) => {
    const row = { id: `b-${++this.seq}`, ...data };
    this.bills.push(row);
    return row;
  };
  updateBill = async (_tx: unknown, id: string, data: any) => {
    Object.assign(this.bills.find((b) => b.id === id), data);
  };
  findDebitNote = async (_tx: unknown, id: string) => this.debitNotes.find((d) => d.id === id) ?? null;

  // day close
  findDayClose = async (_tx: unknown, id: string) => this.dayCloses.find((d) => d.id === id) ?? null;
  setDayCloseJournal = async (_tx: unknown, id: string, journalId: string | null) => {
    this.dayCloses.find((d) => d.id === id).journalId = journalId;
  };
  ordersInWindow = async () => this.orders;
  paymentsOfOrders = async () => this.payments;
  itemsOfOrders = async () => this.items;
  movementsOfDay = async () => this.movements;
}

export const setupMock = { ensureChart: async () => undefined } as any;

/** Σ debit and Σ credit of a journal's lines. */
export function totals(entry: { lines: { debit: unknown; credit: unknown }[] }) {
  return {
    debit: entry.lines.reduce((a, l) => a.plus(D(l.debit as any)), D(0)),
    credit: entry.lines.reduce((a, l) => a.plus(D(l.credit as any)), D(0)),
  };
}

/** The line of a journal posted to an account (by system key), as { debit, credit } strings. */
export function lineOf(repo: FakeAccountingRepo, entry: any, key: string, partyId?: string) {
  const id = repo.idOf(key);
  const l = entry.lines.find((x: any) => x.accountId === id && (partyId === undefined || x.partyId === partyId));
  return l ? { debit: D(l.debit).toFixed(2), credit: D(l.credit).toFixed(2) } : null;
}
