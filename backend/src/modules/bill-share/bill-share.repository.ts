import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

/** Prisma access for bill sharing (Dec 2026): the invoice token, the outbox row and the guest page lookups. */
@Injectable()
export class BillShareRepository {
  constructor(private prisma: PrismaService) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.prisma.$transaction(fn, { timeout: 20_000 });
  }

  /**
   * The live invoice of an order, locked until the transaction ends. The lock makes two quick taps (or two tills)
   * run one after the other, so the second one sees the first one's message and token.
   */
  async lockInvoice(tx: Prisma.TransactionClient, orderId: string) {
    await tx.$queryRaw`SELECT "id" FROM "invoices" WHERE "orderId" = ${orderId} AND "status" = 'ISSUED' FOR UPDATE`;
    return tx.invoice.findFirst({ where: { orderId, status: 'ISSUED' }, orderBy: { issuedAt: 'desc' } });
  }

  setToken(tx: Prisma.TransactionClient, invoiceId: string, publicToken: string) {
    return tx.invoice.update({ where: { id: invoiceId }, data: { publicToken } });
  }

  /** Bill messages of an order, newest first. */
  billMessages(tx: Prisma.TransactionClient, orderId: string) {
    return tx.queueMessage.findMany({ where: { orderId, kind: 'BILL_SHARED', direction: 'OUT' }, orderBy: { createdAt: 'desc' } });
  }

  createBillMessage(
    tx: Prisma.TransactionClient,
    data: { tenantId: string; orderId: string; toE164: string; body: string; vars: Record<string, string> },
  ) {
    return tx.queueMessage.create({
      data: { ...data, channel: 'WHATSAPP', kind: 'BILL_SHARED', direction: 'OUT', status: 'QUEUED', locale: 'en' },
    });
  }

  async customerPhone(tx: Prisma.TransactionClient, customerId: string | null): Promise<string | null> {
    if (!customerId) return null;
    const c = await tx.customer.findUnique({ where: { id: customerId }, select: { phoneE164: true } });
    return c?.phoneE164 ?? null;
  }

  async outletName(tx: Prisma.TransactionClient, outletId: string): Promise<string> {
    const o = await tx.outlet.findUnique({ where: { id: outletId }, select: { name: true } });
    return o?.name ?? '';
  }

  // ------------------------------------------------------------------ guest page (caller sets the system context)

  invoiceByToken(publicToken: string) {
    return this.prisma.invoice.findUnique({ where: { publicToken } });
  }

  async seller(tenantId: string, outletId: string | null) {
    const [tenant, outlet] = await Promise.all([
      this.prisma.tenant.findUnique({ where: { id: tenantId }, select: { name: true } }),
      outletId
        ? this.prisma.outlet.findUnique({
            where: { id: outletId },
            select: { name: true, address: true, legalName: true, gstin: true, stateCode: true },
          })
        : Promise.resolve(null),
    ]);
    return { tenantName: tenant?.name ?? '', outlet };
  }
}
