import * as ExcelJS from 'exceljs';
import type { HoDayCloseLine, HoSummary, HoTopProduct } from './ho.service';
import type { OutletRow } from './ho.repository';

const MONEY = '#,##0.00';

/** The head-office workbook: Summary, Outlets, Top products, Day close (PLAN 2.6). Money cells are numbers. */
export async function buildHoWorkbook(input: {
  summary: HoSummary;
  topProducts: HoTopProduct[];
  dayClose: HoDayCloseLine[];
  outlets: OutletRow[];
}): Promise<Buffer> {
  const { summary } = input;
  const wb = new ExcelJS.Workbook();
  wb.created = new Date();

  const sum = wb.addWorksheet('Summary');
  sum.columns = [
    { header: 'Metric', key: 'k', width: 26 },
    { header: 'Value', key: 'v', width: 18 },
  ];
  const t = summary.totals;
  const rows: [string, string | number | null][] = [
    ['From', summary.from],
    ['To', summary.to],
    ['Compared with', `${summary.compareFrom} to ${summary.compareTo}`],
    ['Net sales', Number(t.netSales)],
    ['Gross sales', Number(t.grossSales)],
    ['Discounts', Number(t.discounts)],
    ['Service charge', Number(t.serviceCharge)],
    ['Tax', Number(t.tax)],
    ['Orders', t.orders],
    ['Covers', t.covers],
    ['Net per cover', Number(t.perCover)],
    ['Voids', t.voidCount],
    ['Void amount', Number(t.voidAmount)],
    ['Food sales', Number(t.foodSales)],
    ['Liquor sales', Number(t.liquorSales)],
    ['Beverage sales', Number(t.beverageSales)],
    ['Other sales', Number(t.otherSales)],
    ['Labour % of net sales', t.labourPercent === null ? null : Number(t.labourPercent)],
    ['Previous period net sales', Number(t.prevNetSales)],
    ['Change vs previous %', t.changePercent === null ? null : Number(t.changePercent)],
  ];
  for (const [k, v] of rows) sum.addRow({ k, v });
  sum.getRow(1).font = { bold: true };
  sum.getColumn('v').numFmt = MONEY;

  const out = wb.addWorksheet('Outlets');
  const cols = ['Outlet', 'Code', 'Kind', 'Ownership', 'Net sales', 'Orders', 'Covers', 'Per cover', 'Voids', 'Void amount', 'Food', 'Liquor', 'Beverage', 'Other', 'Labour %', 'Previous net sales', 'Change %'];
  out.columns = cols.map((c) => ({ header: c, key: c, width: Math.max(12, c.length + 2) }));
  for (const o of summary.outlets) {
    out.addRow([
      o.name, o.code, o.kind, o.ownership, Number(o.netSales), o.orders, o.covers, Number(o.perCover), o.voidCount, Number(o.voidAmount),
      Number(o.foodSales), Number(o.liquorSales), Number(o.beverageSales), Number(o.otherSales),
      o.labourPercent === null ? null : Number(o.labourPercent), Number(o.prevNetSales), o.changePercent === null ? null : Number(o.changePercent),
    ]);
  }
  out.getRow(1).font = { bold: true };
  out.views = [{ state: 'frozen', ySplit: 1 }];

  const nameOf = new Map(input.outlets.map((o) => [o.id, o.code]));
  const top = wb.addWorksheet('Top products');
  const outletCodes = input.outlets.map((o) => o.code);
  top.columns = ['Product', 'Category', 'Qty', 'Revenue', ...outletCodes.map((c) => `Qty ${c}`)].map((h) => ({ header: h, key: h, width: Math.max(12, h.length + 2) }));
  for (const p of input.topProducts) {
    const byCode = new Map(p.byOutlet.map((b) => [nameOf.get(b.outletId) ?? b.outletId, b.qty]));
    top.addRow([p.name, p.categoryName ?? '', p.qty, Number(p.revenue), ...outletCodes.map((c) => byCode.get(c) ?? 0)]);
  }
  top.getRow(1).font = { bold: true };
  top.views = [{ state: 'frozen', ySplit: 1 }];

  const close = wb.addWorksheet('Day close');
  close.columns = ['Outlet', 'Status', 'Cash variance', 'Locked at', 'Locked by'].map((h) => ({ header: h, key: h, width: Math.max(14, h.length + 2) }));
  for (const c of input.dayClose) close.addRow([c.name, c.status, c.cashVariance === null ? null : Number(c.cashVariance), c.lockedAt ?? '', c.lockedBy ?? '']);
  close.getRow(1).font = { bold: true };

  const buf = await wb.xlsx.writeBuffer();
  return Buffer.from(buf as ArrayBuffer);
}
