import { Module } from '@nestjs/common';
import { AccountingConfigModule } from '../accounting-config/accounting-config.module';
import { ApprovalsModule } from '../approvals/approvals.module';
import { AuthModule } from '../auth/auth.module';
import { DayCloseLockController } from './day-close-lock.controller';
import { DayCloseController } from './day-close.controller';
import { DayCloseRepository } from './day-close.repository';
import { DayCloseService } from './day-close.service';
import { ManagerPinService } from './manager-pin.service';
import { ZLockService } from './z-lock.service';

// AccountingHooks and LedgerService (Phase 7 A-B) come from the @Global accounting module, injected @Optional().
@Module({
  imports: [ApprovalsModule, AuthModule, AccountingConfigModule],
  controllers: [DayCloseController, DayCloseLockController],
  providers: [DayCloseService, DayCloseRepository, ZLockService, ManagerPinService],
  exports: [DayCloseService, ZLockService],
})
export class DayCloseModule {}
