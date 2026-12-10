/**
 * Hand-written Prometheus text registry (no dependency). In-memory, per process: counters with labels and one
 * histogram family. `metrics` is a process-wide singleton so the request middleware (installed in main.ts), services
 * and the /metrics controller share it without wiring.
 */
export const DURATION_BUCKETS_MS = [5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000];

type Labels = Record<string, string | number>;

const esc = (v: string | number): string => String(v).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n');
const labelText = (labels: Labels): string => {
  const keys = Object.keys(labels).sort();
  return keys.length ? `{${keys.map((k) => `${k}="${esc(labels[k])}"`).join(',')}}` : '';
};

export class MetricsRegistry {
  private counters = new Map<string, Map<string, { labels: Labels; value: number }>>();
  private help = new Map<string, string>();
  private hist = new Map<string, { labels: Labels; buckets: number[]; sum: number; count: number }>();
  private histName = 'http_request_duration_ms';

  describe(name: string, text: string): void {
    this.help.set(name, text);
  }

  inc(name: string, labels: Labels = {}, by = 1): void {
    let family = this.counters.get(name);
    if (!family) {
      family = new Map();
      this.counters.set(name, family);
    }
    const key = labelText(labels);
    const row = family.get(key);
    if (row) row.value += by;
    else family.set(key, { labels, value: by });
  }

  /** Counter value (0 when unseen). Handy for specs. */
  value(name: string, labels: Labels = {}): number {
    return this.counters.get(name)?.get(labelText(labels))?.value ?? 0;
  }

  observeDuration(route: string, ms: number): void {
    const key = route;
    let h = this.hist.get(key);
    if (!h) {
      h = { labels: { route }, buckets: DURATION_BUCKETS_MS.map(() => 0), sum: 0, count: 0 };
      this.hist.set(key, h);
    }
    DURATION_BUCKETS_MS.forEach((le, i) => {
      if (ms <= le) h!.buckets[i] += 1;
    });
    h.sum += ms;
    h.count += 1;
  }

  reset(): void {
    this.counters.clear();
    this.hist.clear();
  }

  /** Prometheus exposition text. `gauges` are computed by the caller at scrape time. */
  render(gauges: { name: string; help?: string; value: number }[] = []): string {
    const out: string[] = [];
    for (const [name, family] of this.counters) {
      out.push(`# HELP ${name} ${this.help.get(name) ?? name}`, `# TYPE ${name} counter`);
      for (const [key, row] of family) out.push(`${name}${key} ${row.value}`);
    }
    if (this.hist.size) {
      out.push(`# HELP ${this.histName} Request duration in milliseconds`, `# TYPE ${this.histName} histogram`);
      for (const h of this.hist.values()) {
        DURATION_BUCKETS_MS.forEach((le, i) => out.push(`${this.histName}_bucket${labelText({ ...h.labels, le })} ${h.buckets[i]}`));
        out.push(`${this.histName}_bucket${labelText({ ...h.labels, le: '+Inf' })} ${h.count}`);
        out.push(`${this.histName}_sum${labelText(h.labels)} ${h.sum}`, `${this.histName}_count${labelText(h.labels)} ${h.count}`);
      }
    }
    for (const g of gauges) out.push(`# HELP ${g.name} ${g.help ?? g.name}`, `# TYPE ${g.name} gauge`, `${g.name} ${g.value}`);
    return out.join('\n') + '\n';
  }
}

export const metrics = new MetricsRegistry();
metrics.describe('http_requests_total', 'HTTP requests by route and status');
metrics.describe('diag_events_total', 'Stored diagnostic events by severity');
metrics.describe('ai_calls_total', 'AI provider calls');
metrics.describe('whatsapp_sent_total', 'WhatsApp messages sent');
metrics.inc('ai_calls_total', {}, 0);
metrics.inc('whatsapp_sent_total', {}, 0);
