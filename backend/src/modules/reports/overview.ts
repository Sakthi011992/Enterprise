// Dashboard overview maths (Dec 2026 redesign, Designer audit PR #30,
// Dashboard option B). Pure: no Nest or Prisma imports, so the spec can call it.

export type OverviewPeriod = 'today' | 'week' | 'month';

export interface OverviewOrderFact {
  createdAt: Date;
  /** subtotal - discount: what the venue sold before tax, service and tips. */
  net: number;
  grand: number;
  covers: number;
}

export interface OverviewItemFact {
  name: string;
  quantity: number;
  revenue: number;
}

export interface OverviewPaymentFact {
  method: string;
  amount: number;
}

export interface Kpi {
  value: number;
  /** Same figure for the comparison window. */
  previous: number;
  /** Rounded % change, or null when there is nothing to compare with. */
  changePct: number | null;
  /** One point per bucket (hour today, day for week and month). */
  spark: number[];
}

/** Rounded % change from [previous] to [value]; null when previous is 0. */
export function pctChange(value: number, previous: number): number | null {
  if (!previous) return null;
  return Math.round(((value - previous) / previous) * 100);
}

const round2 = (v: number) => Math.round(v * 100) / 100;

/** Sums [value] of each fact into [buckets] buckets by [bucketOf] (out of range is dropped). */
export function bucketSums<T>(facts: T[], buckets: number, bucketOf: (f: T) => number, value: (f: T) => number): number[] {
  const out = new Array<number>(buckets).fill(0);
  for (const f of facts) {
    const b = bucketOf(f);
    if (b >= 0 && b < buckets) out[b] = round2(out[b] + value(f));
  }
  return out;
}

/** The four KPI cards: net sales, bills, average bill (grand total / bills) and guests. */
export function buildKpis(
  current: OverviewOrderFact[],
  previous: OverviewOrderFact[],
  buckets: number,
  bucketOf: (f: OverviewOrderFact) => number,
) {
  const sum = (fs: OverviewOrderFact[], pick: (f: OverviewOrderFact) => number) => round2(fs.reduce((s, f) => s + pick(f), 0));
  const avg = (fs: OverviewOrderFact[]) => (fs.length ? round2(sum(fs, (f) => f.grand) / fs.length) : 0);
  const kpi = (value: number, prev: number, spark: number[]): Kpi => ({ value, previous: prev, changePct: pctChange(value, prev), spark });

  const netSpark = bucketSums(current, buckets, bucketOf, (f) => f.net);
  const billSpark = bucketSums(current, buckets, bucketOf, () => 1);
  const guestSpark = bucketSums(current, buckets, bucketOf, (f) => f.covers);
  const grandSpark = bucketSums(current, buckets, bucketOf, (f) => f.grand);
  const avgSpark = grandSpark.map((g, i) => (billSpark[i] ? round2(g / billSpark[i]) : 0));

  return {
    netSales: kpi(sum(current, (f) => f.net), sum(previous, (f) => f.net), netSpark),
    bills: kpi(current.length, previous.length, billSpark),
    avgBill: kpi(avg(current), avg(previous), avgSpark),
    guests: kpi(sum(current, (f) => f.covers), sum(previous, (f) => f.covers), guestSpark),
  };
}

/** Top items by revenue, each with its % change against the comparison window. */
export function topItems(current: OverviewItemFact[], previous: OverviewItemFact[], limit = 5) {
  const group = (fs: OverviewItemFact[]) => {
    const m = new Map<string, { quantity: number; revenue: number }>();
    for (const f of fs) {
      const row = m.get(f.name) ?? { quantity: 0, revenue: 0 };
      row.quantity += f.quantity;
      row.revenue = round2(row.revenue + f.revenue);
      m.set(f.name, row);
    }
    return m;
  };
  const now = group(current);
  const before = group(previous);
  return [...now.entries()]
    .sort((a, b) => b[1].revenue - a[1].revenue)
    .slice(0, limit)
    .map(([name, row]) => ({
      name,
      quantity: row.quantity,
      revenue: row.revenue,
      changePct: pctChange(row.revenue, before.get(name)?.revenue ?? 0),
    }));
}

/** Payment mix: UPI, Cash, Card (credit and debit folded in) and Other, with shares that add to 100. */
export function paymentMix(payments: OverviewPaymentFact[]) {
  const label = (m: string) =>
    m === 'UPI' ? 'UPI' : m === 'CASH' ? 'Cash' : ['CARD', 'CREDIT_CARD', 'DEBIT_CARD'].includes(m) ? 'Card' : 'Other';
  const totals = new Map<string, number>();
  for (const p of payments) totals.set(label(p.method), round2((totals.get(label(p.method)) ?? 0) + p.amount));
  const total = [...totals.values()].reduce((s, v) => s + v, 0);
  const rows = ['UPI', 'Cash', 'Card', 'Other']
    .filter((k) => (totals.get(k) ?? 0) > 0)
    .map((k) => ({ method: k, amount: totals.get(k)!, sharePct: total ? Math.round(((totals.get(k) ?? 0) / total) * 100) : 0 }));
  // Rounding can leave the shares at 99 or 101: the largest row takes the difference.
  const drift = 100 - rows.reduce((s, r) => s + r.sharePct, 0);
  if (rows.length && total && drift !== 0) {
    const big = rows.reduce((a, b) => (b.amount > a.amount ? b : a));
    big.sharePct += drift;
  }
  return { total: round2(total), rows };
}

/** Short labels for each bucket in the outlet's time zone: "7pm" for hours, "Mon 14" for days. */
export function bucketLabels(start: Date, count: number, bucketMs: number, tz: string, kind: 'hour' | 'day'): string[] {
  const hour = new Intl.DateTimeFormat('en-US', { timeZone: tz, hour: 'numeric', hour12: true });
  const day = new Intl.DateTimeFormat('en-GB', { timeZone: tz, weekday: 'short', day: 'numeric' });
  return Array.from({ length: count }, (_, i) => {
    const at = new Date(start.getTime() + i * bucketMs);
    if (kind === 'hour') return hour.format(at).replace(/\s/g, '').toLowerCase();
    const parts = day.formatToParts(at);
    const weekday = parts.find((x) => x.type === 'weekday')?.value ?? '';
    const date = parts.find((x) => x.type === 'day')?.value ?? '';
    return `${weekday} ${date}`;
  });
}
