import { Module } from '@nestjs/common';
import { ReportsService } from './reports.service';
import { ReportsController } from './reports.controller';
import { ReportsRepository } from './reports.repository';
import { ChannelReportService } from './channel-report.service';
import { OverviewService } from './overview.service';
import { GstService } from './gst.service';

@Module({
  controllers: [ReportsController],
  providers: [ReportsService, ReportsRepository, ChannelReportService, OverviewService, GstService],
})
export class ReportsModule {}
