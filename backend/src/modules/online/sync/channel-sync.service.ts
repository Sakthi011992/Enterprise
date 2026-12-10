import { Injectable, Logger, Optional } from '@nestjs/common';
import { ChannelSyncJob, Prisma, SyncJobStatus } from '@prisma/client';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { apiError } from '../../../common/filters/api-error';
import { AuditTrailService } from '../../approvals/audit-trail.service';
import { DiagnosticsService } from '../../diagnostics/diagnostics.service';
import { RealtimeService } from '../../realtime/realtime.service';
import { outletEvent } from '../../realtime/realtime.types';
import { isAggregatorKind } from '../online-math';
import { hasDriver } from '../providers/channel-provider';
import { ChannelSyncRepository } from './channel-sync.repository';
import { EnqueueInput, SyncJobView } from './sync.types';

export interface SyncLogQuery {
  channelId?: string;
  status?: SyncJobStatus;
  from?: string;
}

const LIST_LIMIT = 200;

/**
 * The outbox API (PLAN 2.4). Other workstreams call `enqueue(tx, ...)` inside their own transaction, so the job
 * commits with the change that caused it; the worker (`ChannelSyncWorker`) does the external call later.
 */
@Injectable()
export class ChannelSyncService {
  private readonly logger = new Logger(ChannelSyncService.name);

  constructor(
    private repo: ChannelSyncRepository,
    private audit: AuditTrailService,
    private realtime: RealtimeService,
    @Optional() private diagnostics?: DiagnosticsService, // Phase 11 S-D
  ) {}

  /** Adds a PENDING job. Tenant and outlet come from the channel unless the caller passes them. */
  async enqueue(tx: Prisma.TransactionClient, input: EnqueueInput): Promise<ChannelSyncJob> {
    let { tenantId, outletId } = input;
    if (!tenantId || !outletId) {
      const channel = await this.repo.findChannel(input.channelId, tx);
      if (!channel) throw apiError(404, 'CHANNEL_NOT_FOUND', 'Online channel not found');
      tenantId = channel.tenantId;
      outletId = channel.outletId;
    }
    return this.repo.createJob(tx, {
      tenantId,
      outletId,
      channelId: input.channelId,
      kind: input.kind,
      onlineOrderId: input.onlineOrderId ?? null,
      payload: input.payload as Prisma.InputJsonValue,
    });
  }

  /** Pause expiry: clears `pausedUntil` and queues "store on" for aggregator channels. Returns how many resumed. */
  async resumeExpiredPauses(now: Date): Promise<number> {
    let resumed = 0;
    for (const channel of await this.repo.expiredPauses(now)) {
      if (!channel.pausedUntil) continue;
      const until = channel.pausedUntil;
      const done = await this.repo.transaction(async (tx) => {
        if (!(await this.repo.clearPause(tx, channel.id, until))) return false;
        if (isAggregatorKind(channel.kind) && hasDriver(channel.provider)) {
          const storeRefId = await this.repo.storeRefFor(channel, tx);
          await this.enqueue(tx, {
            channelId: channel.id,
            kind: 'STORE_TOGGLE',
            payload: { storeRefId, enable: true },
            tenantId: channel.tenantId,
            outletId: channel.outletId,
          });
        }
        return true;
      });
      if (done) {
        resumed += 1;
        this.realtime.publish([outletEvent(channel.outletId, 'online.channel', { id: channel.id, kind: channel.kind, pausedUntil: null })]);
      }
    }
    return resumed;
  }

  /** GET /online/sync-jobs */
  async list(auth: AuthUser, q: SyncLogQuery): Promise<{ data: SyncJobView[] }> {
    const where: Prisma.ChannelSyncJobWhereInput = { outletId: auth.outletId };
    if (q.channelId) where.channelId = q.channelId;
    if (q.status) where.status = q.status;
    if (q.from) {
      const from = new Date(q.from);
      if (Number.isNaN(from.getTime())) throw apiError(400, 'FROM_INVALID', 'from must be a date');
      where.createdAt = { gte: from };
    }
    const jobs = await this.repo.list(where, LIST_LIMIT);
    const orders = new Map(
      (await this.repo.ordersByIds([...new Set(jobs.map((j) => j.onlineOrderId).filter((id): id is string => !!id))])).map((o) => [o.id, o]),
    );
    return {
      data: jobs.map((j) => ({
        id: j.id,
        kind: j.kind,
        status: j.status,
        attempts: j.attempts,
        lastError: j.lastError,
        createdAt: j.createdAt,
        updatedAt: j.updatedAt,
        onlineOrder: j.onlineOrderId && orders.has(j.onlineOrderId) ? { id: j.onlineOrderId, displayNumber: orders.get(j.onlineOrderId)!.displayNumber } : null,
      })),
    };
  }

  /** POST /online/sync-jobs/:id/retry: a FAILED job goes back to PENDING with a fresh retry ladder. */
  async retry(id: string, auth: AuthUser): Promise<{ id: string; status: SyncJobStatus }> {
    const job = await this.repo.findJobInOutlet(id, auth.outletId);
    if (!job) throw apiError(404, 'SYNC_JOB_NOT_FOUND', 'Sync job not found');
    if (job.status !== 'FAILED') throw apiError(409, 'JOB_NOT_RETRYABLE', 'Only failed jobs can be retried');
    const updated = await this.repo.transaction(async (tx) => {
      const row = await this.repo.resetJob(tx, id, new Date());
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'online.sync.retry',
        entity: 'ChannelSyncJob',
        entityId: id,
        metadata: { kind: job.kind, channelId: job.channelId },
      });
      return row;
    });
    return { id: updated.id, status: updated.status };
  }

  /**
   * A menu / item / store callback from the provider (`reference_id`). Every job with that reference becomes
   * CONFIRMED, or FAILED with the provider's message; the whole callback body is kept in `response`.
   */
  async applyCallback(tenantId: string, referenceId: string, ok: boolean, message: string | null, response: unknown): Promise<number> {
    const jobs = await this.repo.jobsByReference(tenantId, referenceId);
    for (const job of jobs) {
      if (job.status === 'CONFIRMED') continue;
      const status: SyncJobStatus = ok ? 'CONFIRMED' : 'FAILED';
      await this.repo.setJobOutcome(job.id, status, ok ? null : (message ?? 'Rejected by the platform'), response as Prisma.InputJsonValue);
      if (!ok) await this.notifyFailure(job, message ?? 'Rejected by the platform');
    }
    return jobs.length;
  }

  /** A job ended FAILED: order timeline entry (if any), realtime `online.sync` and a notification. Never throws. */
  async notifyFailure(job: ChannelSyncJob, error: string): Promise<void> {
    void this.diagnostics?.record({ tenantId: job.tenantId, outletId: job.outletId, source: 'CHANNEL', severity: 'ERROR', code: `SYNC_${job.kind}`, message: `Channel sync ${job.kind} failed: ${error}` });
    try {
      if (job.onlineOrderId) await this.repo.addOrderEvent(job.onlineOrderId, 'SYNC_FAILED', `${job.kind}: ${error}`.slice(0, 500));
      this.realtime.publish([
        outletEvent(job.outletId, 'online.sync', { jobId: job.id, kind: job.kind, channelId: job.channelId, onlineOrderId: job.onlineOrderId, status: 'FAILED', error }),
      ]);
      await this.repo.createNotification({
        tenantId: job.tenantId,
        outletId: job.outletId,
        title: 'Delivery app sync failed',
        body: `${job.kind.replace('_', ' ').toLowerCase()}: ${error}`.slice(0, 300),
        data: { jobId: job.id, channelId: job.channelId, kind: job.kind },
      });
    } catch (err) {
      this.logger.warn(`Could not record sync failure of ${job.id}: ${(err as Error).message}`);
    }
  }
}
