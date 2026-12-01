import { Body, Controller, Get, HttpCode, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { UnlockDayDto, ZLockDto, ZPreviewQueryDto } from './dto/z-lock.dto';
import { ZLockService } from './z-lock.service';

/** Phase 7 day close: Z preview, lock and unlock. The X report and the legacy Z stay under `/reports`. */
@ApiTags('day-close')
@ApiBearerAuth()
@Controller('day-close')
export class DayCloseLockController {
  constructor(private readonly zlock: ZLockService) {}

  @Can('reports.view', 'VIEW')
  @Get('z-preview')
  @ApiOperation({ summary: 'Z table for a business date: expected / counted / difference per payment method' })
  preview(@Query() q: ZPreviewQueryDto, @CurrentUser() auth: AuthUser) {
    return this.zlock.preview(auth, q.date);
  }

  @Can('reports.view', 'EDIT')
  @Post('z-lock')
  @HttpCode(200)
  @ApiOperation({ summary: 'Lock the day: denominations, reason, manager PIN, next opening float; posts the ledger and prints Z' })
  lock(@Body() dto: ZLockDto, @CurrentUser() auth: AuthUser) {
    return this.zlock.lock(auth, dto);
  }

  @Can('admin.settings', 'EDIT')
  @Post(':id/unlock')
  @HttpCode(200)
  @ApiOperation({ summary: 'Admin: unlock a locked day (reverses its journals; reason and PIN required)' })
  unlock(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UnlockDayDto, @CurrentUser() auth: AuthUser) {
    return this.zlock.unlock(auth, id, dto);
  }
}
