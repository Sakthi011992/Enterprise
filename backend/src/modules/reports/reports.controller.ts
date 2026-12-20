import { Controller, Get, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { ChannelReportService } from './channel-report.service';
import { ChannelReportQuery } from './dto/channel-report.dto';
import { ReportsService } from './reports.service';
import { OverviewService } from './overview.service';
import { GstService } from './gst.service';
import { Roles } from '../../common/decorators/roles.decorator';
import { Can } from '../../common/decorators/can.decorator';

@ApiTags('reports')
@ApiBearerAuth()
@Roles('ADMIN')
@Can('reports.view', 'LIMITED')
@Controller('reports')
export class ReportsController {
  constructor(
    private readonly reports: ReportsService,
    private readonly channelReport: ChannelReportService, // Phase 10 N-D
    private readonly overview: OverviewService, // Dec 2026 dashboard redesign
    private readonly gst: GstService, // Dec 2026 accounting redesign
  ) {}

  @Get('dashboard')
  @ApiOperation({ summary: 'Today + monthly revenue and tax' })
  dashboard() {
    return this.reports.dashboard();
  }

  @Get('overview')
  @ApiOperation({ summary: 'Dashboard: KPIs vs the comparison window, sales by hour or day, top items, payment mix and right now (this outlet)' })
  overviewFor(@Query('period') period: string | undefined, @CurrentUser() auth: AuthUser) {
    return this.overview.get(auth, period ?? 'today');
  }

  @Get('gst-summary')
  @Can('accounting.ledger', 'VIEW')
  @ApiOperation({ summary: 'Output GST by tax class for a month (?month=2026-11) at this outlet; liquor VAT kept apart' })
  gstSummary(@Query('month') month: string | undefined, @CurrentUser() auth: AuthUser) {
    return this.gst.summary(auth, month);
  }

  @Get('top-products')
  @ApiOperation({ summary: 'Top selling products' })
  topProducts(@Query('limit') limit?: string) {
    return this.reports.topProducts(limit ? Number(limit) : 10);
  }

  @Get('recent-orders')
  @ApiOperation({ summary: 'Recent orders' })
  recentOrders(@Query('limit') limit?: string) {
    return this.reports.recentOrders(limit ? Number(limit) : 10);
  }

  @Get('channels')
  @ApiOperation({ summary: 'Orders, net sales, cancellations, commission and realisation per sales channel' })
  channels(@Query() q: ChannelReportQuery, @CurrentUser() auth: AuthUser) {
    return this.channelReport.get(auth, q.from, q.to);
  }
}
