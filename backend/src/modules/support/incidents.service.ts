import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { DiagnosticsRepository } from '../diagnostics/diagnostics.repository';
import { MINUTE_MS } from '../diagnostics/diagnostics.types';
import { requestStats } from '../diagnostics/request-stats';
import { incidentFor } from '../saas/saas-math';
import { SessionsService } from './sessions.service';
import { SupportRepository } from './support.repository';
import { TicketsService } from './tickets.service';

export const INCIDENT_WINDOW_MS = 15 * MINUTE_MS;
export const INCIDENTS_INTERVAL_MS = MINUTE_MS;

/**
 * Every minute: per tenant, requests (counted in memory by the request middleware), API ERROR events and PAYMENT
 * events over 15 minutes go through `incidentFor`. A P1 opens one auto ticket (never a second while one is open)
 * and raises an alert. Also drives the session expiry job.
 */
@Injectable()
export class IncidentsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(IncidentsService.name);
  private timer?: NodeJS.Timeout;
  now: () => Date = () => new Date();

  constructor(
    private repo: SupportRepository,
    private diag: DiagnosticsRepository,
    private tickets: TicketsService,
    private sessions: SessionsService,
  ) {}

  onModuleInit(): void {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => {
      this.tick().catch((e) => this.logger.warn(`Incident job failed: ${(e as Error).message}`));
    }, INCIDENTS_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  private async tick(): Promise<void> {
    await this.runOnce();
    await this.sessions.runExpiry();
  }

  /** One pass. Returns the tenants for which a new incident ticket was opened. */
  runOnce(now: Date = this.now()): Promise<string[]> {
    return TenantContext.runAsSystem(async () => {
      const opened: string[] = [];
      const since = new Date(now.getTime() - INCIDENT_WINDOW_MS);
      for (const t of await this.repo.activeTenantIds()) {
        try {
          const requests = requestStats.window(t.id, now, INCIDENT_WINDOW_MS);
          const errors = await this.diag.sumEvents(t.id, 'API', 'ERROR', since);
          const failedPayments = await this.diag.sumEvents(t.id, 'PAYMENT', 'ERROR', since);
          if (incidentFor({ requests, errors, failedPayments }) !== 'P1') continue;
          const why = failedPayments >= 5 ? `${failedPayments} failed payments in 15 minutes` : `${errors} errors in ${requests} requests in 15 minutes`;
          const ticket = await this.tickets.createIncident(t.id, 'Automatic incident: error rate is high', why);
          if (ticket) opened.push(t.id);
        } catch (e) {
          this.logger.warn(`Incident check failed for tenant ${t.id}: ${(e as Error).message}`);
        }
      }
      return opened;
    });
  }
}
