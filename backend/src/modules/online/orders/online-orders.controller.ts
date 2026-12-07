import { Body, Controller, Get, HttpCode, Param, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import {
  AcceptOnlineOrderDto,
  CancelOnlineOrderDto,
  CompleteOnlineOrderDto,
  DispatchOnlineOrderDto,
  ListOnlineOrdersQueryDto,
  MapLineDto,
  RejectOnlineOrderDto,
} from './dto/online-orders.dto';
import { OnlineOrdersService } from './online-orders.service';

/** Online order board API (PLAN 2.5). `alerts` is declared before `:id` so it is never read as an id. */
@ApiTags('online')
@ApiBearerAuth()
@Controller('online/orders')
export class OnlineOrdersController {
  constructor(private readonly orders: OnlineOrdersService) {}

  @Can('online.orders', 'VIEW')
  @Get()
  @ApiOperation({ summary: 'Online orders, live ones first' })
  list(@Query() q: ListOnlineOrdersQueryDto, @CurrentUser() auth: AuthUser) {
    return this.orders.list(q, auth);
  }

  @Can('online.orders', 'VIEW')
  @Get('alerts')
  @ApiOperation({ summary: 'New-order counters for the POS-wide alert banner' })
  alerts(@CurrentUser() auth: AuthUser) {
    return this.orders.alerts(auth);
  }

  @Can('online.orders', 'VIEW')
  @Get(':id')
  detail(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.orders.detail(id, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/map-line')
  @HttpCode(200)
  mapLine(@Param('id') id: string, @Body() dto: MapLineDto, @CurrentUser() auth: AuthUser) {
    return this.orders.mapLine(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/accept')
  @HttpCode(200)
  accept(@Param('id') id: string, @Body() dto: AcceptOnlineOrderDto, @CurrentUser() auth: AuthUser) {
    return this.orders.accept(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/reject')
  @HttpCode(200)
  reject(@Param('id') id: string, @Body() dto: RejectOnlineOrderDto, @CurrentUser() auth: AuthUser) {
    return this.orders.reject(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/ready')
  @HttpCode(200)
  ready(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.orders.ready(id, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/dispatch')
  @HttpCode(200)
  dispatch(@Param('id') id: string, @Body() dto: DispatchOnlineOrderDto, @CurrentUser() auth: AuthUser) {
    return this.orders.dispatch(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/complete')
  @HttpCode(200)
  complete(@Param('id') id: string, @Body() dto: CompleteOnlineOrderDto, @CurrentUser() auth: AuthUser) {
    return this.orders.complete(id, dto, auth);
  }

  @Can('online.orders', 'EDIT')
  @Post(':id/cancel')
  @HttpCode(200)
  cancel(@Param('id') id: string, @Body() dto: CancelOnlineOrderDto, @CurrentUser() auth: AuthUser) {
    return this.orders.cancel(id, dto, auth);
  }
}
