import { Global, Module } from '@nestjs/common';
import { AccountingConfigModule } from '../../accounting-config/accounting-config.module';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { HouseAccountPoster } from '../accounting-hooks';
import { CustomerHouseAccountController, HouseAccountsController } from './receivables.controller';
import { ReceivablesRepository } from './receivables.repository';
import { ReceivablesService } from './receivables.service';

/**
 * House accounts (Phase 7 A-C). Global because it provides A-B's `HouseAccountPoster` token (A-B's
 * `AccountingHooks.onHouseCharge` injects it `@Optional()`); the payments module reaches it only through
 * AccountingHooks. LedgerService / AccountingHooks come from A-B's global accounting module.
 */
@Global()
@Module({
  imports: [AccountingConfigModule, ApprovalsModule],
  controllers: [HouseAccountsController, CustomerHouseAccountController],
  providers: [ReceivablesRepository, ReceivablesService, { provide: HouseAccountPoster, useExisting: ReceivablesService }],
  exports: [ReceivablesService, HouseAccountPoster],
})
export class ReceivablesModule {}
