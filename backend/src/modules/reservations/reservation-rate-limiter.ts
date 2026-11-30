import { Injectable } from '@nestjs/common';
import { apiError } from '../../common/filters/api-error';

/** Public booking limits. Reads are looser: the booking page re-queries slots when the guest changes a field. */
export const RESERVATION_RATE_LIMITS = {
  bookPerIp: { limit: 10, windowMs: 60_000 },
  bookPerPhone: { limit: 3, windowMs: 60 * 60_000 },
  writePerIp: { limit: 10, windowMs: 60_000 },
  readPerIp: { limit: 120, windowMs: 60_000 },
} as const;
export type ReservationRateBucket = keyof typeof RESERVATION_RATE_LIMITS;

/** Same in-memory sliding window as QueueRateLimiter (single API instance), with its own buckets. */
@Injectable()
export class ReservationRateLimiter {
  private hits = new Map<string, { list: number[]; windowMs: number }>();
  private calls = 0;

  /** Clock; tests replace it. */
  now: () => number = Date.now;

  /** Records one hit; throws `429 RATE_LIMITED {retryAfter}` (seconds) when over the limit. */
  consume(bucket: ReservationRateBucket, key: string): void {
    const { limit, windowMs } = RESERVATION_RATE_LIMITS[bucket];
    const k = `${bucket}:${key}`;
    const t = this.now();
    const entry = this.hits.get(k) ?? { list: [], windowMs };
    entry.list = entry.list.filter((x) => t - x < windowMs);
    if (entry.list.length >= limit) {
      this.hits.set(k, entry);
      const retryAfter = Math.max(1, Math.ceil((entry.list[0] + windowMs - t) / 1000));
      throw apiError(429, 'RATE_LIMITED', 'Too many requests. Please wait a moment and try again.', { retryAfter });
    }
    entry.list.push(t);
    this.hits.set(k, entry);
    if (++this.calls % 500 === 0) this.sweep(t);
  }

  private sweep(t: number): void {
    for (const [k, e] of this.hits) {
      if (!e.list.length || t - e.list[e.list.length - 1] >= e.windowMs) this.hits.delete(k);
    }
  }
}
