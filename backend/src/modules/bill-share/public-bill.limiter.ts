import { Injectable } from '@nestjs/common';
import { apiError } from '../../common/filters/api-error';

/** Same read limit as the booking page: loose, because guests behind one proxy or venue Wi-Fi share an address. */
export const PUBLIC_BILL_LIMIT = { limit: 120, windowMs: 60_000 } as const;

/** Fixed one-minute window per IP for the guest bill page (Dec 2026). In memory, so it counts per API instance. */
@Injectable()
export class PublicBillLimiter {
  private hits = new Map<string, number>();
  private windowStart = 0;

  /** Clock; tests replace it. */
  now: () => number = Date.now;

  consume(ip: string): void {
    const t = this.now();
    if (t - this.windowStart >= PUBLIC_BILL_LIMIT.windowMs) {
      // A new window drops every counter, so the map cannot grow without end.
      this.hits.clear();
      this.windowStart = t;
    }
    const n = (this.hits.get(ip) ?? 0) + 1;
    this.hits.set(ip, n);
    if (n > PUBLIC_BILL_LIMIT.limit) {
      const retryAfter = Math.max(1, Math.ceil((this.windowStart + PUBLIC_BILL_LIMIT.windowMs - t) / 1000));
      throw apiError(429, 'RATE_LIMITED', 'Too many requests. Please wait a moment and try again.', { retryAfter });
    }
  }
}
