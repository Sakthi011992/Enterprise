import { Body, Controller, Get, HttpCode, Param, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { OfferSwapDto } from '../swaps/swaps.dto';
import { RequestLeaveDto } from './me.dto';
import { MeService } from './me.service';

/**
 * Self-service for a signed-in staff member (no @Can: the StaffProfile is the gate, 404 NOT_STAFF without one).
 * Literal `hr/me` paths; no `/hr/:id` route exists that could shadow them.
 */
@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr/me')
export class MeController {
  constructor(private readonly me: MeService) {}

  @Get()
  get(@CurrentUser() auth: AuthUser) {
    return this.me.me(auth);
  }

  @Get('colleagues')
  colleagues(@CurrentUser() auth: AuthUser) {
    return this.me.colleagues(auth);
  }

  @Post('leave')
  requestLeave(@Body() dto: RequestLeaveDto, @CurrentUser() auth: AuthUser) {
    return this.me.requestLeave(dto, auth);
  }

  @Post('leave/:id/cancel')
  @HttpCode(200)
  cancelLeave(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.me.cancelLeave(id, auth);
  }

  @Post('swaps')
  offerSwap(@Body() dto: OfferSwapDto, @CurrentUser() auth: AuthUser) {
    return this.me.offerSwap(dto, auth);
  }

  @Post('swaps/:id/accept')
  @HttpCode(200)
  accept(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.me.acceptSwap(id, auth);
  }

  @Post('swaps/:id/decline')
  @HttpCode(200)
  decline(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.me.declineSwap(id, auth);
  }

  @Post('swaps/:id/cancel')
  @HttpCode(200)
  cancel(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.me.cancelSwap(id, auth);
  }
}
