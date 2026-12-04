import { Body, Controller, Delete, Get, HttpCode, Param, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { CopyWeekDto, CoverQueryDto, CreateShiftDto, PublishDto, RosterQueryDto, UpdateShiftDto } from './roster.dto';
import { RosterService } from './roster.service';

/** Roster API. There is deliberately no `GET /hr/:id` (it would shadow `/hr/config` and `/hr/me`). */
@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr')
export class RosterController {
  constructor(private readonly roster: RosterService) {}

  @Get('roster')
  @Can('hr.roster', 'VIEW')
  @ApiOperation({ summary: 'The week: staff rows, shifts, hours, forecast and labour cost %' })
  week(@Query() q: RosterQueryDto, @CurrentUser() auth: AuthUser) {
    return this.roster.roster(q, auth);
  }

  @Post('roster/copy-week')
  @HttpCode(200)
  @Can('hr.roster', 'EDIT')
  copyWeek(@Body() dto: CopyWeekDto, @CurrentUser() auth: AuthUser) {
    return this.roster.copyWeek(dto, auth);
  }

  @Post('roster/publish')
  @HttpCode(200)
  @Can('hr.roster', 'EDIT')
  publish(@Body() dto: PublishDto, @CurrentUser() auth: AuthUser) {
    return this.roster.publish(dto, auth);
  }

  @Post('shifts')
  @Can('hr.roster', 'EDIT')
  create(@Body() dto: CreateShiftDto, @CurrentUser() auth: AuthUser) {
    return this.roster.createShift(dto, auth);
  }

  @Patch('shifts/:id')
  @Can('hr.roster', 'EDIT')
  update(@Param('id') id: string, @Body() dto: UpdateShiftDto, @CurrentUser() auth: AuthUser) {
    return this.roster.updateShift(id, dto, auth);
  }

  @Delete('shifts/:id')
  @Can('hr.roster', 'EDIT')
  cancel(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.roster.cancelShift(id, auth);
  }

  @Get('cover')
  @Can('hr.roster', 'VIEW')
  cover(@Query() q: CoverQueryDto, @CurrentUser() auth: AuthUser) {
    return this.roster.cover(q.shiftId, auth);
  }
}
