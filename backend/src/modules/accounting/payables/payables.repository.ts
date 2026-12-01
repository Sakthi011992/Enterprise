import { Injectable } from '@nestjs/common';
import { BillStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

type Db = Prisma.TransactionClient;

/** Data access for vendor bills, payments and allocations. Only this class touches Prisma for payables. */
@Injectable()
export class PayablesRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn);
  }

  async outletTimezone(outletId: string): Promise<string> {
    const o = await this.prisma.outlet.findFirst({ where: { id: outletId }, select: { timezone: true } });
    return o?.timezone ?? 'Asia/Kolkata';
  }

  // ---- vendors and accounts -------------------------------------------------------------

  findVendor(id: string, db: Db = this.prisma) {
    return db.vendor.findFirst({ where: { id }, select: { id: true, name: true, gstin: true, paymentTermsDays: true } });
  }

  async vendorNames(ids: string[]): Promise<Map<string, string>> {
    if (!ids.length) return new Map();
    const rows = await this.prisma.vendor.findMany({ where: { id: { in: ids } }, select: { id: true, name: true } });
    return new Map(rows.map((v) => [v.id, v.name]));
  }

  findAccount(id: string, db: Db = this.prisma) {
    return db.ledgerAccount.findFirst({ where: { id }, select: { id: true, type: true, isGroup: true, active: true, systemKey: true, name: true } });
  }

  accountsByIds(ids: string[], db: Db) {
    return db.ledgerAccount.findMany({ where: { id: { in: ids } }, select: { id: true, systemKey: true } });
  }

  // ---- bills ----------------------------------------------------------------------------

  listBills(filter: { status?: BillStatus; vendorId?: string; dueBefore?: Date }) {
    const where: Prisma.VendorBillWhereInput = {};
    if (filter.status) where.status = filter.status;
    if (filter.vendorId) where.vendorId = filter.vendorId;
    if (filter.dueBefore) where.dueDate = { lte: filter.dueBefore };
    return this.prisma.vendorBill.findMany({ where, orderBy: [{ dueDate: 'asc' }, { number: 'asc' }], take: 500 });
  }

  openBills() {
    return this.prisma.vendorBill.findMany({ where: { status: { in: ['OPEN', 'PARTLY_PAID'] } }, orderBy: { dueDate: 'asc' } });
  }

  findBill(id: string, db: Db = this.prisma) {
    return db.vendorBill.findFirst({ where: { id } });
  }

  findBillByInvoice(vendorId: string, vendorInvoiceNo: string) {
    return this.prisma.vendorBill.findFirst({ where: { vendorId, vendorInvoiceNo, status: { not: 'CANCELLED' } }, select: { id: true, number: true } });
  }

  /** Row locks so a bill edit and a payment allocation cannot interleave. */
  async lockBills(tx: Db, ids: string[]): Promise<void> {
    if (!ids.length) return;
    await tx.$queryRaw`SELECT "id" FROM "vendor_bills" WHERE "id" = ANY(${ids}::text[]) ORDER BY "id" FOR UPDATE`;
  }

  async lockOpenBillsOfVendor(tx: Db, vendorId: string): Promise<void> {
    await tx.$queryRaw`SELECT "id" FROM "vendor_bills" WHERE "vendorId" = ${vendorId} AND "status" IN ('OPEN', 'PARTLY_PAID') ORDER BY "id" FOR UPDATE`;
  }

  openBillsOfVendor(tx: Db, vendorId: string) {
    return tx.vendorBill.findMany({ where: { vendorId, status: { in: ['OPEN', 'PARTLY_PAID'] } }, orderBy: [{ dueDate: 'asc' }, { number: 'asc' }] });
  }

  createBill(tx: Db, data: Prisma.VendorBillUncheckedCreateInput) {
    return tx.vendorBill.create({ data });
  }

  updateBill(tx: Db, id: string, data: Prisma.VendorBillUncheckedUpdateInput) {
    return tx.vendorBill.update({ where: { id }, data });
  }

  allocationsOfBill(billId: string) {
    return this.prisma.vendorPaymentAllocation.findMany({ where: { billId }, include: { payment: true }, orderBy: { payment: { date: 'asc' } } });
  }

  debitNotesOfGrn(grnId: string) {
    return this.prisma.debitNote.findMany({ where: { grnId }, orderBy: { createdAt: 'asc' } });
  }

  findGrn(grnId: string) {
    return this.prisma.goodsReceipt.findFirst({ where: { id: grnId }, select: { id: true, number: true } });
  }

  // ---- payments -------------------------------------------------------------------------

  async nextNumber(tx: Db, tenantId: string, key: string): Promise<number> {
    const row = await tx.documentCounter.upsert({
      where: { tenantId_key: { tenantId, key } },
      create: { tenantId, key, value: 1 },
      update: { value: { increment: 1 } },
      select: { value: true },
    });
    return row.value;
  }

  createPayment(tx: Db, data: Prisma.VendorPaymentUncheckedCreateInput) {
    return tx.vendorPayment.create({ data, include: { allocations: true } });
  }

  createAllocations(tx: Db, rows: { paymentId: string; billId: string; amount: Prisma.Decimal }[]) {
    return tx.vendorPaymentAllocation.createMany({ data: rows });
  }

  listPayments(filter: { vendorId?: string; from?: Date; to?: Date }) {
    const where: Prisma.VendorPaymentWhereInput = {};
    if (filter.vendorId) where.vendorId = filter.vendorId;
    if (filter.from || filter.to) where.date = { ...(filter.from ? { gte: filter.from } : {}), ...(filter.to ? { lte: filter.to } : {}) };
    return this.prisma.vendorPayment.findMany({ where, include: { allocations: true }, orderBy: [{ date: 'desc' }, { number: 'desc' }], take: 300 });
  }

  billNumbers(ids: string[]) {
    return this.prisma.vendorBill.findMany({ where: { id: { in: ids } }, select: { id: true, number: true } });
  }

  /** Cash that left the drawer without its own journal (the vendor payment journal already credits CASH). */
  createDrawerMovement(tx: Db, data: Prisma.CashMovementUncheckedCreateInput) {
    return tx.cashMovement.create({ data });
  }
}
