import { Body, Controller, Get, HttpCode, Param, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Public } from '../../../common/decorators/public.decorator';
import { CurrentPlatformUser, PlatformRoles } from '../auth/platform.decorators';
import { PlatformAuthGuard } from '../auth/platform-auth.guard';
import { PlatformUserCtx } from '../platform.constants';
import { KillDto, SetStageDto } from './dto/flags.dto';
import { FlagsService } from './flags.service';

const actorOf = (user: PlatformUserCtx, req: { ip?: string }) => ({ id: user.id, ip: req.ip });

@ApiTags('platform-flags')
@ApiBearerAuth()
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform/flags')
export class FlagsController {
  constructor(private readonly flags: FlagsService) {}

  @Get()
  list() {
    return this.flags.list();
  }

  @Post(':key/stage')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  stage(@Param('key') key: string, @Body() dto: SetStageDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.flags.setStage(key, dto.stage, actorOf(user, req));
  }

  @Post(':key/kill')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  kill(@Param('key') key: string, @Body() dto: KillDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.flags.kill(key, dto.reason, actorOf(user, req));
  }

  @Post(':key/unkill')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  unkill(@Param('key') key: string, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.flags.unkill(key, actorOf(user, req));
  }
}
