import { Module } from '@nestjs/common';
import { AccountingModule } from '../../accounting/accounting.module';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { HrConfigModule } from '../../hr-config/hr-config.module';
import { HrAttendanceModule } from '../attendance/hr-attendance.module';
import { TipsController } from './tips.controller';
import { TipsRepository } from './tips.repository';
import { TipsService } from './tips.service';

/** Phase 8 H-C: weekly tips pool and the TIP_PAYOUT journal. */
@Module({
  imports: [AccountingModule, ApprovalsModule, HrConfigModule, HrAttendanceModule],
  controllers: [TipsController],
  providers: [TipsService, TipsRepository],
  exports: [TipsService, TipsRepository],
})
export class HrTipsModule {}
