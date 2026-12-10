import { Body, Controller, Get, HttpCode, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Public } from '../../common/decorators/public.decorator';
import { PlatformAuthGuard } from '../platform/auth/platform-auth.guard';
import { CurrentPlatformUser } from '../platform/auth/platform.decorators';
import { ActionsService } from './actions.service';
import { AlertService } from './alert.service';
import { ConsoleService } from './console.service';
import { AssignDto, CloseTicketDto, LogsQueryDto, NoteDto, PriorityDto, RequestSessionDto, SessionActionDto, StatusDto, TicketQueryDto } from './dto/support.dto';
import { SessionsService } from './sessions.service';
import { TicketsService } from './tickets.service';

type PUser = { id: string; email: string; role: string };

/** Platform support console API. `@Public()` skips the tenant guards; PlatformAuthGuard authenticates staff. */
@ApiTags('platform-support')
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform/support')
export class PlatformSupportController {
  constructor(
    private readonly console: ConsoleService,
    private readonly tickets: TicketsService,
    private readonly sessions: SessionsService,
    private readonly actions: ActionsService,
    private readonly alerts: AlertService,
  ) {}

  @Get('overview')
  overview() {
    return this.console.overview();
  }

  @Get('tenants/:id')
  tenant(@Param('id') id: string, @CurrentPlatformUser() user: PUser) {
    return this.console.tenantPanel(user.id, id);
  }

  @Get('tenants/:id/logs')
  logs(@Param('id') id: string, @Query() q: LogsQueryDto, @CurrentPlatformUser() user: PUser) {
    return this.console.logs(user.id, id, q);
  }

  // ------------------------------------------------------------------ tickets
  @Get('tickets')
  listTickets(@Query() q: TicketQueryDto) {
    return this.tickets.platformList(q);
  }

  @Get('tickets/:id')
  getTicket(@Param('id') id: string) {
    return this.tickets.platformGet(id);
  }

  @Post('tickets/:id/notes')
  note(@Param('id') id: string, @Body() dto: NoteDto, @CurrentPlatformUser() user: PUser) {
    return this.tickets.platformNote(user.id, id, dto.body);
  }

  @Post('tickets/:id/assign')
  @HttpCode(200)
  assign(@Param('id') id: string, @Body() dto: AssignDto, @CurrentPlatformUser() user: PUser) {
    return this.tickets.assign(user.id, id, dto.assignedToId ?? null);
  }

  @Post('tickets/:id/priority')
  @HttpCode(200)
  priority(@Param('id') id: string, @Body() dto: PriorityDto, @CurrentPlatformUser() user: PUser) {
    return this.tickets.setPriority(user.id, id, dto.priority);
  }

  @Post('tickets/:id/status')
  @HttpCode(200)
  status(@Param('id') id: string, @Body() dto: StatusDto, @CurrentPlatformUser() user: PUser) {
    return this.tickets.setStatus(user.id, id, dto.status);
  }

  @Post('tickets/:id/close')
  @HttpCode(200)
  close(@Param('id') id: string, @Body() dto: CloseTicketDto, @CurrentPlatformUser() user: PUser) {
    return this.tickets.close(user.id, id, dto);
  }

  // ----------------------------------------------------------------- sessions
  @Post('sessions')
  request(@Body() dto: RequestSessionDto, @CurrentPlatformUser() user: PUser) {
    return this.sessions.request(user.id, dto);
  }

  @Get('sessions')
  listSessions(@Query('tenantId') tenantId?: string, @Query('status') status?: string) {
    return this.sessions.platformList({ tenantId, status });
  }

  @Get('sessions/:id')
  getSession(@Param('id') id: string) {
    return this.sessions.platformGet(id);
  }

  @Post('sessions/:id/actions')
  perform(@Param('id') id: string, @Body() dto: SessionActionDto, @CurrentPlatformUser() user: PUser) {
    return this.actions.perform(user.id, id, dto);
  }

  @Post('sessions/:id/view-as')
  @HttpCode(200)
  viewAs(@Param('id') id: string, @CurrentPlatformUser() user: PUser) {
    return this.actions.viewAs(user.id, id);
  }

  @Post('sessions/:id/end')
  @HttpCode(200)
  end(@Param('id') id: string, @CurrentPlatformUser() user: PUser) {
    return this.sessions.platformEnd(user.id, id);
  }

  // ------------------------------------------------------------------- alerts
  @Get('alerts')
  async listAlerts(@Query('open') open?: string) {
    return { data: await this.alerts.list(open === 'true') };
  }

  @Post('alerts/:id/ack')
  @HttpCode(200)
  ack(@Param('id') id: string) {
    return this.alerts.acknowledge(id);
  }
}
