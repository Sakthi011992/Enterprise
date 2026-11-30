import { Body, Controller, Get, HttpCode, Ip, Param, Post } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Public } from '../../common/decorators/public.decorator';
import { PublicJoinDto } from './dto/queue.dto';
import { QueuePublicService } from './queue-public.service';

/** Guest-facing queue API. No login; rate limited per IP and (for joins) per phone. */
@ApiTags('queue-public')
@Public()
@Controller('public/queue')
export class QueuePublicController {
  constructor(private readonly pub: QueuePublicService) {}

  // `entry/...` routes first, so "entry" is never read as an outlet code.
  @Get('entry/:publicToken')
  status(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    return this.pub.status(publicToken, ip);
  }

  @Post('entry/:publicToken/cancel')
  @HttpCode(200)
  cancel(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    return this.pub.cancel(publicToken, ip);
  }

  @Get(':outletCode')
  info(@Param('outletCode') outletCode: string, @Ip() ip: string) {
    return this.pub.info(outletCode, ip);
  }

  @Post(':outletCode/join')
  @HttpCode(201)
  join(@Param('outletCode') outletCode: string, @Body() dto: PublicJoinDto, @Ip() ip: string) {
    return this.pub.join(outletCode, dto, ip);
  }
}
