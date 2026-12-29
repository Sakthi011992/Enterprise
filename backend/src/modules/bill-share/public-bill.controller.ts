import { Controller, Get, Header, Ip, Param } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Public } from '../../common/decorators/public.decorator';
import { BillShareService } from './bill-share.service';
import { PublicBillLimiter } from './public-bill.limiter';

/** Guest bill page data (Dec 2026). No login: the 32-character token in the link is the key. */
@ApiTags('bill-share-public')
@Public()
@Controller('public/bills')
export class PublicBillController {
  constructor(
    private readonly bills: BillShareService,
    private readonly limiter: PublicBillLimiter,
  ) {}

  @Get(':publicToken')
  @Header('Cache-Control', 'no-store')
  view(@Param('publicToken') publicToken: string, @Ip() ip: string) {
    this.limiter.consume(ip || 'unknown');
    return this.bills.publicBill(publicToken);
  }
}
