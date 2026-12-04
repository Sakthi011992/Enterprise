import { Body, Controller, Get, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { UpdateHrConfigDto } from './dto/hr-config.dto';
import { HrConfigService } from './hr-config.service';

/** Literal path `hr/config`; this module registers before HrModule so no `/hr/:id` route can shadow it. */
@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr/config')
export class HrConfigController {
  constructor(private readonly config: HrConfigService) {}

  @Get()
  @Can('hr.roster', 'VIEW')
  get(@CurrentUser() auth: AuthUser) {
    return this.config.get(auth.outletId);
  }

  @Put()
  @Can('hr.roster', 'EDIT')
  update(@Body() dto: UpdateHrConfigDto, @CurrentUser() auth: AuthUser) {
    return this.config.update(dto, auth);
  }
}
