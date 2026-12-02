import { Injectable } from '@nestjs/common';
import { BankLineStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Tx = Prisma.TransactionClient;

/** Data access for bank statement lines and the ledger lines they reconcile with (Phase 7 A-D). */
@Injectable()
export class BankRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  accountsBySystemKeys(tx: Tx, keys: string[]) {
    return tx.ledgerAccount.findMany({ where: { systemKey: { in: keys } } });
  }

  accountsByIds(tx: Tx, ids: string[]) {
    return tx.ledgerAccount.findMany({ where: { id: { in: ids } } });
  }

  async existingHashes(tx: Tx, hashes: string[]): Promise<Set<string>> {
    const rows = hashes.length ? await tx.bankStatementLine.findMany({ where: { hash: { in: hashes } }, select: { hash: true } }) : [];
    return new Set(rows.map((r) => r.hash));
  }

  async createLines(tx: Tx, data: Prisma.BankStatementLineCreateManyInput[]): Promise<number> {
    if (!data.length) return 0;
    const r = await tx.bankStatementLine.createMany({ data, skipDuplicates: true });
    return r.count;
  }

  findLine(tx: Tx, id: string) {
    return tx.bankStatementLine.findFirst({ where: { id } });
  }

  findLinesByImport(tx: Tx, importId: string) {
    return tx.bankStatementLine.findMany({ where: { importId }, orderBy: [{ date: 'asc' }, { createdAt: 'asc' }] });
  }

  listLines(tx: Tx, where: { status?: BankLineStatus; from?: Date; to?: Date }, take: number) {
    return tx.bankStatementLine.findMany({
      where: {
        ...(where.status ? { status: where.status } : {}),
        ...(where.from || where.to ? { date: { ...(where.from ? { gte: where.from } : {}), ...(where.to ? { lte: where.to } : {}) } } : {}),
      },
      orderBy: [{ date: 'desc' }, { createdAt: 'desc' }],
      take,
    });
  }

  async countByStatus(tx: Tx): Promise<Record<BankLineStatus, number>> {
    const out: Record<BankLineStatus, number> = { UNMATCHED: 0, MATCHED: 0, IGNORED: 0 };
    for (const status of Object.keys(out) as BankLineStatus[]) out[status] = await tx.bankStatementLine.count({ where: { status } });
    return out;
  }

  updateLine(tx: Tx, id: string, data: Prisma.BankStatementLineUncheckedUpdateInput) {
    return tx.bankStatementLine.update({ where: { id }, data });
  }

  /** Unreconciled ledger lines of one account on entries dated in the range, excluding reversals and reversed entries. */
  async openLines(tx: Tx, accountId: string, from: Date, to: Date, side?: 'DEBIT' | 'CREDIT') {
    const lines = await tx.journalLine.findMany({
      where: {
        accountId,
        bankLineId: null,
        entry: { date: { gte: from, lte: to }, reversalOfId: null },
        ...(side === 'DEBIT' ? { debit: { gt: 0 } } : side === 'CREDIT' ? { credit: { gt: 0 } } : {}),
      },
      include: { entry: true },
      orderBy: [{ entry: { date: 'asc' } }, { id: 'asc' }],
    });
    if (!lines.length) return lines;
    const reversed = await tx.journalEntry.findMany({
      where: { reversalOfId: { in: [...new Set(lines.map((l) => l.entryId))] } },
      select: { reversalOfId: true },
    });
    const gone = new Set(reversed.map((r) => r.reversalOfId));
    return lines.filter((l) => !gone.has(l.entryId));
  }

  journalLinesByIds(tx: Tx, ids: string[]) {
    return tx.journalLine.findMany({ where: { id: { in: ids } }, include: { entry: true } });
  }

  setBankLineId(tx: Tx, journalLineIds: string[], bankLineId: string | null) {
    return tx.journalLine.updateMany({ where: { id: { in: journalLineIds } }, data: { bankLineId } });
  }

  clearBankLineId(tx: Tx, bankLineId: string) {
    return tx.journalLine.updateMany({ where: { bankLineId }, data: { bankLineId: null } });
  }

  linesReconciledWith(tx: Tx, bankLineIds: string[]) {
    return bankLineIds.length ? tx.journalLine.findMany({ where: { bankLineId: { in: bankLineIds } }, include: { entry: true } }) : Promise.resolve([]);
  }

  linesOfEntry(tx: Tx, entryId: string) {
    return tx.journalLine.findMany({ where: { entryId } });
  }

  /** The BANK_MATCH journal posted for a statement line (not yet retagged by an unmatch). */
  findBankMatchEntry(tx: Tx, bankLineId: string) {
    return tx.journalEntry.findFirst({ where: { source: 'BANK_MATCH', sourceId: bankLineId } });
  }

  /** Frees the (source, sourceId) key of a reversed entry so the line can be matched again. */
  retagEntry(tx: Tx, entryId: string, sourceId: string) {
    return tx.journalEntry.update({ where: { id: entryId }, data: { sourceId } });
  }

  createExpense(tx: Tx, data: Prisma.ExpenseUncheckedCreateInput) {
    return tx.expense.create({ data });
  }

  /** Ids (of those given) of entries that a reversing entry points at. */
  async reversedEntryIds(tx: Tx, entryIds: string[]): Promise<Set<string>> {
    if (!entryIds.length) return new Set();
    const rows = await tx.journalEntry.findMany({ where: { reversalOfId: { in: entryIds } }, select: { reversalOfId: true } });
    return new Set(rows.map((r) => r.reversalOfId as string));
  }
}
