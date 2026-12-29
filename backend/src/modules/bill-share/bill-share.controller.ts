import { Body, Controller, HttpCode, Param, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { BillShareService } from './bill-share.service';
import { SendBillDto } from './dto/bill-share.dto';

/** Staff side of bill sharing (Dec 2026). Same permission as taking the payment. */
@ApiTags('bill-share')
@ApiBearerAuth()
@Controller('orders')
export class BillShareController {
  constructor(private readonly bills: BillShareService) {}

  @Can('sales.payments.take', 'EDIT')
  @Post(':id/bill-link')
  @HttpCode(200)
  @ApiOperation({ summary: 'Guest link of a paid bill, with the last WhatsApp send' })
  link(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.bills.link(id, auth);
  }

  @Can('sales.payments.take', 'EDIT')
  @Post(':id/whatsapp-bill')
  @HttpCode(200)
  @ApiOperation({ summary: 'Send a paid bill to the guest on WhatsApp' })
  send(@Param('id') id: string, @Body() dto: SendBillDto, @CurrentUser() auth: AuthUser) {
    return this.bills.send(id, dto, auth);
  }
}
