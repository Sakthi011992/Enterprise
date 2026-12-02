import { Global, Module } from '@nestjs/common';
import { AccountingConfigModule } from '../../accounting-config/accounting-config.module';
import { AccountingModule } from '../accounting.module';
import { CashController } from './cash.controller';
import { CashRepository } from './cash.repository';
import { CashService } from './cash.service';
import { ReservationCashHooks } from './reservation-cash-hooks';

/**
 * Drawer paid-in / paid-out. Global because it provides `ReservationCashHooks` (the reservations module injects the
 * abstract class `@Optional()` and never imports this module). LedgerService comes from AccountingModule; AccountingHooks from the global
 * AccountingHooksModule; PermissionsService is global.
 */
@Global()
@Module({
  imports: [AccountingConfigModule, AccountingModule],
  controllers: [CashController],
  providers: [CashRepository, CashService, { provide: ReservationCashHooks, useExisting: CashService }],
  exports: [CashService, ReservationCashHooks],
})
export class CashModule {}
