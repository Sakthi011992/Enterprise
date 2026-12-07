import { Body, Controller, Get, Headers, HttpCode, Ip, Param, Post } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Public } from '../../../common/decorators/public.decorator';
import { OtpStartDto, OtpVerifyDto, PlaceOrderDto, QuoteDto } from './dto/online-public.dto';
import { OnlinePublicService } from './online-public.service';

/** Own online ordering, public (PLAN 2.7). No login; rate limited per IP and phone. */
@ApiTags('online-public')
@Public()
@Controller('public/order')
export class OnlinePublicController {
  constructor(private readonly pub: OnlinePublicService) {}

  // `s/...` routes first, so "s" is never read as an outlet code.
  @Get('s/:publicToken')
  track(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    return this.pub.track(publicToken, ip);
  }

  @Post('s/:publicToken/cancel')
  @HttpCode(200)
  cancel(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    return this.pub.cancel(publicToken, ip);
  }

  @Get(':outletCode')
  menu(@Param('outletCode') outletCode: string, @Ip() ip: string) {
    return this.pub.menu(outletCode, ip);
  }

  @Post(':outletCode/quote')
  @HttpCode(200)
  quote(@Param('outletCode') outletCode: string, @Body() dto: QuoteDto, @Ip() ip: string) {
    return this.pub.quote(outletCode, dto, ip);
  }

  @Post(':outletCode/otp/start')
  @HttpCode(200)
  otpStart(@Param('outletCode') outletCode: string, @Body() dto: OtpStartDto, @Ip() ip: string) {
    return this.pub.otpStart(outletCode, dto, ip);
  }

  @Post(':outletCode/otp/verify')
  @HttpCode(200)
  otpVerify(@Param('outletCode') outletCode: string, @Body() dto: OtpVerifyDto, @Ip() ip: string) {
    return this.pub.otpVerify(outletCode, dto, ip);
  }

  @Post(':outletCode')
  @HttpCode(201)
  place(
    @Param('outletCode') outletCode: string,
    @Body() dto: PlaceOrderDto,
    @Headers('authorization') authorization: string | undefined,
    @Ip() ip: string,
  ) {
    return this.pub.place(outletCode, dto, authorization, ip);
  }
}
