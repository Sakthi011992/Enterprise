import { Body, Controller, Get, HttpCode, Param, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { ApproveSwapDto, ListSwapsQueryDto } from './swaps.dto';
import { SwapsService } from './swaps.service';

@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr/swaps')
export class SwapsController {
  constructor(private readonly swaps: SwapsService) {}

  @Get()
  @Can('hr.roster', 'VIEW')
  list(@Query() q: ListSwapsQueryDto, @CurrentUser() auth: AuthUser) {
    return this.swaps.list(q, auth);
  }

  @Post(':id/approve')
  @HttpCode(200)
  @Can('hr.roster', 'EDIT')
  approve(@Param('id') id: string, @Body() dto: ApproveSwapDto, @CurrentUser() auth: AuthUser) {
    return this.swaps.approve(id, dto, auth);
  }

  @Post(':id/decline')
  @HttpCode(200)
  @Can('hr.roster', 'EDIT')
  decline(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.swaps.decline(id, auth);
  }
}
