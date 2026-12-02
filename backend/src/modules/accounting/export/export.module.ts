import { Module } from '@nestjs/common';
import { AccountingConfigModule } from '../../accounting-config/accounting-config.module';
import { ExportController } from './export.controller';
import { ExportRepository } from './export.repository';
import { ExportService } from './export.service';

@Module({
  imports: [AccountingConfigModule],
  controllers: [ExportController],
  providers: [ExportService, ExportRepository],
  exports: [ExportService],
})
export class ExportModule {}
