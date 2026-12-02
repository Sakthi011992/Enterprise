import { Module } from '@nestjs/common';
import { AccountingConfigModule } from '../../accounting-config/accounting-config.module';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { AccountingModule } from '../accounting.module';
import { CustomerHouseAccountController, HouseAccountsController } from './receivables.controller';
import { ReceivablesRepository } from './receivables.repository';
import { ReceivablesService } from './receivables.service';

/**
 * House accounts (Phase 7 A-C). `ReceivablesService` registers itself as the HouseAccountPoster with the global
 * AccountingHooks in `onModuleInit` (Nest providers are not visible across modules); the payments module reaches
 * it only through `AccountingHooks.onHouseCharge`. LedgerService comes from AccountingModule.
 */
@Module({
  imports: [AccountingConfigModule, ApprovalsModule, AccountingModule],
  controllers: [HouseAccountsController, CustomerHouseAccountController],
  providers: [ReceivablesRepository, ReceivablesService],
  exports: [ReceivablesService],
})
export class ReceivablesModule {}
