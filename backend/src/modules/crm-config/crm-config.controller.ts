import { Body, Controller, Get, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CrmConfigService } from './crm-config.service';
import { UpdateCrmConfigDto } from './dto/crm-config.dto';

/**
 * Literal sub-path `config` under `crm`. The CRM module's controller must not register a
 * `GET /crm/:id` that would shadow `GET /crm/config`.
 */
@ApiTags('crm')
@ApiBearerAuth()
@Controller('crm/config')
export class CrmConfigController {
  constructor(private readonly config: CrmConfigService) {}

  @Get()
  @Can('crm.customers', 'VIEW')
  get(@CurrentUser() auth: AuthUser) {
    return this.config.get(auth.tenantId);
  }

  @Put()
  @Can('crm.loyalty', 'EDIT')
  update(@Body() dto: UpdateCrmConfigDto, @CurrentUser() auth: AuthUser) {
    return this.config.update(dto, auth);
  }
}
