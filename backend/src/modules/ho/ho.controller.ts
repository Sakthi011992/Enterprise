import { Body, Controller, Get, Param, ParseUUIDPipe, Post, Query, Res } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Response } from 'express';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CompanyScope } from '../../common/guards/franchise-scope.guard';
import { DecideApprovalDto } from '../approvals/dto/approval.dto';
import { HoDateQuery, HoOutletsQuery, HoPeriodQuery, HoTopProductsQuery } from './dto/ho.dto';
import { HoService } from './ho.service';

/** Head office: consolidated views across the outlets the caller can see (PLAN 2.6). Never for a franchise session. */
@ApiTags('ho')
@ApiBearerAuth()
@CompanyScope()
@Can('ho.view', 'VIEW')
@Controller('ho')
export class HoController {
  constructor(private readonly ho: HoService) {}

  @Get('outlets')
  @ApiOperation({ summary: 'Outlets with live status (also the outlet picker lines)' })
  outlets(@Query() q: HoOutletsQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.outlets(auth, q.outletIds);
  }

  @Get('summary')
  @ApiOperation({ summary: 'Totals and per-outlet metrics with the change vs the previous period' })
  summary(@Query() q: HoPeriodQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.summary(auth, q);
  }

  @Get('sales-by-hour')
  @ApiOperation({ summary: 'Net sales per outlet-local hour, one series per outlet' })
  salesByHour(@Query() q: HoDateQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.salesByHour(auth, q);
  }

  @Get('top-products')
  @ApiOperation({ summary: 'Top products across outlets with the per-outlet split' })
  topProducts(@Query() q: HoTopProductsQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.topProducts(auth, q);
  }

  @Get('day-close')
  @ApiOperation({ summary: 'Day-close status per outlet' })
  dayClose(@Query() q: HoDateQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.dayClose(auth, q);
  }

  @Get('alerts')
  @ApiOperation({ summary: 'Stock below par, offline devices, pending approvals and indents, days not locked' })
  alerts(@Query() q: HoOutletsQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.alerts(auth, q.outletIds);
  }

  @Get('approvals')
  @ApiOperation({ summary: 'Pending approvals of every outlet in scope' })
  approvals(@Query() q: HoOutletsQuery, @CurrentUser() auth: AuthUser) {
    return this.ho.approvalsInbox(auth, q.outletIds);
  }

  @Post('approvals/:id/decide')
  @Can('ho.view', 'EDIT')
  @ApiOperation({ summary: 'Approve or decline an approval of any outlet in scope (same body and result as /approvals/:id/decide)' })
  decide(@Param('id', ParseUUIDPipe) id: string, @Body() dto: DecideApprovalDto, @CurrentUser() auth: AuthUser) {
    return this.ho.decide(auth, id, dto);
  }

  @Get('export')
  @ApiOperation({ summary: 'Excel workbook: Summary, Outlets, Top products, Day close (attachment)' })
  async export(@Query() q: HoPeriodQuery, @CurrentUser() auth: AuthUser, @Res() res: Response) {
    const file = await this.ho.export(auth, q);
    res.setHeader('Content-Type', file.contentType);
    res.setHeader('Content-Disposition', `attachment; filename="${file.filename}"`);
    res.send(file.body);
  }
}
