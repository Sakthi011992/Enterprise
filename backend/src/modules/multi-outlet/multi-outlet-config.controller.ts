import { Body, Controller, Get, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CompanyScope } from '../../common/guards/franchise-scope.guard';
import { UpdateMultiOutletConfigDto } from './dto/multi-outlet-config.dto';
import { MultiOutletConfigService } from './multi-outlet-config.service';

@ApiTags('multi-outlet')
@ApiBearerAuth()
@Controller('multi-outlet/config')
export class MultiOutletConfigController {
  constructor(private readonly config: MultiOutletConfigService) {}

  @Get()
  @Can('outlets.manage', 'VIEW')
  get(@CurrentUser() auth: AuthUser) {
    return this.config.get(auth.tenantId);
  }

  @Put()
  @Can('outlets.manage', 'EDIT')
  @CompanyScope()
  update(@Body() dto: UpdateMultiOutletConfigDto, @CurrentUser() auth: AuthUser) {
    return this.config.update(dto, auth);
  }
}
