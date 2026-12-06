import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../approvals/approvals.module';
import { HoController } from './ho.controller';
import { HoRepository } from './ho.repository';
import { HoService } from './ho.service';

/** Phase 9 M-D: head office. OutletScopeService and PermissionsService come from their global modules. */
@Module({
  imports: [ApprovalsModule],
  controllers: [HoController],
  providers: [HoService, HoRepository],
})
export class HoModule {}
