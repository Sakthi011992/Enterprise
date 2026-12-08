import { Injectable } from '@nestjs/common';
import { apiError } from '../../../common/filters/api-error';

/** Public own-ordering limits (PLAN 2.7): 3 codes per phone per 15 min, 20 per IP per hour. */
export const ONLINE_RATE_LIMITS = {
  readPerIp: { limit: 120, windowMs: 60_000 },
  quotePerIp: { limit: 60, windowMs: 60_000 },
  otpStartPerIp: { limit: 20, windowMs: 60 * 60_000 },
  otpStartPerPhone: { limit: 3, windowMs: 15 * 60_000 },
  otpVerifyPerIp: { limit: 30, windowMs: 60 * 60_000 },
  placePerIp: { limit: 10, windowMs: 60_000 },
  placePerPhone: { limit: 5, windowMs: 60 * 60_000 },
  writePerIp: { limit: 10, windowMs: 60_000 },
} as const;
export type OnlineRateBucket = keyof typeof ONLINE_RATE_LIMITS;

/** In-memory sliding window (single API instance), same shape as the reservation limiter, with its own buckets. */
@Injectable()
export class OnlineRateLimiter {
  private hits = new Map<string, { list: number[]; windowMs: number }>();
  private calls = 0;

  /** Clock; tests replace it. */
  now: () => number = Date.now;

  /** Records one hit; throws `429 RATE_LIMITED {retryAfter}` (seconds) when over the limit. */
  consume(bucket: OnlineRateBucket, key: string): void {
    const { limit, windowMs } = ONLINE_RATE_LIMITS[bucket];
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
