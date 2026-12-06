import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../approvals/approvals.module';
import { MultiOutletConfigController } from './multi-outlet-config.controller';
import { MultiOutletConfigRepository } from './multi-outlet-config.repository';
import { MultiOutletConfigService } from './multi-outlet-config.service';

/** Phase 9 foundations: the tenant's multi-outlet settings. M-C (supply) and M-D (franchise) read them via the service. */
@Module({
  imports: [ApprovalsModule],
  controllers: [MultiOutletConfigController],
  providers: [MultiOutletConfigService, MultiOutletConfigRepository],
  exports: [MultiOutletConfigService],
})
export class MultiOutletModule {}
