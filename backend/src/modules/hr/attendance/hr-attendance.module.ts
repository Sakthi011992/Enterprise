import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { AuthModule } from '../../auth/auth.module';
import { HrConfigModule } from '../../hr-config/hr-config.module';
import { NotificationsModule } from '../../notifications/notifications.module';
import { AttendanceJobsService } from './attendance-jobs.service';
import { AttendanceController } from './attendance.controller';
import { AttendanceRepository } from './attendance.repository';
import { AttendanceService } from './attendance.service';

/**
 * Phase 8 H-C: clock in/out, attendance views and manager edits, the absent-alert job. Exports the service and
 * repository so the tips and payroll modules reuse the same worked-time calculation (D-14).
 */
@Module({
  imports: [HrConfigModule, AuthModule, ApprovalsModule, NotificationsModule],
  controllers: [AttendanceController],
  providers: [AttendanceService, AttendanceRepository, AttendanceJobsService],
  exports: [AttendanceService, AttendanceRepository],
})
export class HrAttendanceModule {}
