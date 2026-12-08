import { Injectable, Logger, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { metrics } from '../../common/logging/metrics';
import { redact, redactObject } from '../../common/logging/redact';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { consentAllows, fingerprint, DiagLevelName } from '../saas/saas-math';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DiagEventInput, EffectiveConsent, HOUR_MS, MAX_MESSAGE } from './diagnostics.types';

/**
 * Stores diagnostic events as the tenant's consent allows (PLAN 2.6). `record` never throws: diagnostics must not
 * break the thing being diagnosed, so every failure is swallowed (and logged at debug level).
 */
@Injectable()
export class DiagnosticsService {
  private readonly logger = new Logger(DiagnosticsService.name);
  /** Clock; specs replace it. */
  now: () => Date = () => new Date();

  constructor(@Optional() private repo?: DiagnosticsRepository) {}

  /**
   * Level and FULL window in force right now. A tenant with an ACTIVE support session counts as FULL_DIAGNOSTIC until
   * the session's `endsAt`. No consent row: ERRORS_ONLY (the migration default).
   */
  async effectiveConsent(tenantId: string, now: Date = this.now()): Promise<EffectiveConsent & { baseLevel: DiagLevelName; sessionActive: boolean; sessionScope: string[] }> {
    const repo = this.repo!;
    const session = await repo.activeSession(tenantId, now);
    const row = await repo.findConsent(tenantId);
    const baseLevel = (row?.level ?? 'ERRORS_ONLY') as DiagLevelName;
    if (session?.endsAt) {
      return { level: 'FULL_DIAGNOSTIC', fullUntil: session.endsAt, baseLevel, sessionActive: true, sessionScope: session.scope ?? [] };
    }
    return { level: baseLevel, fullUntil: row?.fullUntil ?? null, baseLevel, sessionActive: false, sessionScope: [] };
  }

  async record(e: DiagEventInput): Promise<void> {
    try {
      if (!this.repo || !e?.tenantId) return;
      const repo = this.repo;
      const now = this.now();
      await TenantContext.runAsSystem(async () => {
        const consent = await this.effectiveConsent(e.tenantId, now);
        if (!consentAllows(consent.level, consent.fullUntil, now, e.severity, e.source)) return;

        const message = redact(String(e.message ?? '')).slice(0, MAX_MESSAGE);
        const context = e.context ? redactObject(e.context) : undefined;
        const fp = fingerprint(e.source, e.code ?? null, message);
        const existing = await repo.findRecentByFingerprint(e.tenantId, fp, new Date(now.getTime() - HOUR_MS));
        if (existing) {
          await repo.bumpEvent(existing.id, now, { requestId: e.requestId, durationMs: e.durationMs });
        } else {
          await repo.createEvent({
            tenantId: e.tenantId,
            outletId: e.outletId ?? null,
            deviceId: e.deviceId ?? null,
            source: e.source,
            severity: e.severity,
            code: e.code ?? null,
            message,
            featureKey: e.featureKey ?? null,
            flagKeys: e.flagKeys ?? [],
            requestId: e.requestId ?? null,
            appVersion: e.appVersion ?? null,
            durationMs: e.durationMs ?? null,
            context: context as Prisma.InputJsonValue | undefined,
            fingerprint: fp,
            count: 1,
            createdAt: now,
            lastSeenAt: now,
          });
        }
        metrics.inc('diag_events_total', { severity: e.severity });
      });
    } catch (err) {
      this.logger.debug(`Diagnostics record skipped: ${(err as Error).message}`);
    }
  }
}
