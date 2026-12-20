import { Injectable, NotFoundException } from '@nestjs/common';
import { InvoiceStatus, DownloadContext, Prisma } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { BlobStorageService } from '../../common/storage/blob-storage.service';
import { InvoiceNumberService, invoiceSeriesKey } from './invoice-number.service';
import { InvoicePdfService } from './invoice-pdf.service';
import { resolveInvoiceHeader } from './invoice-header';
import { GenerateInvoiceDto, AuditQueryDto } from './dto/invoice.dto';
import { apiError } from '../../common/filters/api-error';

@Injectable()
export class InvoiceService {
  constructor(
    private prisma: PrismaService,
    private blobs: BlobStorageService,
    private numberSvc: InvoiceNumberService,
    private pdfSvc: InvoicePdfService,
  ) {}

  private async resolveProfile(countryCode = 'IN') {
    const profile = await this.prisma.invoiceCountryProfile.findUnique({
      where: { countryCode },
    });
    if (!profile) throw new NotFoundException(`No invoice profile for country: ${countryCode}`);
    return profile;
  }

  async generate(dto: GenerateInvoiceDto, actorId?: string) {
    const order = await this.prisma.order.findUnique({
      where: { id: dto.orderId },
      include: { items: true },
    });
    if (!order) throw new NotFoundException('Order not found');

    // Phase 2: paying an order already issues its invoice. Return that one instead of numbering a duplicate.
    const existing = await this.prisma.invoice.findFirst({ where: { orderId: order.id, status: 'ISSUED' } });
    if (existing) return existing;

    const profile = await this.resolveProfile(dto.countryCode ?? 'IN');

    const seriesKey = invoiceSeriesKey(order.tenantId, profile.numberPrefix);

    return this.prisma.$transaction(async (tx) => {
      const invoiceNumber = await this.numberSvc.next(
        tx,
        profile.id,
        seriesKey,
        profile.numberPrefix,
        profile.resetPeriod,
      );

      const taxBreakdown = this.buildTaxBreakdown(order.items as any[], profile.taxBreakdownMode);

      const header = await this.headerFor(order.tenantId, order.outletId);
      const { buffer, contentHash } = await this.pdfSvc.generate({
        header,
        invoiceNumber,
        orderId: order.id,
        issuedAt: new Date().toLocaleDateString(),
        items: order.items,
        subtotal: order.subtotal.toString(),
        taxAmount: order.taxAmount.toString(),
        grandTotal: order.grandTotal.toString(),
      });

      // Tenant folder: identical PDFs of two tenants never share a blob (Dec 2026).
      const stored = await this.blobs.store(buffer, { mimeType: 'application/pdf', folder: `invoices/${order.tenantId}` });

      return tx.invoice.create({
        data: {
          invoiceNumber,
          seriesKey,
          orderId: order.id,
          countryProfileId: profile.id,
          taxBreakdown,
          subtotal: order.subtotal,
          taxAmount: order.taxAmount,
          grandTotal: order.grandTotal,
          blobPath: stored.blobPath,
          contentHash,
        },
      });
    });
  }

  /** Seller block of the invoice: the outlet's legal name (the business name when none) and GSTIN. */
  private async headerFor(tenantId: string, outletId: string | null) {
    const [tenant, outlet] = await Promise.all([
      this.prisma.tenant.findUnique({ where: { id: tenantId }, select: { name: true } }),
      outletId
        ? this.prisma.outlet.findFirst({
            where: { id: outletId },
            select: { name: true, address: true, legalName: true, gstin: true, stateCode: true },
          })
        : Promise.resolve(null),
    ]);
    return resolveInvoiceHeader(tenant?.name ?? '', outlet);
  }

  /**
   * Gives a paid order its invoice number inside the caller's transaction, with an Invoice row and no
   * PDF (the PDF is produced on demand by generate()). Used by the POS payment flow, which must
   * allocate once, on PAID, and never reuse a number.
   */
  async issueForOrder(
    tx: Prisma.TransactionClient,
    order: {
      id: string;
      subtotal: Prisma.Decimal;
      taxAmount: Prisma.Decimal;
      grandTotal: Prisma.Decimal;
      taxBreakdown: Prisma.JsonValue | null;
    },
    opts: { countryCode: string; invoicePrefix: string; seriesKey: string },
  ): Promise<string> {
    const profile = await tx.invoiceCountryProfile.findUnique({ where: { countryCode: opts.countryCode } });
    if (!profile) throw apiError(409, 'INVOICE_PROFILE_MISSING', `No invoice profile for country: ${opts.countryCode}`);

    const invoiceNumber = await this.numberSvc.next(tx, profile.id, opts.seriesKey, opts.invoicePrefix, profile.resetPeriod);
    await tx.invoice.create({
      data: {
        invoiceNumber,
        seriesKey: opts.seriesKey,
        orderId: order.id,
        countryProfileId: profile.id,
        taxBreakdown: (order.taxBreakdown ?? []) as Prisma.InputJsonValue,
        subtotal: order.subtotal,
        taxAmount: order.taxAmount,
        grandTotal: order.grandTotal,
        blobPath: null,
      },
    });
    return invoiceNumber;
  }

  private buildTaxBreakdown(items: any[], mode: string) {
    if (mode === 'SPLIT_COMPONENTS') {
      return items.map((i) => ({
        item: i.productName,
        cgst: Number(i.taxAmount) / 2,
        sgst: Number(i.taxAmount) / 2,
      }));
    }
    return items.map((i) => ({ item: i.productName, tax: Number(i.taxAmount) }));
  }

  async voidInvoice(id: string) {
    const inv = await this.prisma.invoice.findUnique({ where: { id } });
    if (!inv) throw new NotFoundException('Invoice not found');
    return this.prisma.invoice.update({
      where: { id },
      data: { status: InvoiceStatus.VOIDED, voidedAt: new Date() },
    });
  }

  async findAudit(q: AuditQueryDto) {
    const where: Prisma.InvoiceWhereInput = {
      ...(q.countryCode ? { countryProfile: { countryCode: q.countryCode } } : {}),
      ...(q.status ? { status: q.status as InvoiceStatus } : {}),
      ...(q.invoiceNumber ? { invoiceNumber: { contains: q.invoiceNumber } } : {}),
      ...(q.from || q.to
        ? { issuedAt: { ...(q.from ? { gte: new Date(q.from) } : {}), ...(q.to ? { lte: new Date(q.to) } : {}) } }
        : {}),
    };
    const page = q.page ?? 1;
    const limit = q.limit ?? 20;
    const [data, total] = await this.prisma.$transaction([
      this.prisma.invoice.findMany({
        where,
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { issuedAt: 'desc' },
        include: { countryProfile: { select: { countryCode: true } } },
      }),
      this.prisma.invoice.count({ where }),
    ]);
    return { data, meta: { total, page, limit, pages: Math.ceil(total / limit) } };
  }

  async download(id: string, actorId?: string, ip?: string) {
    const inv = await this.prisma.invoice.findUnique({ where: { id } });
    if (!inv || !inv.blobPath) throw new NotFoundException('Invoice PDF not found');

    await this.prisma.invoiceDownloadLog.create({
      data: { invoiceId: id, context: DownloadContext.SINGLE, actorId, ipAddress: ip },
    });

    const buffer = await this.blobs.read(inv.blobPath);
    return { buffer, invoiceNumber: inv.invoiceNumber };
  }

  async bulkExport(ids: string[]) {
    // Stub: logs and returns IDs — zip assembly to be added
    await Promise.all(
      ids.map((id) =>
        this.prisma.invoiceDownloadLog.create({
          data: { invoiceId: id, context: DownloadContext.BULK_EXPORT },
        }),
      ),
    );
    return { queued: ids.length, ids };
  }
}
