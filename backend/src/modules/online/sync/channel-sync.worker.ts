import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { ChannelSyncJob, OnlineChannel, Prisma } from '@prisma/client';
import { decrypt } from '../../../common/crypto/secret-box';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { WorkerHeartbeats } from '../../diagnostics/worker-heartbeats';
import {
  ChannelProviderDriver,
  MenuPayload,
  normalizeOrderStatusPayload,
  ProviderContext,
  ProviderCredentials,
  SyncResult,
  ToggleItemsJob,
  ToggleStoreJob,
} from '../providers/channel-provider';
import { ProviderRegistry } from '../providers/provider-registry';
import { ChannelSyncRepository } from './channel-sync.repository';
import { ChannelSyncService } from './channel-sync.service';
import { backoffMs, CLAIM_BATCH, CLAIM_LEASE_MS, MENU_PUBLISH_MIN_GAP_MS, SYNC_WORKER_INTERVAL_MS } from './sync.types';

export interface WorkerPass {
  resumed: number;
  claimed: number;
  sent: number;
  confirmed: number;
  retried: number;
  failed: number;
  deferred: number;
}

const obj = (v: unknown): Record<string, unknown> => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : {});
const strings = (v: unknown): string[] => (Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string') : []);

/**
 * Outbox worker (PLAN 2.4), every 5 s. `@nestjs/schedule` is not a dependency of this codebase, so it uses the
 * `setInterval` pattern of the reservation and queue jobs (off when NODE_ENV=test). Per pass: resume expired store
 * pauses, claim due jobs (`FOR UPDATE SKIP LOCKED`, in the repository), call the driver outside any transaction, and
 * record the outcome. Retry ladder: 10 s, 30 s, 2 m, 10 m, 30 m, then FAILED.
 */
@Injectable()
export class ChannelSyncWorker implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(ChannelSyncWorker.name);
  private timer?: NodeJS.Timeout;
  private running = false;
  /** tenantId -> when a menu publish last went out (one per 5 s per tenant, per process). */
  private readonly lastMenuSend = new Map<string, number>();

  constructor(
    private repo: ChannelSyncRepository,
    private sync: ChannelSyncService,
    private registry: ProviderRegistry,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      WorkerHeartbeats.beat('channel-sync');
      this.tick().catch((e) => this.logger.warn(`Sync worker pass failed: ${(e as Error).message}`));
    }, SYNC_WORKER_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  /** One pass, skipped when the previous one is still running. */
  async tick(now = new Date()): Promise<WorkerPass | null> {
    if (this.running) return null;
    this.running = true;
    try {
      return await this.runOnce(now);
    } finally {
      this.running = false;
    }
  }

  runOnce(now = new Date()): Promise<WorkerPass> {
    return TenantContext.runAsSystem(async () => {
      const pass: WorkerPass = { resumed: 0, claimed: 0, sent: 0, confirmed: 0, retried: 0, failed: 0, deferred: 0 };
      try {
        pass.resumed = await this.sync.resumeExpiredPauses(now);
      } catch (err) {
        this.logger.warn(`Pause resume failed: ${(err as Error).message}`);
      }
      const jobs = await this.repo.claimDue(now, CLAIM_BATCH, CLAIM_LEASE_MS);
      pass.claimed = jobs.length;
      for (const job of jobs) {
        try {
          const outcome = await this.process(job, now);
          pass[outcome] += 1;
        } catch (err) {
          // Leave the job claimed: its lease expires and it comes back. Never lose the rest of the batch.
          this.logger.warn(`Sync job ${job.id} crashed: ${(err as Error).message}`);
        }
      }
      return pass;
    });
  }

  private async process(job: ChannelSyncJob, now: Date): Promise<'sent' | 'confirmed' | 'retried' | 'failed' | 'deferred'> {
    const channel = await this.repo.findChannel(job.channelId);
    if (!channel) return this.settle(job, { ok: false, retry: false, error: 'Channel not found' }, now);
    const driver = this.registry.driverFor(channel.provider);
    if (!driver) {
      // Own ordering (provider NONE) has no platform to tell: nothing to send.
      await this.repo.updateJob(job.id, { status: 'CONFIRMED', lastError: null, response: { skipped: 'NO_PROVIDER' } });
      return 'confirmed';
    }

    if (job.kind === 'MENU_PUBLISH') {
      const last = this.lastMenuSend.get(job.tenantId);
      if (last !== undefined && now.getTime() - last < MENU_PUBLISH_MIN_GAP_MS) {
        // Not an attempt: give the claim back and wait out the gap.
        await this.repo.updateJob(job.id, { attempts: Math.max(0, job.attempts - 1), nextAttemptAt: new Date(last + MENU_PUBLISH_MIN_GAP_MS) });
        return 'deferred';
      }
    }

    const credentials = await this.credentialsFor(channel);
    if (credentials === 'MISSING' || credentials === 'UNREADABLE') {
      const error = credentials === 'MISSING' ? 'UrbanPiper credentials are not set' : 'The saved API key cannot be decrypted';
      return this.settle(job, { ok: false, retry: false, error }, now);
    }
    const ctx: ProviderContext = {
      tenantId: channel.tenantId,
      outletId: channel.outletId,
      channelId: channel.id,
      kind: channel.kind,
      storeRefId: channel.storeRefId,
      credentials,
    };

    if (job.kind === 'MENU_PUBLISH') this.lastMenuSend.set(job.tenantId, now.getTime());
    const result = await this.call(driver, ctx, channel, job);
    return this.settle(job, result, now);
  }

  private async credentialsFor(channel: OnlineChannel): Promise<ProviderCredentials | null | 'MISSING' | 'UNREADABLE'> {
    if (channel.provider !== 'URBANPIPER') return null;
    const row = await this.repo.findCredential(channel.tenantId, 'URBANPIPER');
    if (!row?.apiKeyEnc || !row.username) return 'MISSING';
    try {
      return { username: row.username, apiKey: decrypt(row.apiKeyEnc), bizId: row.bizId };
    } catch {
      return 'UNREADABLE';
    }
  }

  private async call(driver: ChannelProviderDriver, ctx: ProviderContext, channel: OnlineChannel, job: ChannelSyncJob): Promise<SyncResult> {
    const p = obj(job.payload);
    switch (job.kind) {
      case 'ORDER_STATUS': {
        const order = job.onlineOrderId ? await this.repo.findOrder(job.onlineOrderId) : null;
        const status = normalizeOrderStatusPayload(job.payload, order?.externalId);
        if (!status) return { ok: false, retry: false, error: 'Invalid ORDER_STATUS payload' };
        return driver.pushOrderStatus(ctx, status);
      }
      case 'MENU_PUBLISH': {
        if (!Array.isArray(p.items)) return { ok: false, retry: false, error: 'Invalid MENU_PUBLISH payload' };
        const payload = job.payload as unknown as MenuPayload;
        return driver.publishMenu(ctx, { ...payload, storeRefId: typeof p.storeRefId === 'string' && p.storeRefId ? p.storeRefId : (channel.storeRefId ?? '') });
      }
      case 'ITEM_TOGGLE': {
        const toggle: ToggleItemsJob = {
          storeRefId: typeof p.storeRefId === 'string' && p.storeRefId ? p.storeRefId : (channel.storeRefId ?? ''),
          itemRefs: strings(p.itemRefs),
          optionRefs: strings(p.optionRefs),
          enable: p.enable === true,
          ...(typeof p.turnOnAt === 'number' ? { turnOnAt: p.turnOnAt } : {}),
        };
        if (toggle.itemRefs.length === 0 && toggle.optionRefs.length === 0) return { ok: false, retry: false, error: 'Invalid ITEM_TOGGLE payload' };
        return driver.toggleItems(ctx, toggle);
      }
      case 'STORE_TOGGLE': {
        const toggle: ToggleStoreJob = {
          storeRefId: typeof p.storeRefId === 'string' && p.storeRefId ? p.storeRefId : (channel.storeRefId ?? ''),
          enable: p.enable === true,
        };
        return driver.toggleStore(ctx, toggle);
      }
      default:
        return { ok: false, retry: false, error: `Unknown job kind ${String(job.kind)}` };
    }
  }

  /** Records the outcome of one attempt (`job.attempts` already counts it). */
  private async settle(job: ChannelSyncJob, result: SyncResult, now: Date): Promise<'sent' | 'confirmed' | 'retried' | 'failed'> {
    const response = (value: unknown): { response?: Prisma.InputJsonValue } => (value === undefined ? {} : { response: value as Prisma.InputJsonValue });
    if (result.ok) {
      // Menu, item and store calls get a callback with their reference id; status pushes never do.
      const awaitsCallback = job.kind !== 'ORDER_STATUS' && !!result.referenceId;
      await this.repo.updateJob(job.id, {
        status: awaitsCallback ? 'SENT' : 'CONFIRMED',
        referenceId: result.referenceId ?? job.referenceId,
        lastError: null,
        ...response(result.response),
      });
      return awaitsCallback ? 'sent' : 'confirmed';
    }
    const delay = result.retry ? backoffMs(job.attempts) : null;
    if (delay !== null) {
      await this.repo.updateJob(job.id, { status: 'PENDING', nextAttemptAt: new Date(now.getTime() + delay), lastError: result.error, ...response(result.response) });
      return 'retried';
    }
    await this.repo.updateJob(job.id, { status: 'FAILED', lastError: result.error, ...response(result.response) });
    await this.sync.notifyFailure(job, result.error);
    return 'failed';
  }
}
