import { Injectable, Logger, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { AlertService } from '../support/alert.service';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DiagnosticsService } from './diagnostics.service';
import { BACKLOG_MS, DEVICE_STALE_MS } from './health.service';
import { MINUTE_MS } from './diagnostics.types';
import { WORKER_INTERVALS_MS, WorkerHeartbeats } from './worker-heartbeats';

export const PRINT_AGENT_STALE_MS = 2 * MINUTE_MS;
type CheckResult = { check: string; ok: boolean; detail: string | null; outletId?: string | null; durationMs: number };

/**
 * Automatic checks (every 10 min, PLAN 2.6), per tenant: `db`, `workers`, `print_agent`, `whatsapp`, `outbox_backlog`,
 * `sync_backlog` (only for tenants with an online channel) and `device_heartbeat:<deviceId>` for every active screen.
 * Results go to HealthCheckRun; a check that turns from ok to failed creates a CHECK event and a platform alert.
 */
@Injectable()
export class ChecksService {
  private readonly logger = new Logger(ChecksService.name);
  now: () => Date = () => new Date();

  constructor(
    private repo: DiagnosticsRepository,
    private diagnostics: DiagnosticsService,
    @Optional() private alerts?: AlertService,
  ) {}

  /** One pass over every active tenant. Returns the number of failed checks. */
  runOnce(now: Date = this.now()): Promise<number> {
    return TenantContext.runAsSystem(async () => {
      const db = await this.timed('db', () => this.repo.ping().then(() => null));
      const tenants = await this.repo.activeTenantIds();
      let failed = 0;
      for (const t of tenants) {
        try {
          failed += await this.runTenant(t.id, now, db);
        } catch (e) {
          this.logger.warn(`Checks failed for tenant ${t.id}: ${(e as Error).message}`);
        }
      }
      return failed;
    });
  }

  private async runTenant(tenantId: string, now: Date, db: CheckResult): Promise<number> {
    const results: CheckResult[] = [db, this.workers(now), await this.printAgent(tenantId, now)];
    results.push(await this.timed('whatsapp', () => this.whatsapp(tenantId, now)));
    results.push(
      await this.timed('outbox_backlog', async () => {
        const n = await this.repo.countStaleOutbox(tenantId, new Date(now.getTime() - BACKLOG_MS));
        return n > 0 ? `${n} message(s) waiting more than 5 minutes` : null;
      }),
    );
    if ((await this.repo.countChannels(tenantId)) > 0) {
      results.push(
        await this.timed('sync_backlog', async () => {
          const n = await this.repo.countStaleSyncJobs(tenantId, new Date(now.getTime() - BACKLOG_MS));
          return n > 0 ? `${n} channel update(s) waiting more than 5 minutes` : null;
        }),
      );
    }
    const devices = await this.repo.listDevices(tenantId);
    for (const d of devices) {
      if (d.type === 'PRINTER' || !d.lastSeenAt) continue; // print agents have their own check; never-seen devices are new
      const age = now.getTime() - d.lastSeenAt.getTime();
      results.push({
        check: `device_heartbeat:${d.id}`,
        ok: age <= DEVICE_STALE_MS,
        detail: age <= DEVICE_STALE_MS ? null : `${d.name} last seen ${Math.round(age / MINUTE_MS)} min ago`,
        outletId: d.outletId,
        durationMs: 0,
      });
    }

    const previous = new Map((await this.repo.recentChecks(tenantId, new Date(now.getTime() - 60 * MINUTE_MS))).reverse().map((r) => [r.check, r.ok]));
    await this.repo.createCheckRuns(
      results.map((r) => ({
        tenantId,
        outletId: r.outletId ?? null,
        check: r.check,
        ok: r.ok,
        durationMs: r.durationMs,
        detail: r.detail,
        createdAt: now,
      })) as Prisma.HealthCheckRunUncheckedCreateInput[],
    );

    let failed = 0;
    for (const r of results) {
      if (r.ok) continue;
      failed += 1;
      await this.diagnostics.record({
        tenantId,
        outletId: r.outletId ?? null,
        source: 'CHECK',
        severity: 'ERROR',
        code: `CHECK_${r.check.split(':')[0].toUpperCase()}`,
        message: `Check ${r.check.split(':')[0]} failed: ${r.detail ?? 'no detail'}`,
        context: { check: r.check },
      });
      if (previous.get(r.check) !== false) {
        await this.alerts?.raise({
          tenantId,
          kind: 'CHECK_FAILED',
          severity: 'P2',
          title: `Check failed: ${r.check.split(':')[0]}`,
          detail: r.detail ?? undefined,
        });
      }
    }
    return failed;
  }

  private async timed(check: string, fn: () => Promise<string | null>): Promise<CheckResult> {
    const t0 = Date.now();
    try {
      const detail = await fn();
      return { check, ok: detail === null, detail, durationMs: Date.now() - t0 };
    } catch (e) {
      return { check, ok: false, detail: (e as Error).message.slice(0, 200), durationMs: Date.now() - t0 };
    }
  }

  /** Workers that have reported in must have done so within 2 intervals. */
  private workers(now: Date): CheckResult {
    const stale: string[] = [];
    for (const [name, interval] of Object.entries(WORKER_INTERVALS_MS)) {
      const last = WorkerHeartbeats.lastBeat(name);
      if (last && now.getTime() - last.getTime() > interval * 2) stale.push(name);
    }
    return { check: 'workers', ok: stale.length === 0, detail: stale.length ? `Stale: ${stale.join(', ')}` : null, durationMs: 0 };
  }

  /** The print agent polls /print-jobs/next, which touches its PRINTER device. Fails when every agent is quiet. */
  private async printAgent(tenantId: string, now: Date): Promise<CheckResult> {
    const t0 = Date.now();
    const agents = (await this.repo.listDevices(tenantId)).filter((d) => d.type === 'PRINTER');
    if (agents.length === 0) return { check: 'print_agent', ok: true, detail: null, durationMs: Date.now() - t0 };
    const fresh = agents.some((a) => a.lastSeenAt && now.getTime() - a.lastSeenAt.getTime() <= PRINT_AGENT_STALE_MS);
    return {
      check: 'print_agent',
      ok: fresh,
      detail: fresh ? null : 'No print agent has polled in the last 2 minutes',
      durationMs: Date.now() - t0,
    };
  }

  private async whatsapp(tenantId: string, now: Date): Promise<string | null> {
    const driver = (process.env.WHATSAPP_DRIVER ?? 'log').toLowerCase();
    if (driver === 'meta' && (!process.env.WHATSAPP_TOKEN || !process.env.WHATSAPP_PHONE_NUMBER_ID)) {
      return 'WhatsApp provider is not configured';
    }
    const last = await this.repo.lastWhatsappOut(tenantId);
    if (last && last.status === 'FAILED' && now.getTime() - last.updatedAt.getTime() < 60 * MINUTE_MS) {
      return `Last WhatsApp send failed: ${(last.error ?? 'unknown error').slice(0, 120)}`;
    }
    return null;
  }
}
