import { Module } from '@nestjs/common';
import { ReportsService } from './reports.service';
import { ReportsController } from './reports.controller';
import { ReportsRepository } from './reports.repository';
import { ChannelReportService } from './channel-report.service';

@Module({
  controllers: [ReportsController],
  providers: [ReportsService, ReportsRepository, ChannelReportService],
})
export class ReportsModule {}
