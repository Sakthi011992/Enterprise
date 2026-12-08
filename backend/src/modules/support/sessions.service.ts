import { Injectable, Optional } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { redact } from '../../common/logging/redact';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { PlatformAuditService } from '../platform/audit/platform-audit.service';
import { RequestSessionDto } from './dto/support.dto';
import { SupportRepository } from './support.repository';

export const REQUEST_EXPIRY_MS = 24 * 60 * 60_000;
export const DEFAULT_SESSION_MINUTES = 30;

export type AccessLogEntry = { at: Date; kind: 'CONSENT' | 'SESSION' | 'ACTION' | 'PLATFORM_VIEW'; actor: string | null; text: string; refId?: string };

/** Live support sessions: requested by platform staff, approved by the tenant admin, timed, ended or expired. */
@Injectable()
export class SessionsService {
  now: () => Date = () => new Date();

  constructor(
    private repo: SupportRepository,
    @Optional() private audit?: PlatformAuditService,
  ) {}

  // ----------------------------------------------------------------- platform
  async request(platformUserId: string, dto: RequestSessionDto) {
    if (!(await this.repo.tenant(dto.tenantId))) throw apiError(404, 'TENANT_NOT_FOUND', 'Tenant not found');
    if (dto.deviceId && !(await this.repo.findDevice(dto.tenantId, dto.deviceId))) throw apiError(404, 'DEVICE_NOT_FOUND', 'Device not found');
    if (await this.repo.openSessionFor(dto.tenantId)) throw apiError(409, 'SESSION_ALREADY_OPEN', 'This tenant already has a requested or active session');
    const session = await this.repo.createSession({
      tenantId: dto.tenantId,
      ticketId: dto.ticketId ?? null,
      deviceId: dto.deviceId ?? null,
      requestedById: platformUserId,
      reason: redact(dto.reason),
      scope: dto.scope,
      minutes: dto.minutes ?? DEFAULT_SESSION_MINUTES,
      status: 'REQUESTED',
    });
    await this.repo.createNotification({
      tenantId: dto.tenantId,
      type: 'support',
      title: 'Support asks for a live session',
      body: redact(dto.reason).slice(0, 300),
      permissionKey: 'support.manage',
      data: { sessionId: session.id },
    });
    await this.audit?.log({ platformUserId, tenantId: dto.tenantId, action: 'SUPPORT_SESSION_REQUEST', entity: 'support_session', entityId: session.id, reason: dto.reason });
    return session;
  }

  platformList(q: { tenantId?: string; status?: string }) {
    return this.repo.listSessions(q).then((data) => ({ data }));
  }

  async platformGet(id: string) {
    const s = await this.repo.findSession(id);
    if (!s) throw apiError(404, 'SESSION_NOT_FOUND', 'Session not found');
    return s;
  }

  async platformEnd(platformUserId: string, id: string) {
    const s = await this.platformGet(id);
    if (!['ACTIVE', 'REQUESTED'].includes(s.status)) throw apiError(409, 'SESSION_NOT_OPEN', 'This session is not open');
    const ended = await this.repo.updateSession(id, { status: 'ENDED', endedAt: this.now(), endedBy: `PLATFORM:${platformUserId}` });
    await this.audit?.log({ platformUserId, tenantId: s.tenantId, action: 'SUPPORT_SESSION_END', entity: 'support_session', entityId: id });
    return ended;
  }

  // ------------------------------------------------------------------- tenant
  list(auth: AuthUser, status?: string) {
    return this.repo.listSessions({ tenantId: auth.tenantId, status }).then((data) => ({ data }));
  }

  /** Approve: ACTIVE for 15, 30 or 60 minutes (default: what support asked for). Decline: DECLINED. */
  async decide(auth: AuthUser, id: string, approve: boolean, minutes?: number) {
    const s = await this.repo.findSession(id, auth.tenantId);
    if (!s) throw apiError(404, 'SESSION_NOT_FOUND', 'Session not found');
    if (s.status !== 'REQUESTED') throw apiError(409, 'SESSION_NOT_PENDING', 'This request was already answered');
    const now = this.now();
    if (!approve) {
      return this.repo.updateSession(id, { status: 'DECLINED', endedAt: now, endedBy: `TENANT:${auth.userId}` });
    }
    const mins = minutes ?? s.minutes ?? DEFAULT_SESSION_MINUTES;
    return this.repo.updateSession(id, {
      status: 'ACTIVE',
      approvedById: auth.userId,
      approvedAt: now,
      minutes: mins,
      endsAt: new Date(now.getTime() + mins * 60_000),
    });
  }

  async end(auth: AuthUser, id: string) {
    const s = await this.repo.findSession(id, auth.tenantId);
    if (!s) throw apiError(404, 'SESSION_NOT_FOUND', 'Session not found');
    if (!['ACTIVE', 'REQUESTED'].includes(s.status)) throw apiError(409, 'SESSION_NOT_OPEN', 'This session is not open');
    const status = s.status === 'REQUESTED' ? 'DECLINED' : 'ENDED';
    return this.repo.updateSession(id, { status, endedAt: this.now(), endedBy: `TENANT:${auth.userId}` });
  }

  /** Consent changes, sessions, actions and platform views of this tenant, newest first. */
  async accessLog(auth: AuthUser, take = 200): Promise<{ data: AccessLogEntry[] }> {
    const [consent, sessions, actions, views] = await Promise.all([
      this.repo.consentAudit(auth.tenantId, take),
      this.repo.listSessions({ tenantId: auth.tenantId, take }),
      this.repo.listActions(auth.tenantId, take),
      this.repo.platformViews(auth.tenantId, take),
    ]);
    const platformIds = new Set<string>();
    for (const s of sessions) platformIds.add(s.requestedById);
    for (const a of actions) platformIds.add(a.platformUserId);
    for (const v of views) if (v.platformUserId) platformIds.add(v.platformUserId);
    const names = platformIds.size ? await this.repo.platformUserNames([...platformIds]) : [];
    const nameOf = (id: string | null) => (id ? (names.find((n) => n.id === id)?.name ?? 'Support') : null);

    const out: AccessLogEntry[] = [];
    for (const c of consent) {
      const m = (c.metadata ?? {}) as { from?: string; to?: string; sessionsEnded?: number; by?: string };
      const text =
        c.action === 'END_ALL_ACCESS'
          ? `All support access ended (${m.sessionsEnded ?? 0} session(s))`
          : c.action === 'VERBOSE_LOGS'
            ? 'Verbose logs turned on for 1 hour by support'
            : c.action === 'FULL_DIAGNOSTIC_EXPIRED'
              ? 'Full diagnostic window ended, back to Standard'
              : `Diagnostics level changed from ${m.from ?? '?'} to ${m.to ?? '?'}`;
      out.push({ at: c.createdAt, kind: 'CONSENT', actor: c.actorId, text, refId: c.id });
    }
    for (const s of sessions) {
      out.push({ at: s.createdAt, kind: 'SESSION', actor: nameOf(s.requestedById), text: `Live session requested: ${s.reason}`, refId: s.id });
      if (s.approvedAt) out.push({ at: s.approvedAt, kind: 'SESSION', actor: s.approvedById, text: `Live session approved for ${s.minutes} minutes`, refId: s.id });
      if (s.endedAt) out.push({ at: s.endedAt, kind: 'SESSION', actor: s.endedBy, text: `Live session ${s.status.toLowerCase()}`, refId: s.id });
    }
    for (const a of actions) {
      out.push({ at: a.createdAt, kind: 'ACTION', actor: nameOf(a.platformUserId), text: `${a.action}${a.target ? ` (${a.target})` : ''}${a.result ? `: ${a.result}` : ''}`, refId: a.id });
    }
    for (const v of views) {
      out.push({ at: v.createdAt, kind: 'PLATFORM_VIEW', actor: nameOf(v.platformUserId), text: v.action === 'SUPPORT_VIEW_AS' ? 'Viewed the app as your team (read-only)' : 'Viewed your logs', refId: v.id });
    }
    out.sort((a, b) => b.at.getTime() - a.at.getTime());
    return { data: out.slice(0, take) };
  }

  // ---------------------------------------------------------------------- job
  /** Active sessions past `endsAt` become EXPIRED; requests nobody answered in 24 h too. */
  runExpiry(now: Date = this.now()): Promise<{ expired: number; lapsed: number }> {
    return TenantContext.runAsSystem(async () => {
      const expired = (await this.repo.expireActive(now)).count;
      const lapsed = (await this.repo.expireRequested(new Date(now.getTime() - REQUEST_EXPIRY_MS), now)).count;
      return { expired, lapsed };
    });
  }
}
