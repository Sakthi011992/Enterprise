import { Body, Controller, Get, HttpCode, Param, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { AdjustBalanceDto, BalancesQueryDto, DeclineLeaveDto, ListLeaveQueryDto } from './leave.dto';
import { LeaveService } from './leave.service';

/** `balances` routes are declared before the `:id` actions; no `GET :id` exists. */
@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr/leave')
export class LeaveController {
  constructor(private readonly leave: LeaveService) {}

  @Get()
  @Can('hr.leave', 'VIEW')
  list(@Query() q: ListLeaveQueryDto, @CurrentUser() auth: AuthUser) {
    return this.leave.list(q, auth);
  }

  @Get('balances')
  @Can('hr.leave', 'VIEW')
  balances(@Query() q: BalancesQueryDto, @CurrentUser() auth: AuthUser) {
    return this.leave.balances(q, auth);
  }

  @Patch('balances/:staffId')
  @Can('hr.leave', 'EDIT')
  adjust(@Param('staffId') staffId: string, @Body() dto: AdjustBalanceDto, @CurrentUser() auth: AuthUser) {
    return this.leave.adjust(staffId, dto, auth);
  }

  @Post(':id/approve')
  @HttpCode(200)
  @Can('hr.leave', 'EDIT')
  approve(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.leave.approve(id, auth);
  }

  @Post(':id/decline')
  @HttpCode(200)
  @Can('hr.leave', 'EDIT')
  decline(@Param('id') id: string, @Body() dto: DeclineLeaveDto, @CurrentUser() auth: AuthUser) {
    return this.leave.decline(id, dto, auth);
  }
}
