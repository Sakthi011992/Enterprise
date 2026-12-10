import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { FlagStage } from '@prisma/client';
import { apiError } from '../../../common/filters/api-error';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { PlatformHooks } from '../platform-hooks';
import { errorPct, isRollbackCandidate, rollbackStage, shouldRollback } from '../platform-math';
import { FlagsRepository } from './flags.repository';

export const FLAG_JOB_INTERVAL_MS = 5 * 60_000;
const HOUR_MS = 3_600_000;

interface Actor {
  id: string;
  ip?: string;
}

@Injectable()
export class FlagsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(FlagsService.name);
  private timer?: NodeJS.Timeout;
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: FlagsRepository,
    private audit: PlatformAuditService,
    private hooks: PlatformHooks,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      this.runOnce().catch((e) => this.logger.warn(`Flag rollback job failed: ${(e as Error).message}`));
    }, FLAG_JOB_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  async list() {
    const now = this.clock();
    const flags = await this.repo.list();
    const out: Record<string, unknown>[] = [];
    for (const f of flags) {
      const s = await this.repo.eventStats(f.key, new Date(now.getTime() - 24 * HOUR_MS));
      out.push({
        key: f.key,
        description: f.description,
        stage: f.stage,
        previousStage: f.previousStage,
        killed: f.killed,
        killedReason: f.killedReason,
        errorThresholdPct: Number(f.errorThresholdPct),
        beta: { errorPct: errorPct(s.errors, s.total), normalPct: f.normalErrorPct === null ? null : Number(f.normalErrorPct), events24h: s.total },
      });
    }
    return out;
  }

  private async require(key: string) {
    const f = await this.repo.find(key);
    if (!f) throw apiError(404, 'FLAG_NOT_FOUND', 'Flag not found');
    return f;
  }

  async setStage(key: string, stage: FlagStage, actor: Actor) {
    const f = await this.require(key);
    if (f.stage !== stage) await this.repo.update(key, { stage, previousStage: f.stage });
    await this.hooks.invalidate();
    await this.audit.log({ platformUserId: actor.id, action: 'FLAG_STAGE', entity: 'FeatureFlag', entityId: key, ip: actor.ip, metadata: { from: f.stage, to: stage } });
    return this.require(key);
  }

  async kill(key: string, reason: string, actor: Actor) {
    const f = await this.require(key);
    if (!reason.trim()) throw apiError(400, 'REASON_REQUIRED', 'A reason is required for the kill switch');
    await this.repo.update(key, { killed: true, killedReason: reason.trim() });
    await this.hooks.invalidate();
    await this.audit.log({ platformUserId: actor.id, action: 'FLAG_KILLED', entity: 'FeatureFlag', entityId: key, reason, ip: actor.ip, metadata: { stage: f.stage } });
    return this.require(key);
  }

  async unkill(key: string, actor: Actor) {
    await this.require(key);
    await this.repo.update(key, { killed: false, killedReason: null });
    await this.hooks.invalidate();
    await this.audit.log({ platformUserId: actor.id, action: 'FLAG_UNKILLED', entity: 'FeatureFlag', entityId: key, ip: actor.ip });
    return this.require(key);
  }

  /**
   * Auto-rollback (every 5 min): a flag at BETA or PERCENT_25 whose tagged events in the last hour have an error
   * percentage above its threshold (at least 50 events) goes back to its previous stage (INTERNAL when that is not lower)
   * and raises a FLAG_ROLLBACK alert. Returns the rolled-back keys.
   */
  runOnce(now: Date = this.clock()): Promise<string[]> {
    return TenantContext.runAsSystem(async () => {
      const rolled: string[] = [];
      for (const f of await this.repo.list()) {
        if (f.killed || !isRollbackCandidate(f.stage)) continue;
        const stats = await this.repo.eventStats(f.key, new Date(now.getTime() - HOUR_MS));
        const threshold = Number(f.errorThresholdPct);
        if (!shouldRollback(stats, threshold)) continue;
        const to = rollbackStage(f.stage, f.previousStage) as FlagStage;
        await this.repo.update(f.key, { stage: to, previousStage: f.stage });
        rolled.push(f.key);
        const pct = errorPct(stats.errors, stats.total);
        await this.hooks.invalidate();
        await this.audit.log({ action: 'FLAG_AUTO_ROLLBACK', entity: 'FeatureFlag', entityId: f.key, metadata: { from: f.stage, to, errorPct: pct, events: stats.total, thresholdPct: threshold } });
        await this.hooks.raiseAlert({
          kind: 'FLAG_ROLLBACK',
          severity: 'P2',
          title: `Flag ${f.key} rolled back to ${to}`,
          detail: `${pct}% of ${stats.total} events in the last hour were errors (threshold ${threshold}%).`,
        });
      }
      return rolled;
    });
  }
}
