import { Injectable, Logger } from '@nestjs/common';
import { redact } from '../../common/logging/redact';
import { AlertRepository } from './alert.repository';

export type AlertInput = {
  tenantId?: string | null;
  kind: 'INCIDENT' | 'CHECK_FAILED' | 'FLAG_ROLLBACK' | 'DUNNING' | 'PLAN_REQUEST';
  severity: 'P1' | 'P2' | 'P3';
  title: string;
  detail?: string;
};

export const WEBHOOK_ATTEMPTS = 3;

/**
 * Platform alerts: stored as PlatformAlert (listed in the support console) and posted to `ALERT_WEBHOOK_URL`
 * (Slack-compatible `{ text }`) with 3 attempts. Never throws: alerting must not break the caller.
 */
@Injectable()
export class AlertService {
  private readonly logger = new Logger(AlertService.name);
  now: () => Date = () => new Date();
  /** Pause between webhook attempts; specs replace it. */
  sleep: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms));
  /** The HTTP call; specs replace it. */
  post: (url: string, body: string) => Promise<{ ok: boolean; status: number }> = (url, body) =>
    fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body });

  constructor(private repo: AlertRepository) {}

  async raise(input: AlertInput): Promise<void> {
    try {
      const alert = await this.repo.create({
        tenantId: input.tenantId ?? null,
        kind: input.kind,
        severity: input.severity,
        title: input.title,
        detail: input.detail ?? null,
      });
      const url = process.env.ALERT_WEBHOOK_URL;
      const text = redact(`[${input.severity}] ${input.title}${input.detail ? ` - ${input.detail}` : ''}${input.tenantId ? ` (tenant ${input.tenantId})` : ''}`);
      if (!url) {
        this.logger.warn(`ALERT ${text}`);
        return;
      }
      if (await this.dispatch(url, text)) await this.repo.markSent(alert.id, this.now());
    } catch (e) {
      this.logger.warn(`Alert could not be raised: ${(e as Error).message}`);
    }
  }

  /** True once one attempt succeeded. */
  private async dispatch(url: string, text: string): Promise<boolean> {
    const body = JSON.stringify({ text });
    for (let attempt = 1; attempt <= WEBHOOK_ATTEMPTS; attempt++) {
      try {
        const res = await this.post(url, body);
        if (res.ok) return true;
        this.logger.warn(`Alert webhook answered ${res.status} (attempt ${attempt}/${WEBHOOK_ATTEMPTS})`);
      } catch (e) {
        this.logger.warn(`Alert webhook failed (attempt ${attempt}/${WEBHOOK_ATTEMPTS}): ${(e as Error).message}`);
      }
      if (attempt < WEBHOOK_ATTEMPTS) await this.sleep(attempt * 500);
    }
    return false;
  }

  list(unackedOnly = false, take = 100) {
    return this.repo.list(take, unackedOnly);
  }

  async acknowledge(id: string): Promise<{ acknowledged: boolean }> {
    const r = await this.repo.acknowledge(id, this.now());
    return { acknowledged: r.count > 0 };
  }
}
