import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { ChecksService } from './checks.service';
import { ConsentService } from './consent.service';
import { MINUTE_MS } from './diagnostics.types';
import { RetentionService } from './retention.service';

export const CHECKS_INTERVAL_MS = 10 * MINUTE_MS;
export const CONSENT_RESET_INTERVAL_MS = MINUTE_MS;
export const RETENTION_TICK_MS = 60 * MINUTE_MS;

/** Timers for the diagnostics jobs (setInterval pattern, off under NODE_ENV=test). Specs call each `runOnce`. */
@Injectable()
export class DiagnosticsJobs implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(DiagnosticsJobs.name);
  private timers: NodeJS.Timeout[] = [];
  private lastRetentionDay = '';

  constructor(
    private checks: ChecksService,
    private consent: ConsentService,
    private retention: RetentionService,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.every(CHECKS_INTERVAL_MS, 'Checks', () => this.checks.runOnce());
    this.every(CONSENT_RESET_INTERVAL_MS, 'Consent reset', () => this.consent.resetExpired());
    this.every(RETENTION_TICK_MS, 'Retention', () => this.retentionOnce());
  }

  onModuleDestroy(): void {
    this.timers.forEach((t) => clearInterval(t));
  }

  /** Runs retention at most once per UTC day. */
  async retentionOnce(now: Date = new Date()) {
    const day = now.toISOString().slice(0, 10);
    if (day === this.lastRetentionDay) return null;
    this.lastRetentionDay = day;
    return this.retention.runOnce(now);
  }

  private every(ms: number, label: string, fn: () => Promise<unknown>): void {
    const t = setInterval(() => {
      fn().catch((e) => this.logger.warn(`${label} job failed: ${(e as Error).message}`));
    }, ms);
    t.unref?.();
    this.timers.push(t);
  }
}
