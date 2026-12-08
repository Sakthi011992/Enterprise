import { Injectable, Optional } from '@nestjs/common';
import { apiError } from '../../common/filters/api-error';
import { redactObject } from '../../common/logging/redact';
import { DiagnosticsRepository } from '../diagnostics/diagnostics.repository';
import { DiagnosticsService } from '../diagnostics/diagnostics.service';
import { HOUR_MS, MINUTE_MS } from '../diagnostics/diagnostics.types';
import { requestStats } from '../diagnostics/request-stats';
import { PlatformAuditService } from '../platform/audit/platform-audit.service';
import { LogsQueryDto } from './dto/support.dto';
import { SupportRepository } from './support.repository';

const ONLINE_MS = 10 * MINUTE_MS;

/** Platform support console: tenant health list, tenant panel and the masked, consent-gated log tail. */
@Injectable()
export class ConsoleService {
  now: () => Date = () => new Date();

  constructor(
    private repo: SupportRepository,
    private diag: DiagnosticsRepository,
    private diagnostics: DiagnosticsService,
    @Optional() private audit?: PlatformAuditService,
  ) {}

  async overview() {
    const now = this.now();
    const [tenants, subs, consents, tickets, errors] = await Promise.all([
      this.repo.tenants(),
      this.repo.subscriptions(),
      this.repo.consents(),
      this.repo.openTicketCounts(),
      this.repo.errorCountsSince(new Date(now.getTime() - HOUR_MS)),
    ]);
    const sub = new Map(subs.map((s) => [s.tenantId, s]));
    const level = new Map(consents.map((c) => [c.tenantId, c.level]));
    const tk = new Map(tickets.map((t) => [t.tenantId, t]));
    const er = new Map(errors.map((e) => [e.tenantId, e.errors]));
    const data = tenants.map((t) => {
      const open = tk.get(t.id)?.open ?? 0;
      const p1 = tk.get(t.id)?.p1 ?? 0;
      const errors1h = er.get(t.id) ?? 0;
      return {
        tenantId: t.id,
        name: t.name,
        slug: t.slug,
        plan: sub.get(t.id)?.plan ?? null,
        subscriptionStatus: sub.get(t.id)?.status ?? null,
        accessLevel: level.get(t.id) ?? 'ERRORS_ONLY',
        openTickets: open,
        p1Open: p1,
        errors1h,
        health: p1 > 0 ? 'INCIDENT' : errors1h > 0 || open > 0 ? 'ISSUES' : 'OK',
      };
    });
    return { data };
  }

  async tenantPanel(platformUserId: string, tenantId: string) {
    const tenant = await this.repo.tenant(tenantId);
    if (!tenant) throw apiError(404, 'TENANT_NOT_FOUND', 'Tenant not found');
    const now = this.now();
    const hourAgo = new Date(now.getTime() - HOUR_MS);
    const [sub, consent, devices, errors1h, failedPayments1h, syncBacklog, tickets] = await Promise.all([
      this.repo.subscriptionOf(tenantId),
      this.diagnostics.effectiveConsent(tenantId, now),
      this.repo.devicesOf(tenantId),
      this.diag.sumEvents(tenantId, 'API', 'ERROR', hourAgo),
      this.diag.sumEvents(tenantId, 'PAYMENT', 'ERROR', hourAgo),
      this.repo.staleSyncJobs(tenantId, new Date(now.getTime() - 5 * MINUTE_MS)),
      this.repo.openTicketCounts(),
    ]);
    const requests1h = requestStats.window(tenantId, now, HOUR_MS);
    const versions = new Map<string, number>();
    for (const d of devices) if (d.appVersion) versions.set(d.appVersion, (versions.get(d.appVersion) ?? 0) + 1);
    await this.audit?.log({ platformUserId, tenantId, action: 'SUPPORT_TENANT_VIEW', entity: 'tenant', entityId: tenantId });
    return {
      tenant,
      plan: sub?.plan ?? null,
      subscriptionStatus: sub?.status ?? null,
      appVersions: [...versions.entries()].map(([version, devices]) => ({ version, devices })),
      accessLevel: consent.level,
      liveSession: consent.sessionActive,
      errorRate1h: requests1h > 0 ? Math.round((errors1h / requests1h) * 10000) / 100 : null,
      errors1h,
      failedPayments1h,
      devices: { online: devices.filter((d) => d.lastSeenAt && now.getTime() - d.lastSeenAt.getTime() <= ONLINE_MS).length, total: devices.length },
      syncBacklog,
      openTickets: tickets.find((t) => t.tenantId === tenantId)?.open ?? 0,
    };
  }

  /** Masked events. Allowed at consent Standard or higher, or inside an ACTIVE session with LOGS; else 403. */
  async logs(platformUserId: string, tenantId: string, q: LogsQueryDto) {
    if (!(await this.repo.tenant(tenantId))) throw apiError(404, 'TENANT_NOT_FOUND', 'Tenant not found');
    const now = this.now();
    const consent = await this.diagnostics.effectiveConsent(tenantId, now);
    const sessionLogs = consent.sessionActive && consent.sessionScope.includes('LOGS');
    const levelOk = consent.baseLevel === 'STANDARD' || consent.baseLevel === 'FULL_DIAGNOSTIC';
    if (!sessionLogs && !levelOk) {
      throw apiError(403, 'CONSENT_REQUIRED', 'This customer has not allowed support to see logs', { level: consent.baseLevel });
    }
    const after = q.after ? new Date(q.after) : undefined;
    if (after && Number.isNaN(after.getTime())) throw apiError(400, 'INVALID_AFTER', 'after must be an ISO timestamp');
    const rows = await this.diag.listEvents(tenantId, {
      since: after ? undefined : new Date(now.getTime() - 24 * HOUR_MS),
      after,
      minSeverity: q.severity ?? 'WARN',
      deviceId: q.deviceId,
      take: 200,
    });
    await this.audit?.log({ platformUserId, tenantId, action: 'SUPPORT_LOGS_VIEW', entity: 'tenant', entityId: tenantId });
    return {
      data: rows.map((r) =>
        redactObject({
          id: r.id,
          time: r.lastSeenAt,
          source: r.source,
          severity: r.severity,
          code: r.code,
          message: r.message,
          count: r.count,
          deviceId: r.deviceId,
          appVersion: r.appVersion,
          featureKey: r.featureKey,
          flagKeys: r.flagKeys,
          requestId: r.requestId,
        }),
      ),
    };
  }
}
