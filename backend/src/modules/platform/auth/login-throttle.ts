import { LOCKOUT_MS, MAX_LOGIN_FAILURES } from '../platform.constants';

/**
 * In-memory failed-sign-in counter keyed by e-mail (lower case). `maxFailures` wrong passwords or codes lock the key for
 * `lockoutMs`. The clock is injectable so specs drive time. Per process: a restart or a second instance resets it.
 */
export class LoginThrottle {
  private readonly entries = new Map<string, { failures: number; lockedUntil: number }>();

  constructor(
    private readonly maxFailures = MAX_LOGIN_FAILURES,
    private readonly lockoutMs = LOCKOUT_MS,
  ) {}

  /** Milliseconds timestamp until which the key is locked, or null. An expired lock is forgotten. */
  lockedUntil(key: string, nowMs: number): number | null {
    const e = this.entries.get(key.toLowerCase());
    if (!e || e.lockedUntil === 0) return null;
    if (e.lockedUntil > nowMs) return e.lockedUntil;
    this.entries.delete(key.toLowerCase());
    return null;
  }

  /** Records a failure. Returns the lock end when this failure locked the key. */
  fail(key: string, nowMs: number): number | null {
    const k = key.toLowerCase();
    const e = this.entries.get(k) ?? { failures: 0, lockedUntil: 0 };
    e.failures += 1;
    if (e.failures >= this.maxFailures) {
      e.lockedUntil = nowMs + this.lockoutMs;
      e.failures = 0;
    }
    this.entries.set(k, e);
    return e.lockedUntil > nowMs ? e.lockedUntil : null;
  }

  reset(key: string): void {
    this.entries.delete(key.toLowerCase());
  }
}
