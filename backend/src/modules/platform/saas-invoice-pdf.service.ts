import { Injectable, Logger } from '@nestjs/common';
import * as Handlebars from 'handlebars';
import * as crypto from 'crypto';
import { apiError } from '../../common/filters/api-error';
import { PlatformConfig } from './platform-config';
import { money } from './platform-math';
import { BillingRepository } from './billing/billing.repository';

const TEMPLATE = `
<!DOCTYPE html><html><head>
<meta charset="utf-8">
<style>
  body { font-family: sans-serif; margin: 40px; color: #111; }
  h1 { font-size: 1.4em; margin: 0; }
  .seller-name { font-weight: bold; font-size: 1.2em; }
  .meta { display: flex; justify-content: space-between; margin: 20px 0; }
  table { width: 100%; border-collapse: collapse; margin-top: 20px; }
  th, td { border: 1px solid #ccc; padding: 8px 12px; text-align: left; }
  th { background: #f4f4f5; }
  td.num, th.num { text-align: right; }
  .totals { margin-top: 16px; text-align: right; }
  .totals div { margin: 4px 0; }
  .grand { font-weight: bold; font-size: 1.1em; }
  .status { font-weight: bold; }
</style>
</head><body>
<div>
  <div class="seller-name">{{seller.legalName}}</div>
  {{#if seller.address}}<div>{{seller.address}}</div>{{/if}}
  {{#if seller.gstin}}<div>GSTIN: {{seller.gstin}}</div>{{/if}}
</div>
<div class="meta">
  <div><h1>Tax invoice</h1><div>{{number}}</div><div class="status">{{status}}</div></div>
  <div>
    <div>Date: {{issuedAt}}</div><div>Due: {{dueAt}}</div><div>Period: {{periodStart}} to {{periodEnd}}</div>
  </div>
</div>
<div>
  <div><strong>Billed to</strong></div>
  <div>{{buyer.name}}</div>
  {{#if buyer.city}}<div>{{buyer.city}}</div>{{/if}}
  {{#if buyer.gstin}}<div>GSTIN: {{buyer.gstin}}</div>{{/if}}
</div>
<table>
  <thead><tr><th>Description</th><th class="num">Amount (INR)</th></tr></thead>
  <tbody>
  {{#each lines}}<tr><td>{{description}}</td><td class="num">{{amount}}</td></tr>{{/each}}
  </tbody>
</table>
<div class="totals">
  <div>Subtotal: {{subtotal}}</div>
  {{#if showCgst}}<div>CGST 9%: {{cgst}}</div><div>SGST 9%: {{sgst}}</div>{{/if}}
  {{#if showIgst}}<div>IGST 18%: {{igst}}</div>{{/if}}
  <div class="grand">Total: {{total}}</div>
  {{#if paidAt}}<div>Paid on {{paidAt}} ({{paymentMethod}} {{paymentRef}})</div>{{/if}}
</div>
</body></html>
`;

const compiled = Handlebars.compile(TEMPLATE);
const day = (d: Date | null): string | null => (d ? d.toISOString().slice(0, 10) : null);

export interface SaasInvoicePdf {
  buffer: Buffer;
  contentHash: string;
  contentType: 'application/pdf' | 'text/html';
  filename: string;
}

/**
 * SaaS invoice PDF, same approach as `InvoicePdfService` (Handlebars template, Puppeteer loaded on demand, HTML fallback
 * when Puppeteer is unavailable). Exported from PlatformModule so the tenant Subscription module can reuse it:
 * `forInvoice(invoiceId)` loads invoice, tenant and platform identity itself. When called inside a tenant request the
 * tenant scope already restricts the invoice to that tenant; pass `tenantId` to enforce it anywhere else.
 */
@Injectable()
export class SaasInvoicePdfService {
  private readonly logger = new Logger(SaasInvoicePdfService.name);

  constructor(
    private repo: BillingRepository,
    private config: PlatformConfig,
  ) {}

  /** The shape S-C uses: the PDF (or HTML fallback) bytes of an invoice. */
  async render(invoiceId: string): Promise<Buffer> {
    return (await this.forInvoice(invoiceId)).buffer;
  }

  async forInvoice(invoiceId: string, tenantId?: string): Promise<SaasInvoicePdf> {
    const inv = await this.repo.find(invoiceId);
    if (!inv || (tenantId && inv.tenantId !== tenantId)) throw apiError(404, 'INVOICE_NOT_FOUND', 'Invoice not found');
    const [tenant, profile] = await Promise.all([this.repo.tenantInfo(inv.tenantId), this.repo.profileOf(inv.tenantId)]);
    const lines = (Array.isArray(inv.lines) ? inv.lines : []) as { description?: string; amount?: string }[];
    const html = compiled({
      seller: { legalName: this.config.legalName(), address: this.config.address(), gstin: this.config.gstin() },
      buyer: { name: tenant?.name ?? '', city: profile?.city ?? null, gstin: inv.tenantGstin ?? profile?.gstin ?? null },
      number: inv.number,
      status: inv.status,
      issuedAt: day(inv.issuedAt),
      dueAt: day(inv.dueAt),
      periodStart: day(inv.periodStart),
      periodEnd: day(inv.periodEnd),
      lines: lines.map((l) => ({ description: l.description ?? '', amount: money(l.amount ?? 0) })),
      subtotal: money(inv.subtotal),
      cgst: money(inv.cgst),
      sgst: money(inv.sgst),
      igst: money(inv.igst),
      showCgst: Number(inv.cgst) > 0 || Number(inv.sgst) > 0,
      showIgst: Number(inv.igst) > 0,
      total: money(inv.total),
      paidAt: day(inv.paidAt),
      paymentMethod: inv.paymentMethod,
      paymentRef: inv.paymentRef,
    });
    const filename = `${inv.number.replace(/\//g, '-')}.pdf`;
    let buffer: Buffer;
    let contentType: SaasInvoicePdf['contentType'] = 'application/pdf';
    try {
      const puppeteer = await import('puppeteer');
      const browser = await puppeteer.default.launch({ args: ['--no-sandbox', '--disable-setuid-sandbox'] });
      const page = await browser.newPage();
      await page.setContent(html, { waitUntil: 'networkidle0' });
      const pdf = await page.pdf({ format: 'A4', printBackground: true });
      await browser.close();
      buffer = Buffer.from(pdf);
    } catch (err) {
      this.logger.warn(`Puppeteer PDF generation failed, falling back to HTML: ${err}`);
      buffer = Buffer.from(html, 'utf-8');
      contentType = 'text/html';
    }
    return { buffer, contentHash: crypto.createHash('sha256').update(buffer).digest('hex'), contentType, filename };
  }
}
