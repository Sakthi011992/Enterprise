import { Injectable, Optional } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { apiError } from '../../common/filters/api-error';
import { ConsentService } from '../diagnostics/consent.service';
import { EntitlementService } from '../entitlements/entitlement.service';
import { PlatformAuditService } from '../platform/audit/platform-audit.service';
import { RealtimeService } from '../realtime/realtime.service';
import { AlertService } from './alert.service';
import { SessionActionDto } from './dto/support.dto';
import { SupportRepository } from './support.repository';

export const VIEW_AS_MAX_MINUTES = 30;

type OpenSession = NonNullable<Awaited<ReturnType<SupportRepository['findSession']>>>;

/** Actions a platform user runs inside an ACTIVE live session, and the read-only "view as tenant" token. */
@Injectable()
export class ActionsService {
  now: () => Date = () => new Date();

  constructor(
    private repo: SupportRepository,
    private consent: ConsentService,
    private jwt: JwtService,
    private config: ConfigService,
    @Optional() private realtime?: RealtimeService,
    @Optional() private entitlements?: EntitlementService,
    @Optional() private audit?: PlatformAuditService,
    @Optional() private alerts?: AlertService,
  ) {}

  /** The session must be ACTIVE (approved, not past `endsAt`) and carry `scope`. */
  async requireActive(sessionId: string, scope: 'ACTIONS' | 'VIEW_AS' | 'LOGS'): Promise<OpenSession> {
    const s = await this.repo.findSession(sessionId);
    if (!s) throw apiError(404, 'SESSION_NOT_FOUND', 'Session not found');
    const now = this.now();
    if (s.status !== 'ACTIVE' || !s.endsAt || s.endsAt <= now) throw apiError(409, 'SESSION_NOT_ACTIVE', 'The customer has not approved this session, or it has ended');
    if (!(s.scope ?? []).includes(scope)) throw apiError(403, 'SCOPE_NOT_GRANTED', `This session does not include ${scope}`);
    return s;
  }

  async perform(platformUserId: string, sessionId: string, dto: SessionActionDto) {
    const session = await this.requireActive(sessionId, 'ACTIONS');
    const outletIds = await this.outletsFor(session.tenantId, session.deviceId);
    let result: string;

    switch (dto.action) {
      case 'REFRESH_CONFIG':
      case 'RESTART_APP':
        this.emit(outletIds, session, dto);
        result = `Sent to ${outletIds.length} outlet(s)`;
        break;
      case 'CLEAR_PRINT_QUEUE': {
        const cleared = await this.repo.clearPrintQueue(session.tenantId, outletIds, this.now());
        this.emit(outletIds, session, dto);
        result = `Cleared ${cleared.count} print job(s)`;
        break;
      }
      case 'VERBOSE_LOGS': {
        const until = await this.consent.verboseWindow(session.tenantId, platformUserId);
        result = `Verbose logs until ${until.toISOString()}`;
        break;
      }
      case 'ROLLBACK_FLAG': {
        if (!dto.target) throw apiError(400, 'TARGET_REQUIRED', 'Name the feature flag to roll back');
        await this.repo.upsertTenantFlag(session.tenantId, dto.target, false, `Rolled back by support (session ${session.id})`, platformUserId);
        this.entitlements?.invalidate(session.tenantId);
        await this.alerts?.raise({ tenantId: session.tenantId, kind: 'FLAG_ROLLBACK', severity: 'P3', title: `Flag ${dto.target} rolled back for one tenant`, detail: `By support in session ${session.id}` });
        result = `Flag ${dto.target} is off for this tenant`;
        break;
      }
      default:
        throw apiError(400, 'INVALID_ACTION', 'Unknown action');
    }

    const action = await this.repo.createAction({
      sessionId: session.id,
      tenantId: session.tenantId,
      action: dto.action,
      target: dto.target ?? null,
      result,
      platformUserId,
    });
    await this.audit?.log({ platformUserId, tenantId: session.tenantId, action: 'SUPPORT_ACTION', entity: 'support_session', entityId: session.id, metadata: { action: dto.action, target: dto.target ?? null } });
    return action;
  }

  /** A tenant access token, signed like a normal one, with `imp` and every permission at VIEW (enforced by the guard). */
  async viewAs(platformUserId: string, sessionId: string) {
    const session = await this.requireActive(sessionId, 'VIEW_AS');
    const now = this.now();
    const device = session.deviceId ? await this.repo.findDevice(session.tenantId, session.deviceId) : null;
    const target = await this.repo.findImpersonationTarget(session.tenantId, device?.outletId);
    if (!target) throw apiError(409, 'NO_ADMIN_TO_VIEW_AS', 'This tenant has no active admin to view as');

    const remainingSec = Math.floor(((session.endsAt as Date).getTime() - now.getTime()) / 1000);
    const ttlSec = Math.max(1, Math.min(VIEW_AS_MAX_MINUTES * 60, remainingSec));
    const accessToken = await this.jwt.signAsync(
      {
        sub: target.user.id,
        username: target.user.username,
        tenantId: session.tenantId,
        outletId: target.outletId,
        personaId: target.personaId,
        personaKey: target.persona.key,
        tokenVersion: target.user.tokenVersion,
        imp: platformUserId,
        sid: session.id, // checked on every request: the token dies with the session
      },
      { secret: this.config.get<string>('JWT_ACCESS_SECRET'), expiresIn: ttlSec },
    );
    await this.repo.createAction({ sessionId: session.id, tenantId: session.tenantId, action: 'VIEW_AS', target: target.user.username, result: `Read-only token for ${Math.ceil(ttlSec / 60)} min`, platformUserId });
    await this.audit?.log({ platformUserId, tenantId: session.tenantId, action: 'SUPPORT_VIEW_AS', entity: 'support_session', entityId: session.id });
    return { accessToken, expiresAt: new Date(now.getTime() + ttlSec * 1000), tenantId: session.tenantId, outletId: target.outletId, readOnly: true };
  }

  private async outletsFor(tenantId: string, deviceId: string | null): Promise<string[]> {
    if (deviceId) {
      const d = await this.repo.findDevice(tenantId, deviceId);
      if (d) return [d.outletId];
    }
    return (await this.repo.tenantOutletIds(tenantId)).map((o) => o.id);
  }

  private emit(outletIds: string[], session: OpenSession, dto: SessionActionDto): void {
    const payload = { sessionId: session.id, action: dto.action, deviceId: session.deviceId, target: dto.target ?? null };
    for (const id of outletIds) this.realtime?.emitToOutlet(id, 'support.command', payload);
  }
}
