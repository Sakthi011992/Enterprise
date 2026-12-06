import { Injectable } from '@nestjs/common';
import { FranchiseStatementStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

export type Tx = Prisma.TransactionClient;
const ZERO = new Prisma.Decimal(0);

const OUTLET_SELECT = {
  id: true,
  name: true,
  code: true,
  ownership: true,
  timezone: true,
  legalName: true,
  gstin: true,
  stateCode: true,
  address: true,
  franchise: true,
} as const;

/** Data access for franchise statements, receipts and the statement of account. Only this class touches Prisma. */
@Injectable()
export class FranchiseRepository {
  constructor(private prisma: PrismaService) {}

  /** The plain client as a transaction-client-shaped handle (the generated delegates are identical). */
  private db(tx?: Tx): Tx {
    return (tx ?? this.prisma) as unknown as Tx;
  }

  transaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  outlet(id: string) {
    return this.prisma.outlet.findFirst({ where: { id }, select: OUTLET_SELECT });
  }

  /** Franchise outlets of the tenant (with their agreement) among `ids` (all when omitted). */
  franchiseOutlets(ids?: string[]) {
    return this.prisma.outlet.findMany({
      where: { ownership: 'FRANCHISE', isActive: true, ...(ids ? { id: { in: ids } } : {}) },
      select: OUTLET_SELECT,
      orderBy: { name: 'asc' },
    });
  }

  async tenantName(tenantId: string): Promise<string> {
    const t = await this.prisma.tenant.findUnique({ where: { id: tenantId }, select: { name: true } });
    return t?.name ?? '';
  }

  /** Locked Z closes of the outlet between two business dates (inclusive). */
  lockedCloses(outletId: string, from: Date, to: Date) {
    return this.prisma.dayClose.findMany({
      where: { outletId, kind: 'Z', lockedAt: { not: null }, businessDate: { gte: from, lte: to } },
      select: { businessDate: true, totals: true },
    });
  }

  /** Supply invoices of the outlet: received franchise indents that carry an invoice number. */
  supplyIndents(outletId: string) {
    return this.prisma.indent.findMany({
      where: { toOutletId: outletId, supplyInvoiceNo: { not: null } },
      select: { id: true, supplyInvoiceNo: true, receivedAt: true, total: true },
      orderBy: { receivedAt: 'asc' },
    });
  }

  findIndent(id: string) {
    return this.prisma.indent.findFirst({ where: { id }, select: { id: true, toOutletId: true, supplyInvoiceNo: true, total: true } });
  }

  /** indentId -> Σ receipts booked against that supply invoice. */
  async paidByIndent(outletId: string): Promise<Map<string, Prisma.Decimal>> {
    const rows = await this.prisma.franchiseReceipt.groupBy({
      by: ['indentId'],
      where: { outletId, indentId: { not: null } },
      _sum: { amount: true },
    });
    return new Map(rows.map((r) => [r.indentId as string, r._sum.amount ?? ZERO]));
  }

  async paidForIndent(indentId: string, tx?: Tx): Promise<Prisma.Decimal> {
    const r = await this.db(tx).franchiseReceipt.aggregate({ where: { indentId }, _sum: { amount: true } });
    return r._sum.amount ?? ZERO;
  }

  // ---- statements ----

  findLiveStatement(outletId: string, month: string, tx?: Tx) {
    return this.db(tx).franchiseStatement.findFirst({ where: { outletId, month } });
  }

  countVoided(outletId: string, month: string, tx?: Tx) {
    return this.db(tx).franchiseStatement.count({ where: { outletId, month: { startsWith: `${month}#void-` } } });
  }

  createStatement(tx: Tx, data: Prisma.FranchiseStatementUncheckedCreateInput) {
    return tx.franchiseStatement.create({ data });
  }

  findStatement(id: string, tx?: Tx) {
    return this.db(tx).franchiseStatement.findFirst({ where: { id }, include: { receipts: { orderBy: [{ date: 'asc' }, { createdAt: 'asc' }] } } });
  }

  updateStatement(tx: Tx, id: string, data: Prisma.FranchiseStatementUncheckedUpdateInput) {
    return tx.franchiseStatement.update({ where: { id }, data });
  }

  /** Adds to the amount paid and returns the new row (the caller checks it against the total inside its transaction). */
  addPaid(tx: Tx, id: string, amount: Prisma.Decimal) {
    return tx.franchiseStatement.update({ where: { id }, data: { amountPaid: { increment: amount } } });
  }

  listStatements(outletIds: string[], status?: FranchiseStatementStatus) {
    return this.prisma.franchiseStatement.findMany({
      where: { outletId: { in: outletIds }, ...(status ? { status } : {}) },
      orderBy: [{ month: 'desc' }, { number: 'desc' }],
      take: 200,
    });
  }

  /** ISSUED and PAID statements of the outlet (the statement of account). */
  billedStatements(outletId: string) {
    return this.prisma.franchiseStatement.findMany({ where: { outletId, status: { in: ['ISSUED', 'PAID'] } } });
  }

  // ---- receipts ----

  createReceipt(tx: Tx, data: Prisma.FranchiseReceiptUncheckedCreateInput) {
    return tx.franchiseReceipt.create({ data });
  }

  receiptsOf(outletId: string, statementId?: string) {
    return this.prisma.franchiseReceipt.findMany({
      where: { outletId, ...(statementId ? { statementId } : {}) },
      orderBy: [{ date: 'asc' }, { createdAt: 'asc' }],
    });
  }

  receiptCount(statementId: string, tx?: Tx): Promise<number> {
    return this.db(tx).franchiseReceipt.count({ where: { statementId } });
  }

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }
}
