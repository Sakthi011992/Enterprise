import { Body, Controller, Get, HttpCode, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { CashService } from './cash.service';
import { CashMovementQueryDto, CreateCashMovementDto } from './dto/cash.dto';

/** Drawer paid-in / paid-out. LIMITED (cashier) is narrowed inside the service (counter accounts, today). */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting/cash-movements')
export class CashController {
  constructor(private readonly cash: CashService) {}

  @Can('accounting.expenses', 'LIMITED')
  @Post()
  @HttpCode(201)
  @ApiOperation({ summary: 'Cash in or out of the drawer outside sales (needs a reason)' })
  create(@Body() dto: CreateCashMovementDto, @CurrentUser() auth: AuthUser) {
    return this.cash.create(dto, auth);
  }

  @Can('accounting.expenses', 'VIEW')
  @Get()
  list(@Query() q: CashMovementQueryDto, @CurrentUser() auth: AuthUser) {
    return this.cash.list(q, auth);
  }
}
