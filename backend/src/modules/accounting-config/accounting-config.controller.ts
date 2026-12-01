import { Body, Controller, Get, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { AccountingConfigService } from './accounting-config.service';
import { AccountingSetupService } from './accounting-setup.service';
import { UpdateAccountingConfigDto } from './dto/accounting-config.dto';

/**
 * Literal path `accounting/config`. A-B's ledger controller must not register `GET /accounting/:id` that would
 * shadow it; this module is registered before the ledger module.
 */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting/config')
export class AccountingConfigController {
  constructor(
    private readonly config: AccountingConfigService,
    private readonly setup: AccountingSetupService,
  ) {}

  @Get()
  @Can('accounting.view', 'VIEW')
  async get(@CurrentUser() auth: AuthUser) {
    await this.setup.ensureChart(auth.tenantId); // lazy first-access seeding
    return this.config.get(auth.tenantId);
  }

  @Put()
  @Can('accounting.ledger', 'EDIT')
  async update(@Body() dto: UpdateAccountingConfigDto, @CurrentUser() auth: AuthUser) {
    await this.setup.ensureChart(auth.tenantId);
    return this.config.update(dto, auth);
  }
}
