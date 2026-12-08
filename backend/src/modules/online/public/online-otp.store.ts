import { Injectable } from '@nestjs/common';
import { createHmac, randomBytes, randomInt, timingSafeEqual } from 'crypto';

export const OTP_TTL_SEC = 300;
export const OTP_MAX_WRONG = 5;

export type OtpCheck = 'OK' | 'EXPIRED' | 'WRONG';

interface Entry {
  hash: string;
  expiresAt: number;
  wrong: number;
}

/**
 * One-time codes for own ordering (PLAN 2.7): 6 digits, 5 minutes, HMAC-hashed in memory (the code itself is never
 * kept), at most 5 wrong tries per code. There is no table for them in the schema, so like the rate limiters this
 * is a single-instance store; a restart simply makes the customer ask for a new code.
 */
@Injectable()
export class OnlineOtpStore {
  private readonly secret = randomBytes(32);
  private entries = new Map<string, Entry>();
  private calls = 0;

  /** Clock; tests replace it. */
  now: () => number = Date.now;

  /** Makes a fresh code for (outlet, phone), replacing any earlier one, and returns it for sending. */
  issue(outletId: string, phoneE164: string): string {
    const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
    this.put(outletId, phoneE164, code);
    return code;
  }

  /** Stores a known code (tests). */
  put(outletId: string, phoneE164: string, code: string): void {
    const t = this.now();
    this.entries.set(this.key(outletId, phoneE164), { hash: this.hash(outletId, phoneE164, code), expiresAt: t + OTP_TTL_SEC * 1000, wrong: 0 });
    if (++this.calls % 200 === 0) this.sweep(t);
  }

  /** A correct code is used up; five wrong tries burn the code. */
  check(outletId: string, phoneE164: string, code: string): OtpCheck {
    const k = this.key(outletId, phoneE164);
    const e = this.entries.get(k);
    if (!e || e.expiresAt <= this.now()) {
      this.entries.delete(k);
      return 'EXPIRED';
    }
    const given = Buffer.from(this.hash(outletId, phoneE164, (code ?? '').trim()), 'hex');
    const want = Buffer.from(e.hash, 'hex');
    if (given.length === want.length && timingSafeEqual(given, want)) {
      this.entries.delete(k);
      return 'OK';
    }
    e.wrong += 1;
    if (e.wrong >= OTP_MAX_WRONG) this.entries.delete(k);
    return 'WRONG';
  }

  private key(outletId: string, phone: string): string {
    return `${outletId}|${phone}`;
  }

  private hash(outletId: string, phone: string, code: string): string {
    return createHmac('sha256', this.secret).update(`${this.key(outletId, phone)}|${code}`).digest('hex');
  }

  private sweep(t: number): void {
    for (const [k, e] of this.entries) if (e.expiresAt <= t) this.entries.delete(k);
  }
}
