import { Body, Controller, Get, HttpCode, Param, ParseUUIDPipe, Post, Put, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { HouseAccountDto, SettlementDto, StatementQueryDto } from './dto/receivables.dto';
import { ReceivablesService } from './receivables.service';

/** House accounts: `GET /accounting/house-accounts`, statements and settlements. */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting/house-accounts')
export class HouseAccountsController {
  constructor(private readonly receivables: ReceivablesService) {}

  @Can('accounting.receivables', 'VIEW')
  @Get()
  @ApiOperation({ summary: 'Customers with a house account: limit, balance, oldest unpaid, ageing' })
  list(@CurrentUser() auth: AuthUser) {
    return this.receivables.list(auth);
  }

  @Can('accounting.receivables', 'VIEW')
  @Get(':customerId/statement')
  statement(@Param('customerId', ParseUUIDPipe) customerId: string, @Query() q: StatementQueryDto, @CurrentUser() auth: AuthUser) {
    return this.receivables.statement(customerId, q, auth);
  }

  @Can('accounting.receivables', 'EDIT')
  @Post(':customerId/settlements')
  @HttpCode(201)
  @ApiOperation({ summary: 'Record a payment against the house account (entry + HOUSE_SETTLEMENT journal)' })
  settle(@Param('customerId', ParseUUIDPipe) customerId: string, @Body() dto: SettlementDto, @CurrentUser() auth: AuthUser) {
    return this.receivables.settle(customerId, dto, auth);
  }
}

/**
 * `PUT /crm/customers/:id/house-account`. It lives here, not in the CRM module, because it is an accounting action
 * (accounting.receivables EDIT). Nest merges it with CrmController's `crm/customers` prefix; the CRM controller has
 * no PUT route, so nothing collides.
 */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('crm/customers')
export class CustomerHouseAccountController {
  constructor(private readonly receivables: ReceivablesService) {}

  @Can('accounting.receivables', 'EDIT')
  @Put(':id/house-account')
  @ApiOperation({ summary: 'Enable or disable a customer\'s house account and set the credit limit' })
  set(@Param('id', ParseUUIDPipe) id: string, @Body() dto: HouseAccountDto, @CurrentUser() auth: AuthUser) {
    return this.receivables.setHouseAccount(id, dto, auth);
  }
}
