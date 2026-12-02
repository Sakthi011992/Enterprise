import { Module } from '@nestjs/common';
import { AccountingConfigModule } from '../../accounting-config/accounting-config.module';
import { AccountingModule } from '../accounting.module';
import { PayablesController } from './payables.controller';
import { PayablesRepository } from './payables.repository';
import { PayablesService } from './payables.service';

/**
 * Vendor bills (edit, manual), vendor payments and AP ageing (Phase 7 A-C). LedgerService and AccountingHooks
 * come from AccountingModule (LedgerService) and the global AccountingHooksModule (hooks injected `@Optional()`).
 */
@Module({
  imports: [AccountingConfigModule, AccountingModule],
  controllers: [PayablesController],
  providers: [PayablesRepository, PayablesService],
  exports: [PayablesService],
})
export class PayablesModule {}
