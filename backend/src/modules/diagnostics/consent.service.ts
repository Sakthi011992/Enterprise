import { Injectable, Logger } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { TenantContext } from '../../common/tenancy/tenant-context';
import type { DiagLevelName } from '../saas/saas-math';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DAY_MS, DIAG_LEVELS, HOUR_MS } from './diagnostics.types';

export type ConsentView = { level: DiagLevelName; fullUntil: Date | null; liveSessionsAllowed: true };

/** Tenant diagnostics consent: Off, Errors only, Standard, Full diagnostic (24 h, then Standard). */
@Injectable()
export class ConsentService {
  private readonly logger = new Logger(ConsentService.name);
  now: () => Date = () => new Date();

  constructor(private repo: DiagnosticsRepository) {}

  async get(tenantId: string): Promise<ConsentView> {
    const row = await this.repo.findConsent(tenantId);
    const now = this.now();
    let level = (row?.level ?? 'ERRORS_ONLY') as DiagLevelName;
    let fullUntil = row?.fullUntil ?? null;
    // The reset job runs every minute; never show an expired FULL window meanwhile.
    if (level === 'FULL_DIAGNOSTIC' && (!fullUntil || fullUntil <= now)) {
      level = 'STANDARD';
      fullUntil = null;
    }
    return { level, fullUntil, liveSessionsAllowed: true };
  }

  async set(auth: AuthUser, level: DiagLevelName): Promise<ConsentView> {
    if (!DIAG_LEVELS.includes(level)) throw apiError(400, 'INVALID_LEVEL', 'Unknown diagnostics level');
    const before = await this.get(auth.tenantId);
    const now = this.now();
    const fullUntil = level === 'FULL_DIAGNOSTIC' ? new Date(now.getTime() + DAY_MS) : null;
    await this.repo.upsertConsent(auth.tenantId, level, fullUntil, auth.userId);
    await this.repo.addAudit(auth.tenantId, auth.userId, 'CONSENT_CHANGED', 'diagnostics_consent', { from: before.level, to: level, fullUntil });
    return { level, fullUntil, liveSessionsAllowed: true };
  }

  /** "End all support access": ends every open live session and goes back to Errors only. */
  async endAllAccess(auth: AuthUser): Promise<{ ended: number; level: DiagLevelName }> {
    const now = this.now();
    const ended = await this.repo.endActiveSessions(auth.tenantId, now, `TENANT:${auth.userId}`);
    await this.repo.upsertConsent(auth.tenantId, 'ERRORS_ONLY', null, auth.userId);
    await this.repo.addAudit(auth.tenantId, auth.userId, 'END_ALL_ACCESS', 'diagnostics_consent', { sessionsEnded: ended.count });
    return { ended: ended.count, level: 'ERRORS_ONLY' };
  }

  /** Support's "Verbose logs 1 h": a one hour FULL window, whatever the level was. */
  async verboseWindow(tenantId: string, actorLabel: string): Promise<Date> {
    const until = new Date(this.now().getTime() + HOUR_MS);
    await this.repo.upsertConsent(tenantId, 'FULL_DIAGNOSTIC', until, null);
    await this.repo.addAudit(tenantId, null, 'VERBOSE_LOGS', 'diagnostics_consent', { by: actorLabel, fullUntil: until });
    return until;
  }

  /** Job: FULL windows that ended go back to STANDARD. Returns how many tenants were reset. */
  async resetExpired(now: Date = this.now()): Promise<number> {
    return TenantContext.runAsSystem(async () => {
      const due = await this.repo.expiredFullTenants(now);
      if (!due.length) return 0;
      await this.repo.resetExpiredFull(now);
      for (const d of due) {
        try {
          await this.repo.addAudit(d.tenantId, null, 'FULL_DIAGNOSTIC_EXPIRED', 'diagnostics_consent', { to: 'STANDARD' });
        } catch (e) {
          this.logger.debug(`Audit of consent reset failed: ${(e as Error).message}`);
        }
      }
      return due.length;
    });
  }
}
