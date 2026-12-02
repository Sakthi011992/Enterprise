import { Module } from '@nestjs/common';
import { AccountingConfigModule } from '../../accounting-config/accounting-config.module';
import { AccountingModule } from '../accounting.module';
import { ExpensesController } from './expenses.controller';
import { ExpensesRepository } from './expenses.repository';
import { ExpensesService } from './expenses.service';

/**
 * Expenses (Phase 7 A-C). LedgerService / AccountingHooks come from A-B's global accounting module; the storage
 * service (UploadsModule) and PermissionsService are global.
 */
@Module({
  imports: [AccountingConfigModule, AccountingModule],
  controllers: [ExpensesController],
  providers: [ExpensesRepository, ExpensesService],
  exports: [ExpensesService],
})
export class ExpensesModule {}
