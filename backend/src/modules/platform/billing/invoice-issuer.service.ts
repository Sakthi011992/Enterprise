import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { INVOICE_DUE_DAYS } from '../platform.constants';
import { PlatformConfig } from '../platform-config';
import { invoiceNumber, nextInvoiceSeq } from '../platform-math';
import { financialYear, InvoiceLine, invoiceSubtotal, saasTax } from '../../saas/saas-math';
import { Tx } from '../tenants/tenants.repository';
import { BillingRepository } from './billing.repository';

export interface IssueInput {
  tenantId: string;
  periodStart: Date;
  periodEnd: Date;
  lines: InvoiceLine[];
  issuedAt: Date;
  tenantStateCode: string | null;
  tenantGstin: string | null;
}

/** Numbers, taxes and stores one SaaS invoice inside the caller's transaction. */
@Injectable()
export class InvoiceIssuer {
  constructor(
    private repo: BillingRepository,
    private config: PlatformConfig,
  ) {}

  /** Creates an ISSUED invoice: number SAAS/<FY>/<seq 4>, GST 18 % from the platform's state, due in 7 days. */
  async issue(tx: Tx, input: IssueInput) {
    const subtotal = invoiceSubtotal(input.lines);
    const tax = saasTax(subtotal, this.config.stateCode(), input.tenantStateCode);
    const fy = financialYear(input.issuedAt);
    const seq = nextInvoiceSeq(await this.repo.numbersInYear(tx, fy), fy);
    return this.repo.createInvoice(tx, {
      tenantId: input.tenantId,
      number: invoiceNumber(fy, seq),
      periodStart: input.periodStart,
      periodEnd: input.periodEnd,
      lines: input.lines.map((l) => ({ kind: l.kind, description: l.description, amount: l.amount.toFixed(2) })) as Prisma.InputJsonValue,
      subtotal,
      cgst: tax.cgst,
      sgst: tax.sgst,
      igst: tax.igst,
      total: tax.total,
      status: 'ISSUED',
      issuedAt: input.issuedAt,
      dueAt: new Date(input.issuedAt.getTime() + INVOICE_DUE_DAYS * 86_400_000),
      tenantGstin: input.tenantGstin,
      tenantStateCode: input.tenantStateCode,
    });
  }
}
