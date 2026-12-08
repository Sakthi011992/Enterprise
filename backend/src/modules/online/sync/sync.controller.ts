import { Controller, Get, HttpCode, Param, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { ChannelSyncService } from './channel-sync.service';
import { SyncLogQueryDto } from './dto/sync.dto';

@ApiTags('online-sync')
@ApiBearerAuth()
@Controller('online/sync-jobs')
export class SyncController {
  constructor(private readonly sync: ChannelSyncService) {}

  @Can('online.manage', 'EDIT')
  @Get()
  @ApiOperation({ summary: 'Sync log: outbound calls to the delivery platforms and their results' })
  list(@Query() q: SyncLogQueryDto, @CurrentUser() auth: AuthUser) {
    return this.sync.list(auth, q);
  }

  @Can('online.manage', 'EDIT')
  @Post(':id/retry')
  @HttpCode(200)
  retry(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.sync.retry(id, auth);
  }
}
