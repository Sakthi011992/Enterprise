import { Body, Controller, Get, HttpCode, Param, Post, Query, Req, Res, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Public } from '../../../common/decorators/public.decorator';
import { CurrentPlatformUser, PlatformRoles } from '../auth/platform.decorators';
import { PlatformAuthGuard } from '../auth/platform-auth.guard';
import { PlatformUserCtx } from '../platform.constants';
import { SaasInvoicePdfService } from '../saas-invoice-pdf.service';
import { BillingService } from './billing.service';
import { InvoiceQueryDto, RecordPaymentDto, VoidInvoiceDto } from './dto/billing.dto';

const actorOf = (user: PlatformUserCtx, req: { ip?: string }) => ({ id: user.id, ip: req.ip });

@ApiTags('platform-billing')
@ApiBearerAuth()
@Public()
@UseGuards(PlatformAuthGuard)
@Controller('platform/invoices')
export class BillingController {
  constructor(
    private readonly billing: BillingService,
    private readonly pdf: SaasInvoicePdfService,
  ) {}

  @Get()
  list(@Query() q: InvoiceQueryDto) {
    return this.billing.list(q);
  }

  @Get(':id')
  get(@Param('id') id: string) {
    return this.billing.get(id);
  }

  @Get(':id/pdf')
  async download(@Param('id') id: string, @Res() res: any) {
    const f = await this.pdf.forInvoice(id);
    res.setHeader('Content-Type', f.contentType);
    res.setHeader('Content-Disposition', `attachment; filename="${f.filename}"`);
    res.send(f.buffer);
  }

  @Post(':id/payment')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  pay(@Param('id') id: string, @Body() dto: RecordPaymentDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.billing.recordPayment(id, dto, actorOf(user, req));
  }

  @Post(':id/void')
  @HttpCode(200)
  @PlatformRoles('SUPER_ADMIN')
  voidInvoice(@Param('id') id: string, @Body() dto: VoidInvoiceDto, @CurrentPlatformUser() user: PlatformUserCtx, @Req() req: any) {
    return this.billing.voidInvoice(id, dto.reason, actorOf(user, req));
  }
}
