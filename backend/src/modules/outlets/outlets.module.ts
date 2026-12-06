import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../approvals/approvals.module';
import { OutletsController } from './outlets.controller';
import { OutletsService } from './outlets.service';
import { OutletsRepository } from './outlets.repository';

@Module({
  imports: [ApprovalsModule], // AuditTrailService
  controllers: [OutletsController],
  providers: [OutletsService, OutletsRepository],
  exports: [OutletsService],
})
export class OutletsModule {}
