import { Module } from '@nestjs/common';
import { HrConfigModule } from '../../hr-config/hr-config.module';
import { HrAttendanceModule } from '../attendance/hr-attendance.module';
import { HrTipsModule } from '../tips/hr-tips.module';
import { PayrollController } from './payroll.controller';
import { PayrollRepository } from './payroll.repository';
import { PayrollService } from './payroll.service';

/** Phase 8 H-C: payroll preview, blockers and the xlsx / Tally / Zoho exports. */
@Module({
  imports: [HrConfigModule, HrAttendanceModule, HrTipsModule],
  controllers: [PayrollController],
  providers: [PayrollService, PayrollRepository],
  exports: [PayrollService],
})
export class HrPayrollModule {}
