import { Module } from '@nestjs/common';
import { AccountingModule } from '../accounting/accounting.module';
import { ApprovalsModule } from '../approvals/approvals.module';
import { MultiOutletModule } from '../multi-outlet/multi-outlet.module';
import { FranchiseController } from './franchise.controller';
import { FranchisePdfService } from './franchise-pdf.service';
import { FranchiseRepository } from './franchise.repository';
import { FranchiseService } from './franchise.service';

/**
 * Phase 9 M-D: franchise statements, receipts and the statement of account. Posts through LedgerService directly
 * (accounting-hooks.ts belongs to M-C). OutletScopeService and DocumentNumberRepository come from global modules.
 */
@Module({
  imports: [AccountingModule, ApprovalsModule, MultiOutletModule],
  controllers: [FranchiseController],
  providers: [FranchiseService, FranchiseRepository, FranchisePdfService],
})
export class FranchiseModule {}
