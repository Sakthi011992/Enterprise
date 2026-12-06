import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../approvals/approvals.module';
import { MenuOutletsController } from './menu-outlets.controller';
import { MenuOutletsRepository } from './menu-outlets.repository';
import { MenuOutletsService } from './menu-outlets.service';

@Module({
  imports: [ApprovalsModule], // AuditTrailService
  controllers: [MenuOutletsController],
  providers: [MenuOutletsService, MenuOutletsRepository],
  exports: [MenuOutletsService],
})
export class MenuOutletsModule {}
