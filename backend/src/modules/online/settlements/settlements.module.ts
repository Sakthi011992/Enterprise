import { Module } from '@nestjs/common';
import { AccountingModule } from '../../accounting/accounting.module';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { SettlementsController } from './settlements.controller';
import { SettlementsRepository } from './settlements.repository';
import { SettlementsService } from './settlements.service';

/** Phase 10 N-D: aggregator settlements. Posts through LedgerService; DocumentNumberRepository comes from a global module. */
@Module({
  imports: [AccountingModule, ApprovalsModule],
  controllers: [SettlementsController],
  providers: [SettlementsService, SettlementsRepository],
})
export class SettlementsModule {}
