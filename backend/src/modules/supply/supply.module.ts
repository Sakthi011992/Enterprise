import { Module } from '@nestjs/common';
import { AccountingModule } from '../accounting/accounting.module';
import { SupplyPostingService } from '../accounting/supply-posting';
import { SupplyPostingRepository } from '../accounting/supply-posting.repository';
import { ApprovalsModule } from '../approvals/approvals.module';
import { MultiOutletModule } from '../multi-outlet/multi-outlet.module';
import { IndentsController } from './indents.controller';
import { IndentsService } from './indents.service';
import { ProductionController } from './production.controller';
import { ProductionService } from './production.service';
import { SupplyRepository } from './supply.repository';

/**
 * Central kitchen supply chain (Phase 9 M-C): indents, the dispatch board, production recipes and batches, and the
 * supply journals. Depends on the global StockCoreModule, RealtimeModule, PermissionsModule and AccountingHooksModule.
 * `SupplyPostingService` is provided here (it needs LedgerService from AccountingModule) and binds itself into
 * `AccountingHooks.bindSupplyPoster` on init, so no other module imports this one.
 */
@Module({
  imports: [AccountingModule, ApprovalsModule, MultiOutletModule],
  controllers: [IndentsController, ProductionController],
  providers: [SupplyRepository, IndentsService, ProductionService, SupplyPostingRepository, SupplyPostingService],
})
export class SupplyModule {}
