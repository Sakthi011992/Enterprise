import { Body, Controller, Get, HttpCode, Param, Patch, Post, Put, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../../../common/decorators/public.decorator';
import { CurrentPlatformUser, PlatformRoles } from '../auth/platform.decorators';
import { PlatformAuthGuard } from '../auth/platform-auth.guard';
import { PlatformUserCtx } from '../platform.constants';
import {
  CreateTenantDto,
  DecidePlanRequestDto,
  PlanRequestQueryDto,
  PutOverridesDto,
  PutTenantFlagsDto,
  ReasonDto,
  TenantListQueryDto,
  UpdateSubscriptionDto,
} from './dto/tenants.dto';
import { PlanRequestsService } from './plan-requests.service';
import { SubscriptionChangeService } from './subscription-change.service';
import { TenantsService } from './tenants.service';

const actorOf = (user: PlatformUserCtx, req: { ip?: string }) => ({ id: user.id, ip: req.ip });

@ApiTags('platform-tenants')
@ApiBearerAuth()
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform')
export class TenantsController {
  constructor(
    private readonly tenants: TenantsService,
    private readonly changes: SubscriptionChangeService,
    private readonly requests: PlanRequestsService,
  ) {}

  @Get('tenants')
  list(@Query() q: TenantListQueryDto) {
    return this.tenants.list(q);
  }

  @Get('tenants/:id')
  get(@Param('id') id: string) {
    return this.tenants.get(id);
  }

  @Post('tenants')
  @PlatformRoles('SUPER_ADMIN')
  @ApiOperation({ summary: 'New tenant: outlet, personas, admin with a 72 h invite link, subscription, consent, profile' })
  create(@Body() dto: CreateTenantDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.tenants.create(dto, actorOf(user, req));
  }

  @Patch('tenants/:id/subscription')
  @PlatformRoles('SUPER_ADMIN')
  @ApiOperation({ summary: 'Plan, cycle, custom price, add-ons, coupon. Upgrades now with proration, downgrades at renewal' })
  patchSubscription(@Param('id') id: string, @Body() dto: UpdateSubscriptionDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.changes.apply(id, dto, actorOf(user, req));
  }

  @Put('tenants/:id/overrides')
  @PlatformRoles('SUPER_ADMIN')
  putOverrides(@Param('id') id: string, @Body() dto: PutOverridesDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.tenants.putOverrides(id, dto, actorOf(user, req));
  }

  @Put('tenants/:id/flags')
  @PlatformRoles('SUPER_ADMIN')
  putFlags(@Param('id') id: string, @Body() dto: PutTenantFlagsDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.tenants.putFlags(id, dto, actorOf(user, req));
  }

  @Post('tenants/:id/suspend')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  suspend(@Param('id') id: string, @Body() dto: ReasonDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.tenants.suspend(id, dto.reason, actorOf(user, req));
  }

  @Post('tenants/:id/reactivate')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  reactivate(@Param('id') id: string, @Body() dto: ReasonDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.tenants.reactivate(id, dto.reason, actorOf(user, req));
  }

  @Get('plan-requests')
  listRequests(@Query() q: PlanRequestQueryDto) {
    return this.requests.list(q.status);
  }

  @Post('plan-requests/:id/decide')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  decide(@Param('id') id: string, @Body() dto: DecidePlanRequestDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.requests.decide(id, dto, actorOf(user, req));
  }
}
