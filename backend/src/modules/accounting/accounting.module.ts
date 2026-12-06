import { Module } from '@nestjs/common';
import { AccountingConfigModule } from '../accounting-config/accounting-config.module';
import { AccountingHooksModule } from './accounting-hooks';
import { AccountingRepository } from './accounting.repository';
import { AccountingBookService } from './book.service';
import { ChartService } from './chart.service';
import { JournalsService } from './journals.service';
import { LedgerController } from './ledger.controller';
import { LedgerService } from './ledger.service';
import { AccountingPostingService } from './posting.service';
import { AccountingReportsService } from './reports.service';

/**
 * Ledger core (Phase 7 A-B): LedgerService (post / reverse), the posting rules behind the global AccountingHooks,
 * and the ledger API. Payments, orders and procurement reach it only through `AccountingHooks` (global, bound by
 * AccountingPostingService), so none of them imports this module. A-C / A-D modules import it for `LedgerService`.
 * Register it after AccountingConfigModule in AppModule: `GET /accounting/config` must match first (this controller
 * has no `GET /accounting/:id`).
 */
@Module({
  imports: [AccountingConfigModule, AccountingHooksModule],
  controllers: [LedgerController],
  providers: [AccountingRepository, LedgerService, AccountingPostingService, ChartService, JournalsService, AccountingReportsService, AccountingBookService],
  exports: [LedgerService, AccountingRepository, AccountingPostingService, AccountingBookService],
})
export class AccountingModule {}
