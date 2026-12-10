import { Body, Controller, Get, HttpCode, Param, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CreateTicketDto, DecideSessionDto, NoteDto, SessionListQueryDto } from './dto/support.dto';
import { SessionsService } from './sessions.service';
import { TicketsService } from './tickets.service';

/** Tenant side of support: tickets with logs, live session approval and the access log. */
@ApiTags('support')
@ApiBearerAuth()
@Controller('support')
export class SupportController {
  constructor(
    private readonly tickets: TicketsService,
    private readonly sessions: SessionsService,
  ) {}

  @Post('tickets')
  @Can('support.manage', 'VIEW')
  createTicket(@Body() dto: CreateTicketDto, @CurrentUser() auth: AuthUser) {
    return this.tickets.create(auth, dto);
  }

  @Get('tickets')
  @Can('support.manage', 'VIEW')
  listTickets(@CurrentUser() auth: AuthUser) {
    return this.tickets.list(auth);
  }

  @Get('tickets/:id')
  @Can('support.manage', 'VIEW')
  getTicket(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.tickets.get(auth, id);
  }

  @Post('tickets/:id/notes')
  @Can('support.manage', 'VIEW')
  addNote(@Param('id') id: string, @Body() dto: NoteDto, @CurrentUser() auth: AuthUser) {
    return this.tickets.addNote(auth, id, dto.body);
  }

  @Get('sessions')
  @Can('support.manage', 'VIEW')
  listSessions(@Query() q: SessionListQueryDto, @CurrentUser() auth: AuthUser) {
    return this.sessions.list(auth, q.status);
  }

  @Post('sessions/:id/decide')
  @HttpCode(200)
  @Can('support.manage', 'EDIT')
  decide(@Param('id') id: string, @Body() dto: DecideSessionDto, @CurrentUser() auth: AuthUser) {
    return this.sessions.decide(auth, id, dto.approve, dto.minutes);
  }

  @Post('sessions/:id/end')
  @HttpCode(200)
  @Can('support.manage', 'EDIT')
  end(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.sessions.end(auth, id);
  }

  @Get('access-log')
  @Can('support.manage', 'VIEW')
  accessLog(@CurrentUser() auth: AuthUser) {
    return this.sessions.accessLog(auth);
  }
}
