import { Body, Controller, Get, Post, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { PauseQueueDto, UpdateQueueConfigDto } from './dto/queue-config.dto';
import { QueueConfigService } from './queue-config.service';

/**
 * Literal sub-paths `config` and `pause` under `queue`. The queue module's controller must not
 * register a `GET /queue/:id` that would shadow `GET /queue/config` (Nest matches in registration order).
 */
@ApiTags('queue')
@ApiBearerAuth()
@Controller('queue')
export class QueueConfigController {
  constructor(private readonly config: QueueConfigService) {}

  @Get('config')
  @Can('guests.queue', 'VIEW')
  get(@CurrentUser() auth: AuthUser) {
    return this.config.get(auth.outletId);
  }

  @Put('config')
  @Can('admin.settings', 'EDIT')
  update(@Body() dto: UpdateQueueConfigDto, @CurrentUser() auth: AuthUser) {
    return this.config.update(dto, auth);
  }

  @Post('pause')
  @Can('guests.queue', 'EDIT')
  pause(@Body() dto: PauseQueueDto, @CurrentUser() auth: AuthUser) {
    return this.config.setPaused(dto.paused, auth);
  }
}
