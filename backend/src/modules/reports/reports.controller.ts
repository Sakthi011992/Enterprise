import { Controller, Get, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { ChannelReportService } from './channel-report.service';
import { ChannelReportQuery } from './dto/channel-report.dto';
import { ReportsService } from './reports.service';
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
  ) {}

  @Get('dashboard')
  @ApiOperation({ summary: 'Today + monthly revenue and tax' })
  dashboard() {
    return this.reports.dashboard();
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
