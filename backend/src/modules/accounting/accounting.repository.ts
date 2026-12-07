import { Injectable } from '@nestjs/common';
import { AccountType, JournalSource, OutletOwnership, Prisma, StockMovementType } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { BookScope, bookEntryWhere } from './book';

export type Tx = Prisma.TransactionClient;

export interface AccountRow {
  id: string;
  tenantId: string;
  code: string;
  name: string;
  type: AccountType;
  parentId: string | null;
  isGroup: boolean;
  systemKey: string | null;
  tallyName: string | null;
  active: boolean;
}

const ACCOUNT_SELECT = {
  id: true,
  tenantId: true,
  code: true,
  name: true,
  type: true,
  parentId: true,
  isGroup: true,
  systemKey: true,
  tallyName: true,
  active: true,
} as const;

export interface NewJournalLine {
  accountId: string;
  debit: Prisma.Decimal;
  credit: Prisma.Decimal;
  partyType: string | null;
  partyId: string | null;
  memo: string | null;
}

export interface NewJournalEntry {
  tenantId: string;
  outletId: string | null;
  number: string;
  date: Date;
  source: JournalSource;
  sourceId: string | null;
  narration: string;
  reversalOfId: string | null;
  createdById: string | null;
  lines: NewJournalLine[];
}

export interface JournalFilter {
  source?: JournalSource;
  from?: Date;
  to?: Date;
  outletId?: string;
  /** Phase 9: the book the entries must belong to (absent = every entry, as before). */
  book?: BookScope;
}

export interface MovementRow {
  type: StockMovementType;
  qty: Prisma.Decimal;
  unitCost: Prisma.Decimal;
  stockItemId: string;
}

/**
 * Data access for the ledger core. Only this class (and the other repositories) touches Prisma. Methods that take a
 * `tx` run inside the caller's transaction; the others use the shared client (reads that need no snapshot).
 * Every query carries the tenant explicitly on top of the tenant-scope extension.
 */
@Injectable()
export class AccountingRepository {
  constructor(private prisma: PrismaService) {}

  /** Plain client as a transaction-client-shaped handle (the generated delegates are identical). */
  private db(tx?: Tx): Tx {
    return (tx ?? this.prisma) as unknown as Tx;
  }

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  // ---------------------------------------------------------------------------
  // Accounts
  // ---------------------------------------------------------------------------

  listAccounts(tenantId: string, tx?: Tx): Promise<AccountRow[]> {
    return this.db(tx).ledgerAccount.findMany({ where: { tenantId }, select: ACCOUNT_SELECT, orderBy: { code: 'asc' } });
  }

  accountsWithSystemKey(tenantId: string, tx?: Tx): Promise<{ id: string; systemKey: string | null }[]> {
    return this.db(tx).ledgerAccount.findMany({
      where: { tenantId, systemKey: { not: null } },
      select: { id: true, systemKey: true },
    });
  }

  accountsByIds(tenantId: string, ids: string[], tx?: Tx): Promise<AccountRow[]> {
    if (ids.length === 0) return Promise.resolve([]);
    return this.db(tx).ledgerAccount.findMany({ where: { tenantId, id: { in: ids } }, select: ACCOUNT_SELECT });
  }

  findAccount(tenantId: string, id: string, tx?: Tx): Promise<AccountRow | null> {
    return this.db(tx).ledgerAccount.findFirst({ where: { tenantId, id }, select: ACCOUNT_SELECT });
  }

  findAccountByCode(tenantId: string, code: string, tx?: Tx): Promise<AccountRow | null> {
    return this.db(tx).ledgerAccount.findFirst({ where: { tenantId, code }, select: ACCOUNT_SELECT });
  }

  createAccount(
    data: { tenantId: string; code: string; name: string; type: AccountType; parentId: string | null; isGroup: boolean; tallyName: string | null },
    tx?: Tx,
  ): Promise<AccountRow> {
    return this.db(tx).ledgerAccount.create({ data, select: ACCOUNT_SELECT });
  }

  updateAccount(
    id: string,
    data: { code?: string; name?: string; type?: AccountType; parentId?: string | null; tallyName?: string | null; active?: boolean },
    tx?: Tx,
  ): Promise<AccountRow> {
    return this.db(tx).ledgerAccount.update({ where: { id }, data, select: ACCOUNT_SELECT });
  }

  async accountHasPostings(tenantId: string, accountId: string, tx?: Tx): Promise<boolean> {
    const n = await this.db(tx).journalLine.count({ where: { tenantId, accountId } });
    return n > 0;
  }

  // ---------------------------------------------------------------------------
  // Journals
  // ---------------------------------------------------------------------------

  /**
   * Serialises journal numbering (and the idempotency check) per tenant for the rest of the transaction. A unique
   * violation inside a Postgres transaction poisons it, so a retry on P2002 is not possible inside the caller's
   * transaction; the advisory lock makes the clash impossible instead. The unique index stays as the safety net.
   */
  async lockJournalNumbering(tx: Tx, tenantId: string): Promise<void> {
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${`journal:${tenantId}`}, 0))`;
  }

  async lastJournalNumber(tx: Tx, tenantId: string): Promise<string | null> {
    const row = await tx.journalEntry.findFirst({ where: { tenantId }, orderBy: { number: 'desc' }, select: { number: true } });
    return row?.number ?? null;
  }

  findEntryBySource(tx: Tx, tenantId: string, source: JournalSource, sourceId: string) {
    return tx.journalEntry.findFirst({ where: { tenantId, source, sourceId }, include: { lines: true } });
  }

  findEntryById(id: string, tx?: Tx) {
    return this.db(tx).journalEntry.findFirst({ where: { id }, include: { lines: true } });
  }

  findReversalOf(tx: Tx, tenantId: string, entryId: string) {
    return tx.journalEntry.findFirst({ where: { tenantId, reversalOfId: entryId }, select: { id: true, number: true } });
  }

  createEntry(tx: Tx, e: NewJournalEntry) {
    return tx.journalEntry.create({
      data: {
        tenantId: e.tenantId,
        outletId: e.outletId,
        number: e.number,
        date: e.date,
        source: e.source,
        sourceId: e.sourceId,
        narration: e.narration,
        reversalOfId: e.reversalOfId,
        createdById: e.createdById,
        lines: {
          create: e.lines.map((l) => ({
            tenantId: e.tenantId,
            accountId: l.accountId,
            debit: l.debit,
            credit: l.credit,
            partyType: l.partyType,
            partyId: l.partyId,
            memo: l.memo,
          })),
        },
      },
      include: { lines: true },
    });
  }

  /** Frees the (source, sourceId) slot of a reversed entry so the source can be posted again. */
  retireSourceId(tx: Tx, entryId: string, sourceId: string) {
    return tx.journalEntry.update({ where: { id: entryId }, data: { sourceId } });
  }

  private entryWhere(tenantId: string, f: JournalFilter): Prisma.JournalEntryWhereInput {
    return {
      tenantId,
      ...(f.source ? { source: f.source } : {}),
      ...bookEntryWhere(f.book, f.outletId),
      ...(f.from || f.to ? { date: { ...(f.from ? { gte: f.from } : {}), ...(f.to ? { lte: f.to } : {}) } } : {}),
    };
  }

  async listEntries(tenantId: string, f: JournalFilter, skip: number, take: number) {
    const where = this.entryWhere(tenantId, f);
    const [rows, total] = await Promise.all([
      this.prisma.journalEntry.findMany({
        where,
        orderBy: [{ date: 'desc' }, { number: 'desc' }],
        skip,
        take,
        include: { lines: true },
      }),
      this.prisma.journalEntry.count({ where }),
    ]);
    return { rows, total };
  }

  /** Ids of the entries that are reversed by one of `entryIds` (for the "reversed" flag in lists). */
  async reversedIdsAmong(tenantId: string, entryIds: string[]): Promise<Set<string>> {
    if (entryIds.length === 0) return new Set();
    const rows = await this.prisma.journalEntry.findMany({
      where: { tenantId, reversalOfId: { in: entryIds } },
      select: { reversalOfId: true },
    });
    return new Set(rows.map((r) => r.reversalOfId).filter((v): v is string => !!v));
  }

  // ---------------------------------------------------------------------------
  // Balances and the ledger
  // ---------------------------------------------------------------------------

  /** Σ debit and Σ credit per account over entries in [from, to] (either bound optional). */
  async balancesByAccount(tenantId: string, f: { from?: Date; to?: Date; before?: Date; outletId?: string; book?: BookScope }) {
    const entry: Prisma.JournalEntryWhereInput = {
      ...bookEntryWhere(f.book, f.outletId),
      ...(f.from || f.to || f.before
        ? {
            date: {
              ...(f.from ? { gte: f.from } : {}),
              ...(f.to ? { lte: f.to } : {}),
              ...(f.before ? { lt: f.before } : {}),
            },
          }
        : {}),
    };
    const rows = await this.prisma.journalLine.groupBy({
      by: ['accountId'],
      where: { tenantId, entry },
      _sum: { debit: true, credit: true },
    });
    return rows.map((r) => ({
      accountId: r.accountId,
      debit: r._sum.debit ?? new Prisma.Decimal(0),
      credit: r._sum.credit ?? new Prisma.Decimal(0),
    }));
  }

  /** Σ debit and Σ credit of the given accounts' lines dated before `before`. */
  async sumBefore(tenantId: string, accountIds: string[], before: Date, f: { partyId?: string; outletId?: string; book?: BookScope }) {
    const r = await this.prisma.journalLine.aggregate({
      where: {
        tenantId,
        accountId: { in: accountIds },
        ...(f.partyId ? { partyId: f.partyId } : {}),
        entry: { date: { lt: before }, ...bookEntryWhere(f.book, f.outletId) },
      },
      _sum: { debit: true, credit: true },
    });
    return { debit: r._sum.debit ?? new Prisma.Decimal(0), credit: r._sum.credit ?? new Prisma.Decimal(0) };
  }

  /** Lines of the given accounts, oldest first (date, journal number, line order). */
  ledgerLines(tenantId: string, accountIds: string[], f: { from?: Date; to?: Date; partyId?: string; outletId?: string; book?: BookScope }) {
    return this.prisma.journalLine.findMany({
      where: {
        tenantId,
        accountId: { in: accountIds },
        ...(f.partyId ? { partyId: f.partyId } : {}),
        entry: {
          ...bookEntryWhere(f.book, f.outletId),
          ...(f.from || f.to ? { date: { ...(f.from ? { gte: f.from } : {}), ...(f.to ? { lte: f.to } : {}) } } : {}),
        },
      },
      include: { entry: { select: { id: true, number: true, date: true, source: true, narration: true } } },
      orderBy: [{ entry: { date: 'asc' } }, { entry: { number: 'asc' } }, { id: 'asc' }],
    });
  }

  // ---------------------------------------------------------------------------
  // Day lock and outlet
  // ---------------------------------------------------------------------------

  async isDayLocked(outletId: string, date: Date, tx?: Tx): Promise<boolean> {
    const row = await this.db(tx).dayClose.findFirst({
      where: { outletId, kind: 'Z', businessDate: date, lockedAt: { not: null } },
      select: { id: true },
    });
    return row !== null;
  }

  /** True when any outlet of the tenant has the date locked (journals without an outlet). */
  async isAnyDayLocked(tenantId: string, date: Date, tx?: Tx): Promise<boolean> {
    const row = await this.db(tx).dayClose.findFirst({
      where: { tenantId, kind: 'Z', businessDate: date, lockedAt: { not: null } },
      select: { id: true },
    });
    return row !== null;
  }

  async outletTimezone(outletId: string, tx?: Tx): Promise<string> {
    const o = await this.db(tx).outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  /** Phase 9: the outlet's ownership, or null when the outlet does not exist (for this tenant). */
  async outletOwnership(outletId: string): Promise<OutletOwnership | null> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { ownership: true } });
    return o?.ownership ?? null;
  }

  /** Phase 9: ids of the tenant's franchise outlets (their journals are the franchisee's book, not the company's). */
  async franchiseOutletIds(tenantId: string): Promise<string[]> {
    const rows = await this.prisma.outlet.findMany({ where: { tenantId, ownership: 'FRANCHISE' }, select: { id: true } });
    return rows.map((r) => r.id);
  }

  // ---------------------------------------------------------------------------
  // Document counters (BILL, VP)
  // ---------------------------------------------------------------------------

  async nextCounter(tx: Tx, tenantId: string, key: string): Promise<number> {
    const row = await tx.documentCounter.upsert({
      where: { tenantId_key: { tenantId, key } },
      create: { tenantId, key, value: 1 },
      update: { value: { increment: 1 } },
      select: { value: true },
    });
    return row.value;
  }

  // ---------------------------------------------------------------------------
  // Purchases (GRN -> bill, debit notes)
  // ---------------------------------------------------------------------------

  findGrn(tx: Tx, id: string) {
    return tx.goodsReceipt.findFirst({ where: { id } });
  }

  grnLines(tx: Tx, grnId: string) {
    return tx.goodsReceiptLine.findMany({ where: { grnId }, select: { stockItemId: true, invoicedQty: true, rate: true } });
  }

  async liquorItemIds(tx: Tx, stockItemIds: string[]): Promise<Set<string>> {
    if (stockItemIds.length === 0) return new Set();
    const rows = await tx.stockItem.findMany({ where: { id: { in: stockItemIds }, isLiquor: true }, select: { id: true } });
    return new Set(rows.map((r) => r.id));
  }

  findVendor(tx: Tx, id: string) {
    return tx.vendor.findFirst({ where: { id }, select: { id: true, name: true, gstin: true, paymentTermsDays: true } });
  }

  findBillByGrn(tx: Tx, tenantId: string, grnId: string) {
    return tx.vendorBill.findFirst({ where: { tenantId, grnId } });
  }

  createBill(tx: Tx, data: Prisma.VendorBillUncheckedCreateInput) {
    return tx.vendorBill.create({ data });
  }

  updateBill(tx: Tx, id: string, data: Prisma.VendorBillUncheckedUpdateInput) {
    return tx.vendorBill.update({ where: { id }, data });
  }

  findDebitNote(tx: Tx, id: string) {
    return tx.debitNote.findFirst({ where: { id } });
  }

  // ---------------------------------------------------------------------------
  // Day close facts and stock movements
  // ---------------------------------------------------------------------------

  findDayClose(tx: Tx, id: string) {
    return tx.dayClose.findFirst({ where: { id } });
  }

  setDayCloseJournal(tx: Tx, id: string, journalId: string | null) {
    return tx.dayClose.update({ where: { id }, data: { journalId } });
  }

  ordersInWindow(tx: Tx, outletId: string, start: Date, end: Date) {
    return tx.order.findMany({
      where: { outletId, createdAt: { gte: start, lt: end } },
      select: {
        id: true,
        status: true,
        customerId: true,
        serviceCharge: true,
        roundOff: true,
        grandTotal: true,
        taxBreakdown: true,
      },
    });
  }

  paymentsOfOrders(tx: Tx, orderIds: string[]) {
    return tx.payment.findMany({
      where: { orderId: { in: orderIds } },
      select: { orderId: true, paymentMethod: true, amount: true, tipAmount: true, status: true, reference: true },
    });
  }

  itemsOfOrders(tx: Tx, orderIds: string[]) {
    return tx.orderItem.findMany({
      where: { orderId: { in: orderIds } },
      select: { orderId: true, taxClassId: true, grossAmount: true, discountAmount: true, status: true, taxBreakdown: true },
    });
  }

  movementsOfDay(tx: Tx, outletId: string, businessDate: Date, types: StockMovementType[]): Promise<MovementRow[]> {
    return tx.stockMovement.findMany({
      where: { outletId, businessDate, type: { in: types } },
      select: { type: true, qty: true, unitCost: true, stockItemId: true },
    });
  }
}
