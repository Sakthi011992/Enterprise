import { Body, Controller, Get, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { UpdateReservationConfigDto } from './dto/reservation-config.dto';
import { ReservationConfigService } from './reservation-config.service';

/**
 * Literal sub-path `config` under `reservations`. The reservations controller must not register a
 * `GET /reservations/:id` that would shadow `GET /reservations/config` (Nest matches in registration
 * order; this module is registered before ReservationsModule).
 */
@ApiTags('reservations')
@ApiBearerAuth()
@Controller('reservations/config')
export class ReservationConfigController {
  constructor(private readonly config: ReservationConfigService) {}

  @Get()
  @Can('reservations', 'VIEW')
  get(@CurrentUser() auth: AuthUser) {
    return this.config.get(auth.outletId);
  }

  @Put()
  @Can('admin.settings', 'EDIT')
  update(@Body() dto: UpdateReservationConfigDto, @CurrentUser() auth: AuthUser) {
    return this.config.update(dto, auth);
  }
}
