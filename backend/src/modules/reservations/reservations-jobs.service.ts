import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { WorkerHeartbeats } from '../diagnostics/worker-heartbeats';
import { GuestNotificationsService } from '../notifications/guest-notifications.service';
import { RealtimeService } from '../realtime/realtime.service';
import { outletEvent, userEvent } from '../realtime/realtime.types';
import { ReservationConfigService } from '../reservation-config/reservation-config.service';
import { ReservationsRepository } from './reservations.repository';
import { ReservationsService } from './reservations.service';
import { ReservationRow } from './reservations.types';

export const RESERVATION_JOB_INTERVAL_MS = 60_000;
const MIN_MS = 60_000;
/** Look-back and look-ahead of the candidate query. Every per-outlet window must fit inside. */
const LOOK_BACK_MS = 12 * 60 * MIN_MS;
const LOOK_AHEAD_MS = 48 * 60 * MIN_MS;

export interface JobResult {
  reminded: number;
  reserved: number;
  alerted: number;
  noShows: number;
}

/**
 * Reservation job (PLAN 2.5), every 60 s, as system. For each open booking, in this order:
 * (d) auto no-show at `startAt + autoNoShowAfterMinutes` (releases its RESERVED tables);
 * (c) one host alert at `startAt + holdMinutes`;
 * (b) FREE tables become RESERVED at `startAt - reserveTableBeforeMinutes`;
 * (a) one reminder at `startAt - reminderHoursBefore` (consent only).
 * Off when NODE_ENV=test, like the queue job.
 */
@Injectable()
export class ReservationsJobsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(ReservationsJobsService.name);
  private timer?: NodeJS.Timeout;

  constructor(
    private repo: ReservationsRepository,
    private config: ReservationConfigService,
    private reservations: ReservationsService,
    private notifications: GuestNotificationsService,
    private realtime: RealtimeService,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      WorkerHeartbeats.beat('reservations');
      this.runJobs().catch((e) => this.logger.warn(`Reservation jobs failed: ${(e as Error).message}`));
    }, RESERVATION_JOB_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  /** One pass of the periodic jobs. */
  runJobs(now = new Date()): Promise<JobResult> {
    return TenantContext.runAsSystem(async () => {
      const out: JobResult = { reminded: 0, reserved: 0, alerted: 0, noShows: 0 };
      const rows = await this.repo.jobCandidates(new Date(now.getTime() - LOOK_BACK_MS), new Date(now.getTime() + LOOK_AHEAD_MS));
      for (const r of rows) {
        try {
          const step = await this.process(r, now);
          out.reminded += step.reminded;
          out.reserved += step.reserved;
          out.alerted += step.alerted;
          out.noShows += step.noShows;
        } catch (err) {
          this.logger.warn(`Reservation job failed for ${r.id}: ${(err as Error).message}`);
        }
      }
      return out;
    });
  }

  private async process(r: ReservationRow, now: Date): Promise<JobResult> {
    const out: JobResult = { reminded: 0, reserved: 0, alerted: 0, noShows: 0 };
    const cfg = await this.config.get(r.outletId);
    const start = r.startAt.getTime();
    const t = now.getTime();

    if (cfg.autoNoShowAfterMinutes > 0 && t >= start + cfg.autoNoShowAfterMinutes * MIN_MS) {
      if (await this.reservations.markNoShowBySystem(r.id, now)) out.noShows += 1;
      return out;
    }
    if (t >= start + cfg.holdMinutes * MIN_MS && !r.holdAlertedAt) {
      if ((await this.repo.markHoldAlerted(r.id, now)) === 1) {
        await this.alertHost(r);
        out.alerted += 1;
      }
    }
    if (t >= start - cfg.reserveTableBeforeMinutes * MIN_MS && t < r.endAt.getTime()) {
      out.reserved += await this.reservations.reserveTables(r);
    }
    if (cfg.reminderHoursBefore > 0 && !r.reminderSentAt && r.phoneE164 && r.whatsappConsent && t < start && t >= start - cfg.reminderHoursBefore * 60 * MIN_MS) {
      if (await this.reservations.sendReminder(r, now, true)) out.reminded += 1;
    }
    return out;
  }

  private async alertHost(r: ReservationRow): Promise<void> {
    const users = await this.notifications.notify({
      tenantId: r.tenantId,
      outletId: r.outletId,
      permissionKey: 'reservations',
      type: 'reservation_hold',
      title: `${r.guestName} · booking is late`,
      body: `${r.guestName} (${r.partySize}) has not arrived yet`,
      data: { reservationId: r.id },
    });
    this.realtime.publish([
      ...users.map((u) => userEvent(u, 'reservation.hold', { reservationId: r.id })),
      outletEvent(r.outletId, 'reservation.updated', { reservationId: r.id, status: r.status }),
    ]);
  }
}
