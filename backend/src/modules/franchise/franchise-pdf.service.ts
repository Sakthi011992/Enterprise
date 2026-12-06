import { Injectable, Logger } from '@nestjs/common';
import * as Handlebars from 'handlebars';

const TEMPLATE = `
<!DOCTYPE html><html><head>
<meta charset="utf-8">
<style>
  body { font-family: sans-serif; margin: 40px; color: #111; }
  h1 { font-size: 1.4em; margin: 0 0 4px; }
  .meta { display: flex; justify-content: space-between; margin-bottom: 20px; }
  .party { margin-bottom: 4px; }
  table { width: 100%; border-collapse: collapse; margin-top: 20px; }
  th, td { border: 1px solid #ccc; padding: 8px 12px; text-align: left; }
  th { background: #f4f4f5; }
  td.n, th.n { text-align: right; }
  .totals { margin-top: 16px; text-align: right; }
  .totals div { margin: 4px 0; }
  .grand { font-weight: bold; font-size: 1.1em; }
  .muted { color: #555; font-size: 0.9em; }
</style>
</head><body>
<div class="meta">
  <div>
    <h1>Royalty statement</h1>
    <div>{{number}} &middot; {{month}}</div>
    <div class="muted">Period {{periodStart}} to {{periodEnd}} &middot; {{status}}</div>
  </div>
  <div>
    <div class="party"><strong>From:</strong> {{franchisor}}</div>
    <div class="party"><strong>To:</strong> {{franchisee}}</div>
    {{#if gstin}}<div class="party">GSTIN: {{gstin}}</div>{{/if}}
    <div class="party">Outlet: {{outletName}}</div>
  </div>
</div>
<table>
  <thead><tr><th>Description</th><th class="n">Basis</th><th class="n">Rate</th><th class="n">Amount</th></tr></thead>
  <tbody>
    <tr><td>Royalty</td><td class="n">{{netSales}}</td><td class="n">{{royaltyPercent}}%</td><td class="n">{{royaltyAmount}}</td></tr>
    <tr><td>Marketing fee</td><td class="n">{{netSales}}</td><td class="n">{{marketingPercent}}%</td><td class="n">{{marketingAmount}}</td></tr>
  </tbody>
</table>
<div class="totals">
  <div>Net sales for the period: {{netSales}}</div>
  <div>Taxable value: {{taxable}}</div>
  {{#if showCgst}}<div>CGST: {{cgst}}</div><div>SGST: {{sgst}}</div>{{/if}}
  {{#if showIgst}}<div>IGST: {{igst}}</div>{{/if}}
  <div class="grand">Total: {{total}}</div>
  <div>Received: {{amountPaid}} &middot; Due: {{due}}</div>
</div>
{{#if receipts.length}}
<table>
  <thead><tr><th>Receipt date</th><th>Method</th><th>Reference</th><th class="n">Amount</th></tr></thead>
  <tbody>
  {{#each receipts}}<tr><td>{{date}}</td><td>{{method}}</td><td>{{reference}}</td><td class="n">{{amount}}</td></tr>{{/each}}
  </tbody>
</table>
{{/if}}
</body></html>
`;

const compiled = Handlebars.compile(TEMPLATE);

/** Renders a franchise statement as a PDF with the library the invoice PDF uses (Handlebars + Puppeteer). */
@Injectable()
export class FranchisePdfService {
  private readonly logger = new Logger(FranchisePdfService.name);

  async render(data: Record<string, unknown>): Promise<{ buffer: Buffer; contentType: string }> {
    const html = compiled(data);
    try {
      // Dynamic import so the rest of the app boots even if Puppeteer is unavailable.
      const puppeteer = await import('puppeteer');
      const browser = await puppeteer.default.launch({ args: ['--no-sandbox', '--disable-setuid-sandbox'] });
      try {
        const page = await browser.newPage();
        await page.setContent(html, { waitUntil: 'networkidle0' });
        const pdf = await page.pdf({ format: 'A4', printBackground: true });
        return { buffer: Buffer.from(pdf), contentType: 'application/pdf' };
      } finally {
        await browser.close();
      }
    } catch (err) {
      this.logger.warn(`Puppeteer PDF generation failed, falling back to HTML: ${err}`);
      return { buffer: Buffer.from(html, 'utf-8'), contentType: 'text/html; charset=utf-8' };
    }
  }
}
