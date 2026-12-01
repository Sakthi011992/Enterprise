import { Body, Controller, Get, HttpCode, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import {
  AgeingQueryDto,
  BillQueryDto,
  CreateBillDto,
  CreateVendorPaymentDto,
  UpdateBillDto,
  VendorPaymentQueryDto,
} from './dto/payables.dto';
import { PayablesService } from './payables.service';

/** Vendor bills, vendor payments and AP ageing (PLAN 2.6). All literal paths under `accounting/`. */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting')
export class PayablesController {
  constructor(private readonly payables: PayablesService) {}

  @Can('accounting.payables', 'VIEW')
  @Get('bills')
  @ApiOperation({ summary: 'Vendor bills with the ageing of what is listed' })
  list(@Query() q: BillQueryDto, @CurrentUser() auth: AuthUser) {
    return this.payables.list(q, auth);
  }

  @Can('accounting.payables', 'EDIT')
  @Post('bills')
  @ApiOperation({ summary: 'Manual bill without a GRN (services, rent invoices)' })
  create(@Body() dto: CreateBillDto, @CurrentUser() auth: AuthUser) {
    return this.payables.createManual(dto, auth);
  }

  @Can('accounting.payables', 'VIEW')
  @Get('bills/:id')
  detail(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.payables.detail(id, auth);
  }

  @Can('accounting.payables', 'EDIT')
  @Patch('bills/:id')
  @ApiOperation({ summary: 'Edit a bill; changed amounts re-post the journal (reverse + post)' })
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateBillDto, @CurrentUser() auth: AuthUser) {
    return this.payables.update(id, dto, auth);
  }

  @Can('accounting.payables', 'EDIT')
  @Post('vendor-payments')
  @HttpCode(201)
  @ApiOperation({ summary: 'Pay a vendor; allocated to bills (explicit first, then oldest due)' })
  createPayment(@Body() dto: CreateVendorPaymentDto, @CurrentUser() auth: AuthUser) {
    return this.payables.createPayment(dto, auth);
  }

  @Can('accounting.payables', 'VIEW')
  @Get('vendor-payments')
  listPayments(@Query() q: VendorPaymentQueryDto) {
    return this.payables.listPayments(q);
  }

  @Can('accounting.payables', 'VIEW')
  @Get('payables/ageing')
  @ApiOperation({ summary: 'AP ageing per vendor' })
  ageing(@Query() q: AgeingQueryDto, @CurrentUser() auth: AuthUser) {
    return this.payables.ageing(q, auth);
  }
}
