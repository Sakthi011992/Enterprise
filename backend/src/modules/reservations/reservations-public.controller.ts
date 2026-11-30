import { Body, Controller, Get, HttpCode, Ip, Param, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Public } from '../../common/decorators/public.decorator';
import { PublicAvailabilityQueryDto, PublicBookDto } from './dto/reservations.dto';
import { ReservationsPublicService } from './reservations-public.service';

/** Guest-facing booking API. No login; rate limited per IP and (for bookings) per phone. */
@ApiTags('reservations-public')
@Public()
@Controller('public/reservations')
export class ReservationsPublicController {
  constructor(private readonly pub: ReservationsPublicService) {}

  // `booking/...` routes first, so "booking" is never read as an outlet code.
  @Get('booking/:publicToken')
  status(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    return this.pub.status(publicToken, ip);
  }

  @Post('booking/:publicToken/cancel')
  @HttpCode(200)
  cancel(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    return this.pub.cancel(publicToken, ip);
  }

  @Get(':outletCode')
  info(@Param('outletCode') outletCode: string, @Query() q: PublicAvailabilityQueryDto, @Ip() ip: string) {
    return this.pub.info(outletCode, q, ip);
  }

  @Post(':outletCode')
  @HttpCode(201)
  book(@Param('outletCode') outletCode: string, @Body() dto: PublicBookDto, @Ip() ip: string) {
    return this.pub.book(outletCode, dto, ip);
  }
}
