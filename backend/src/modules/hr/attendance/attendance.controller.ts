import { Body, Controller, Get, Param, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { AddEventDto, AttendanceRangeDto, ClockDto, EditEventDto, MarkLeaveDto } from './attendance.dto';
import { AttendanceService } from './attendance.service';

/** Literal paths only (`/hr/clock`, `/hr/attendance/...`), so no `/hr/:id` route of another module can shadow them. */
@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr')
export class AttendanceController {
  constructor(private readonly attendance: AttendanceService) {}

  // No @Can: any signed-in staff member (self), or a POS session plus a staff PIN.
  @Post('clock')
  @ApiOperation({ summary: 'Clock in / out / break for yourself, or for the owner of the PIN' })
  clock(@Body() dto: ClockDto, @CurrentUser() auth: AuthUser) {
    return this.attendance.clock(auth, dto);
  }

  @Get('attendance/today')
  @Can('hr.attendance', 'VIEW')
  @ApiOperation({ summary: "Today's attendance against the roster" })
  today(@CurrentUser() auth: AuthUser) {
    return this.attendance.today(auth);
  }

  @Get('attendance')
  @Can('hr.attendance', 'VIEW')
  @ApiOperation({ summary: 'Attendance days in a range, with worked time, overtime and flags' })
  range(@Query() q: AttendanceRangeDto, @CurrentUser() auth: AuthUser) {
    return this.attendance.range(auth, q);
  }

  @Post('attendance/events')
  @Can('hr.attendance', 'EDIT')
  @ApiOperation({ summary: 'Manager adds an attendance event (with a reason)' })
  addEvent(@Body() dto: AddEventDto, @CurrentUser() auth: AuthUser) {
    return this.attendance.addEvent(auth, dto);
  }

  @Patch('attendance/events/:id')
  @Can('hr.attendance', 'EDIT')
  @ApiOperation({ summary: 'Manager edits an event: voids the old one and inserts a new one' })
  editEvent(@Param('id') id: string, @Body() dto: EditEventDto, @CurrentUser() auth: AuthUser) {
    return this.attendance.editEvent(auth, id, dto);
  }

  @Post('attendance/mark-leave')
  @Can('hr.attendance', 'EDIT')
  @ApiOperation({ summary: 'Mark a staff member on leave for a day (approved leave, shift cancelled)' })
  markLeave(@Body() dto: MarkLeaveDto, @CurrentUser() auth: AuthUser) {
    return this.attendance.markLeave(auth, dto);
  }
}
