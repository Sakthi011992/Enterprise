import { Body, Controller, Get, HttpCode, Optional, Param, Post, Put, Query } from '@nestjs/common';
import { IsIn } from 'class-validator';
import { apiError } from '../../common/filters/api-error';
import { RealtimeService } from '../realtime/realtime.service';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { redactObject } from '../../common/logging/redact';
import { ClientEventsService } from './client-events.service';
import { ConsentService } from './consent.service';
import { ClientEventsDto, HealthQueryDto, IssuesQueryDto, SetConsentDto } from './dto/diagnostics.dto';
import { DiagnosticsRepository } from './diagnostics.repository';
import { DAY_MS } from './diagnostics.types';
import { HealthService } from './health.service';

class IssueActionDto {
  @IsIn(['RESTART_DEVICE', 'RETRY'])
  action!: 'RESTART_DEVICE' | 'RETRY';
}

/** Tenant side of monitoring: consent, health, issues, checks and the client events endpoint. */
@ApiTags('diagnostics')
@ApiBearerAuth()
@Controller('diagnostics')
export class DiagnosticsController {
  constructor(
    private readonly consent: ConsentService,
    private readonly health: HealthService,
    private readonly clientEvents: ClientEventsService,
    private readonly repo: DiagnosticsRepository,
    @Optional() private readonly realtime?: RealtimeService,
  ) {}

  @Get('consent')
  @Can('support.manage', 'VIEW')
  getConsent(@CurrentUser() auth: AuthUser) {
    return this.consent.get(auth.tenantId);
  }

  @Put('consent')
  @Can('support.manage', 'EDIT')
  setConsent(@Body() dto: SetConsentDto, @CurrentUser() auth: AuthUser) {
    return this.consent.set(auth, dto.level);
  }

  @Post('consent/end-all-access')
  @HttpCode(200)
  @Can('support.manage', 'EDIT')
  endAll(@CurrentUser() auth: AuthUser) {
    return this.consent.endAllAccess(auth);
  }

  @Get('health')
  @Can('support.manage', 'VIEW')
  getHealth(@Query() q: HealthQueryDto, @CurrentUser() auth: AuthUser) {
    return this.health.health(auth.tenantId, q.outletId);
  }

  @Get('issues')
  @Can('support.manage', 'VIEW')
  issues(@Query() q: IssuesQueryDto, @CurrentUser() auth: AuthUser) {
    return this.health.issues(auth.tenantId, q);
  }

  @Get('checks')
  @Can('support.manage', 'VIEW')
  checks(@CurrentUser() auth: AuthUser) {
    return this.health.checks(auth.tenantId);
  }

  /** "Download my logs": the tenant's own stored (masked) events of the last 24 hours. */
  @Get('logs')
  @Can('support.manage', 'VIEW')
  async logs(@CurrentUser() auth: AuthUser) {
    const rows = await this.repo.listEvents(auth.tenantId, { since: new Date(Date.now() - DAY_MS), take: 1000 });
    return { data: rows.map((r) => redactObject({ id: r.id, at: r.lastSeenAt, source: r.source, severity: r.severity, code: r.code, message: r.message, count: r.count, deviceId: r.deviceId, appVersion: r.appVersion })) };
  }

  /** Any signed-in device: batched client events (max 50) and/or a heartbeat. Rate limited. */
  @Post('client-events')
  @HttpCode(200)
  ingest(@Body() dto: ClientEventsDto, @CurrentUser() auth: AuthUser) {
    return this.clientEvents.ingest(auth, dto);
  }

  @Post('heartbeat')
  @HttpCode(200)
  heartbeat(@Body() dto: ClientEventsDto, @CurrentUser() auth: AuthUser) {
    return this.clientEvents.ingest(auth, { ...dto, events: [] });
  }

  /** Recent issues actions: restart the device's app (support.command to its outlet) or mark it for retry. */
  @Post('issues/:id/action')
  @HttpCode(200)
  @Can('support.manage', 'EDIT')
  async issueAction(@Param('id') id: string, @Body() dto: IssueActionDto, @CurrentUser() auth: AuthUser) {
    const ev = await this.repo.findEvent(auth.tenantId, id);
    if (!ev) throw apiError(404, 'NOT_FOUND', 'Issue not found');
    if (dto.action === 'RESTART_DEVICE') {
      this.realtime?.emitToOutlet(ev.outletId ?? auth.outletId, 'support.command', { sessionId: null, action: 'RESTART_APP', deviceId: ev.deviceId, target: null });
    }
    await this.repo.setEventStatus(auth.tenantId, id, dto.action === 'RETRY' ? 'AUTO_FIXED' : 'SENT_TO_SUPPORT');
    return { ok: true };
  }
}
