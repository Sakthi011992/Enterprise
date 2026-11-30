import { Body, Controller, Get, Headers, HttpCode, Inject, NotFoundException, Optional, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiHeader, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { Public } from '../../common/decorators/public.decorator';
import { apiError } from '../../common/filters/api-error';
import { normalisePhone } from './queue-math';
import {
  CancelQueueEntryDto,
  CreateQueueEntryDto,
  DevInboundDto,
  LinkTabDto,
  QueueListQueryDto,
  SeatQueueEntryDto,
  UpdateQueueEntryDto,
} from './dto/queue.dto';
import { QueueMonitorAccessGuard } from './queue-monitor-access.guard';
import { QueueMonitorService } from './queue-monitor.service';
import { QueueService } from './queue.service';
import { QUEUE_INBOUND, QueueInboundHandler } from './queue.types';

/**
 * Host desk API. Route order matters: the fixed paths (stats, suggestions, monitor, dev/inbound) come before
 * the `:id` routes, and there is no `GET /queue/:id` or `POST /queue/:id`, so they never shadow
 * QueueConfigController's `config` and `pause`.
 */
@ApiTags('queue')
@ApiBearerAuth()
@Controller('queue')
export class QueueController {
  constructor(
    private readonly queue: QueueService,
    private readonly monitor: QueueMonitorService,
    @Optional() @Inject(QUEUE_INBOUND) private readonly inbound?: QueueInboundHandler,
  ) {}

  @Can('guests.queue', 'VIEW')
  @Get()
  @ApiOperation({ summary: "Today's walk-in queue" })
  list(@Query() q: QueueListQueryDto, @CurrentUser() auth: AuthUser) {
    return this.queue.list(q, auth);
  }

  @Can('guests.queue', 'VIEW')
  @Get('stats')
  stats(@CurrentUser() auth: AuthUser) {
    return this.queue.stats(auth);
  }

  @Can('guests.queue', 'VIEW')
  @Get('suggestions')
  @ApiOperation({ summary: 'Best waiting party for each free table' })
  suggestions(@CurrentUser() auth: AuthUser) {
    return this.queue.suggestions(auth);
  }

  @Public()
  @UseGuards(QueueMonitorAccessGuard)
  @Get('monitor')
  @ApiHeader({ name: 'X-Device-Key', required: false, description: 'TV or KIOSK device key; or use a staff JWT' })
  @ApiOperation({ summary: 'Waiting-area TV view' })
  monitorView(@Headers('x-device-key') deviceKey: string | undefined, @CurrentUser() auth: AuthUser | undefined) {
    return this.monitor.view(deviceKey, deviceKey ? undefined : auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post('dev/inbound')
  @HttpCode(200)
  @ApiOperation({ summary: 'Dev only: simulate a WhatsApp reply (WHATSAPP_DRIVER=log, not production)' })
  async devInbound(@Body() dto: DevInboundDto) {
    const driver = process.env.WHATSAPP_DRIVER ?? 'log';
    if (driver !== 'log' || process.env.NODE_ENV === 'production') throw new NotFoundException();
    if (!this.inbound) throw apiError(501, 'NOT_IMPLEMENTED', 'The WhatsApp inbound handler is not available');
    const phone = normalisePhone(dto.phone);
    if (!phone) throw apiError(400, 'PHONE_INVALID', 'Enter a valid mobile number');
    return this.inbound.handle(phone, dto.text);
  }

  @Can('guests.queue', 'EDIT')
  @Post()
  @ApiOperation({ summary: 'Create a token' })
  create(@Body() dto: CreateQueueEntryDto, @CurrentUser() auth: AuthUser) {
    return this.queue.create(dto, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: UpdateQueueEntryDto, @CurrentUser() auth: AuthUser) {
    return this.queue.update(id, dto, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/call')
  @HttpCode(200)
  call(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.queue.call(id, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/hold')
  @HttpCode(200)
  hold(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.queue.hold(id, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/resume')
  @HttpCode(200)
  resume(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.queue.resume(id, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/seat')
  @HttpCode(200)
  seat(@Param('id') id: string, @Body() dto: SeatQueueEntryDto, @CurrentUser() auth: AuthUser) {
    return this.queue.seat(id, dto, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/no-show')
  @HttpCode(200)
  noShow(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.queue.noShow(id, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/cancel')
  @HttpCode(200)
  cancel(@Param('id') id: string, @Body() dto: CancelQueueEntryDto, @CurrentUser() auth: AuthUser) {
    return this.queue.cancel(id, dto, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/link-tab')
  @HttpCode(200)
  linkTab(@Param('id') id: string, @Body() dto: LinkTabDto, @CurrentUser() auth: AuthUser) {
    return this.queue.linkTab(id, dto, auth);
  }

  @Can('guests.queue', 'EDIT')
  @Post(':id/print')
  @HttpCode(200)
  print(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.queue.printToken(id, auth);
  }

  @Can('guests.queue', 'VIEW')
  @Get(':id/messages')
  messages(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.queue.messages(id, auth);
  }
}
