import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { TenantContext } from '../../../common/tenancy/tenant-context';
import { WorkerHeartbeats } from '../../diagnostics/worker-heartbeats';
import { HrConfigService } from '../../hr-config/hr-config.service';
import { GuestNotificationsService } from '../../notifications/guest-notifications.service';
import { AttendanceRepository } from './attendance.repository';

export const ATTENDANCE_JOB_INTERVAL_MS = 5 * 60_000;
const MIN_MS = 60_000;
/** Shifts that started longer ago than this are no longer alerted (a restart must not replay old shifts). */
const LOOK_BACK_MS = 6 * 60 * MIN_MS;

/** "4:00 pm" in the outlet's time zone. */
export function localTimeLabel(at: Date, tz: string): string {
  // Newer ICU puts a narrow no-break space before AM/PM: normalise it to a plain space.
  return new Intl.DateTimeFormat('en-US', { timeZone: tz, hour: 'numeric', minute: '2-digit', hour12: true }).format(at).replace(/\s+/g, ' ').toLowerCase();
}

/**
 * Absent alerts (PLAN 2.5), every 5 minutes, as system: at `start + absentAfterMinutes` with no clock-in, managers
 * and HR (`hr.attendance` EDIT at the outlet) get one notification ("Ravi absent · 4:00 pm shift"). One alert per
 * shift (a Notification with `data.kind = HR_ABSENT` and the shift id). Missing clock-outs are not a job: they are
 * computed in the reads. Off when NODE_ENV=test.
 */
@Injectable()
export class AttendanceJobsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(AttendanceJobsService.name);
  private timer?: NodeJS.Timeout;

  constructor(
    private repo: AttendanceRepository,
    private config: HrConfigService,
    private notifications: GuestNotificationsService,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      WorkerHeartbeats.beat('attendance');
      this.runJobs().catch((e) => this.logger.warn(`Attendance jobs failed: ${(e as Error).message}`));
    }, ATTENDANCE_JOB_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  /** One pass; returns how many absent alerts were created. */
  runJobs(now: Date = new Date()): Promise<{ alerted: number }> {
    return TenantContext.runAsSystem(async () => {
      let alerted = 0;
      const shifts = await this.repo.jobShifts(new Date(now.getTime() - LOOK_BACK_MS), now);
      if (!shifts.length) return { alerted };
      const outlets = new Map((await this.repo.outletsByIds([...new Set(shifts.map((s) => s.outletId))])).map((o) => [o.id, o]));
      const staff = new Map((await this.repo.profilesByIds([...new Set(shifts.map((s) => s.staffId))])).map((s) => [s.id, s]));

      for (const s of shifts) {
        try {
          const outlet = outlets.get(s.outletId);
          const who = staff.get(s.staffId);
          if (!outlet || !who) continue;
          const cfg = await this.config.get(s.outletId);
          if (now.getTime() < s.startAt.getTime() + cfg.absentAfterMinutes * MIN_MS) continue;
          if (await this.repo.hasClockInAround(s.staffId, new Date(s.startAt.getTime() - 4 * 60 * MIN_MS), s.endAt)) continue;
          if (await this.repo.absentAlertExists(s.tenantId, s.id)) continue;
          const users = await this.notifications.notify({
            tenantId: s.tenantId,
            outletId: s.outletId,
            permissionKey: 'hr.attendance',
            type: 'alert',
            title: `${who.name} absent · ${localTimeLabel(s.startAt, outlet.timezone)} shift`,
            body: `${who.name} has not clocked in ${cfg.absentAfterMinutes} minutes after the start of the shift.`,
            data: { kind: 'HR_ABSENT', shiftId: s.id, staffId: s.staffId, outletId: s.outletId },
          });
          if (users.length) alerted += 1;
        } catch (err) {
          this.logger.warn(`Absent alert failed for shift ${s.id}: ${(err as Error).message}`);
        }
      }
      return { alerted };
    });
  }
}
