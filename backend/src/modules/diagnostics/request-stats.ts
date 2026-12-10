/**
 * Requests per tenant per minute, counted in memory by the request log middleware. The incidents job reads a window
 * of it (errors and failed payments come from stored diagnostic events). Per process; old minutes are dropped.
 */
const MINUTE = 60_000;
const KEEP_MINUTES = 60;

export class RequestStats {
  private byTenant = new Map<string, Map<number, number>>();

  count(tenantId: string, at: Date = new Date()): void {
    const minute = Math.floor(at.getTime() / MINUTE);
    let m = this.byTenant.get(tenantId);
    if (!m) {
      m = new Map();
      this.byTenant.set(tenantId, m);
    }
    m.set(minute, (m.get(minute) ?? 0) + 1);
    if (m.size > KEEP_MINUTES) {
      for (const k of m.keys()) if (k < minute - KEEP_MINUTES) m.delete(k);
    }
  }

  /** Requests in the `windowMs` ending at `now`. */
  window(tenantId: string, now: Date, windowMs: number): number {
    const m = this.byTenant.get(tenantId);
    if (!m) return 0;
    const from = Math.floor((now.getTime() - windowMs) / MINUTE);
    const to = Math.floor(now.getTime() / MINUTE);
    let total = 0;
    for (const [k, v] of m) if (k > from && k <= to) total += v;
    return total;
  }

  tenants(): string[] {
    return [...this.byTenant.keys()];
  }

  reset(): void {
    this.byTenant.clear();
  }
}

export const requestStats = new RequestStats();
