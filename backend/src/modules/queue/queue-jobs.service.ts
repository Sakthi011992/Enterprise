import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { WorkerHeartbeats } from '../diagnostics/worker-heartbeats';
import { GuestNotificationsService } from '../notifications/guest-notifications.service';
import { RealtimeService } from '../realtime/realtime.service';
import { outletEvent, userEvent } from '../realtime/realtime.types';
import { QueueConfigService } from '../queue-config/queue-config.service';
import { QueueRepository } from './queue.repository';
import { QueueService } from './queue.service';

const JOB_INTERVAL_MS = 30_000;
export const QUEUE_PHONE_RETENTION_MS = 90 * 24 * 60 * 60 * 1000;
const PHONE_JOB_EVERY_MS = 24 * 60 * 60 * 1000;

/**
 * Queue job (PLAN 2.6), every 30 s, as system: (a) one host alert when a called party's grace period is over,
 * (b) auto no-show after `autoNoShowAfterMinutes`, (c) once a day blank phones older than 90 days.
 * Off when NODE_ENV=test, like the guest and KDS jobs.
 */
@Injectable()
export class QueueJobsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(QueueJobsService.name);
  private timer?: NodeJS.Timeout;
  private lastPhoneJob = 0;

  constructor(
    private repo: QueueRepository,
    private config: QueueConfigService,
    private queue: QueueService,
    private notifications: GuestNotificationsService,
    private realtime: RealtimeService,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      WorkerHeartbeats.beat('queue-jobs');
      this.runJobs().catch((e) => this.logger.warn(`Queue jobs failed: ${(e as Error).message}`));
    }, JOB_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  /** One pass of the periodic jobs. */
  runJobs(now = new Date()) {
    return TenantContext.runAsSystem(async () => {
      const result = await this.checkCalled(now);
      if (now.getTime() - this.lastPhoneJob >= PHONE_JOB_EVERY_MS) {
        this.lastPhoneJob = now.getTime();
        await this.blankOldPhones(now);
      }
      return result;
    });
  }

  /** (a) and (b) over every CALLED entry. */
  async checkCalled(now: Date): Promise<{ alerted: number; noShows: number }> {
    let alerted = 0;
    let noShows = 0;
    for (const e of await this.repo.calledEntries()) {
      try {
        const cfg = await this.config.get(e.outletId);
        const auto = cfg.autoNoShowAfterMinutes;
        if (auto > 0 && e.calledAt && e.calledAt.getTime() + auto * 60_000 < now.getTime()) {
          if (await this.queue.markNoShowBySystem(e.id, now)) noShows += 1;
          continue;
        }
        if (e.graceUntil && e.graceUntil.getTime() < now.getTime() && !e.graceAlertedAt) {
          if ((await this.repo.markGraceAlerted(e.id, now)) === 1) {
            await this.alertHost(e);
            alerted += 1;
          }
        }
      } catch (err) {
        this.logger.warn(`Queue job failed for ${e.id}: ${(err as Error).message}`);
      }
    }
    return { alerted, noShows };
  }

  /** (c) */
  async blankOldPhones(now: Date) {
    return this.repo.blankOldPhones(new Date(now.getTime() - QUEUE_PHONE_RETENTION_MS));
  }

  private async alertHost(e: { id: string; tenantId: string; outletId: string; token: string; guestName: string }) {
    const users = await this.notifications.notify({
      tenantId: e.tenantId,
      outletId: e.outletId,
      permissionKey: 'guests.queue',
      type: 'queue_grace',
      title: `${e.token} · grace over`,
      body: `${e.guestName} has not come to the desk yet`,
      data: { entryId: e.id },
    });
    this.realtime.publish([
      ...users.map((u) => userEvent(u, 'queue.grace', { entryId: e.id, token: e.token })),
      outletEvent(e.outletId, 'queue.updated', { entryId: e.id, status: 'CALLED' }),
    ]);
  }
}
