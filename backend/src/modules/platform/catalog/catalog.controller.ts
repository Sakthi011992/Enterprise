import { Body, Controller, Get, HttpCode, Param, Post, Put, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Public } from '../../../common/decorators/public.decorator';
import { CurrentPlatformUser, PlatformRoles } from '../auth/platform.decorators';
import { PlatformAuthGuard } from '../auth/platform-auth.guard';
import { PlatformUserCtx } from '../platform.constants';
import { CatalogService } from './catalog.service';
import { CreateCouponDto, PutAddonDto, PutPlanDraftDto } from './dto/catalog.dto';

const actorOf = (user: PlatformUserCtx, req: { ip?: string }) => ({ id: user.id, ip: req.ip });

@ApiTags('platform-catalog')
@ApiBearerAuth()
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform')
export class CatalogController {
  constructor(private readonly catalog: CatalogService) {}

  @Get('catalog')
  get() {
    return this.catalog.catalog();
  }

  @Put('plans/:key/draft')
  @PlatformRoles('SUPER_ADMIN')
  putDraft(@Param('key') key: string, @Body() dto: PutPlanDraftDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.catalog.putDraft(key, dto, actorOf(user, req));
  }

  @Post('plans/:key/publish')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  publish(@Param('key') key: string, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.catalog.publish(key, actorOf(user, req));
  }

  @Get('plans/:key/versions')
  versions(@Param('key') key: string) {
    return this.catalog.versions(key);
  }

  @Put('addons/:key')
  @PlatformRoles('SUPER_ADMIN')
  putAddon(@Param('key') key: string, @Body() dto: PutAddonDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.catalog.putAddon(key, dto, actorOf(user, req));
  }

  @Get('coupons')
  coupons() {
    return this.catalog.coupons();
  }

  @Post('coupons')
  @PlatformRoles('SUPER_ADMIN')
  createCoupon(@Body() dto: CreateCouponDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.catalog.createCoupon(dto, actorOf(user, req));
  }
}
