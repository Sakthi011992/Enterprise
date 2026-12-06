import { Body, Controller, Get, Param, Post, Put, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { TipsQueryDto, UpdateTipPoolDto } from './tips.dto';
import { TipsService } from './tips.service';

@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr/tips')
export class TipsController {
  constructor(private readonly tips: TipsService) {}

  @Get()
  @Can('hr.tips', 'VIEW')
  @ApiOperation({ summary: 'The weekly tips and service-charge pool (locked as saved, else computed)' })
  get(@Query() q: TipsQueryDto, @CurrentUser() auth: AuthUser) {
    return this.tips.get(auth, q.weekStart);
  }

  @Put(':weekStart')
  @Can('hr.tips', 'EDIT')
  @ApiOperation({ summary: 'Set the split method and adjustments of a DRAFT pool' })
  update(@Param('weekStart') weekStart: string, @Body() dto: UpdateTipPoolDto, @CurrentUser() auth: AuthUser) {
    return this.tips.update(auth, weekStart, dto);
  }

  @Post(':weekStart/lock')
  @Can('hr.tips', 'EDIT')
  @ApiOperation({ summary: 'Lock the pool and post the TIP_PAYOUT journal' })
  lock(@Param('weekStart') weekStart: string, @CurrentUser() auth: AuthUser) {
    return this.tips.lock(auth, weekStart);
  }
}
