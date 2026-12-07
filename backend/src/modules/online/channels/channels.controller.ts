import { Body, Controller, Get, HttpCode, Param, Patch, Post, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { CompanyScope } from '../../../common/guards/franchise-scope.guard';
import { ChannelsService } from './channels.service';
import { CredentialsService } from './credentials.service';
import { CreateChannelDto, PauseChannelDto, PutCredentialsDto, UpdateChannelDto } from './dto/channels.dto';

@ApiTags('online-channels')
@ApiBearerAuth()
@Controller('online/channels')
export class ChannelsController {
  constructor(private readonly channels: ChannelsService) {}

  @Can('online.manage', 'EDIT')
  @Get()
  @ApiOperation({ summary: 'Online channels of the current outlet (credentials are never included)' })
  list(@CurrentUser() auth: AuthUser) {
    return this.channels.list(auth);
  }

  @Can('online.orders', 'VIEW')
  @Get('status')
  @ApiOperation({ summary: 'Channel on/off/paused state for the POS board' })
  status(@CurrentUser() auth: AuthUser) {
    return this.channels.status(auth);
  }

  @Can('online.manage', 'EDIT')
  @Post()
  create(@Body() dto: CreateChannelDto, @CurrentUser() auth: AuthUser) {
    return this.channels.create(dto, auth);
  }

  @Can('online.manage', 'EDIT')
  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: UpdateChannelDto, @CurrentUser() auth: AuthUser) {
    return this.channels.update(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/pause')
  @HttpCode(200)
  @ApiOperation({ summary: 'Pause the store for N minutes (a store-off job goes to the platform)' })
  pause(@Param('id') id: string, @Body() dto: PauseChannelDto, @CurrentUser() auth: AuthUser) {
    return this.channels.pause(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/resume')
  @HttpCode(200)
  resume(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.channels.resume(id, auth);
  }
}

@ApiTags('online-channels')
@ApiBearerAuth()
@Controller('online/credentials')
export class CredentialsController {
  constructor(private readonly credentials: CredentialsService) {}

  @Can('online.manage', 'EDIT')
  @CompanyScope()
  @Get(':provider')
  get(@Param('provider') provider: string, @CurrentUser() auth: AuthUser) {
    return this.credentials.get(provider, auth);
  }

  @Can('online.manage', 'EDIT')
  @CompanyScope()
  @Put(':provider')
  put(@Param('provider') provider: string, @Body() dto: PutCredentialsDto, @CurrentUser() auth: AuthUser) {
    return this.credentials.put(provider, dto, auth);
  }

  @Can('online.manage', 'EDIT')
  @CompanyScope()
  @Post(':provider/rotate-webhook')
  @HttpCode(200)
  rotate(@Param('provider') provider: string, @CurrentUser() auth: AuthUser) {
    return this.credentials.rotateWebhook(provider, auth);
  }
}
