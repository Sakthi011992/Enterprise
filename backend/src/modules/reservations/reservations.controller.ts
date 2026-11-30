import { Body, Controller, Get, HttpCode, Param, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import {
  AvailabilityQueryDto,
  CancelReservationDto,
  CreateReservationDto,
  DepositDto,
  ListReservationsQueryDto,
  NoShowReservationDto,
  SeatReservationDto,
  UpdateReservationDto,
} from './dto/reservations.dto';
import { ReservationsService } from './reservations.service';

/**
 * Host API. There is deliberately no `GET /reservations/:id` (PLAN 2.5): it would shadow `availability` and
 * ReservationConfigController's `config` (which is registered first, since its module comes first).
 */
@ApiTags('reservations')
@ApiBearerAuth()
@Controller('reservations')
export class ReservationsController {
  constructor(private readonly reservations: ReservationsService) {}

  @Can('reservations', 'VIEW')
  @Get()
  @ApiOperation({ summary: 'Bookings of a business day or range' })
  list(@Query() q: ListReservationsQueryDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.list(q, auth);
  }

  @Can('reservations', 'VIEW')
  @Get('availability')
  @ApiOperation({ summary: 'Slots with a table that fits, and the suggested table' })
  availability(@Query() q: AvailabilityQueryDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.availability(q, auth);
  }

  @Can('reservations', 'EDIT')
  @Post()
  @ApiOperation({ summary: 'Create a booking' })
  create(@Body() dto: CreateReservationDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.create(dto, auth);
  }

  @Can('reservations', 'EDIT')
  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: UpdateReservationDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.update(id, dto, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/confirm')
  @HttpCode(200)
  confirm(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.reservations.confirm(id, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/seat')
  @HttpCode(200)
  seat(@Param('id') id: string, @Body() dto: SeatReservationDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.seat(id, dto, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/complete')
  @HttpCode(200)
  complete(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.reservations.complete(id, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/cancel')
  @HttpCode(200)
  cancel(@Param('id') id: string, @Body() dto: CancelReservationDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.cancel(id, dto, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/no-show')
  @HttpCode(200)
  noShow(@Param('id') id: string, @Body() dto: NoShowReservationDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.noShow(id, dto, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/deposit')
  @HttpCode(200)
  deposit(@Param('id') id: string, @Body() dto: DepositDto, @CurrentUser() auth: AuthUser) {
    return this.reservations.recordDeposit(id, dto, auth);
  }

  @Can('reservations', 'EDIT')
  @Post(':id/remind')
  @HttpCode(200)
  remind(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.reservations.remind(id, auth);
  }
}

/** `GET /orders/:id/reservation-deposit` (lives here, not in the orders module). */
@ApiTags('reservations')
@ApiBearerAuth()
@Controller('orders')
export class OrderReservationDepositController {
  constructor(private readonly reservations: ReservationsService) {}

  @Can('sales.payments.take', 'VIEW')
  @Get(':id/reservation-deposit')
  @ApiOperation({ summary: 'Deposit of the reservation seated on this order’s table' })
  depositFor(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.reservations.depositForOrder(id, auth);
  }
}
