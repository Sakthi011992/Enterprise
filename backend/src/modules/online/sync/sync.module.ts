import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { ProviderRegistry } from '../providers/provider-registry';
import { ChannelSyncRepository } from './channel-sync.repository';
import { ChannelSyncService } from './channel-sync.service';
import { ChannelSyncWorker } from './channel-sync.worker';
import { SyncController } from './sync.controller';

/**
 * The sync outbox (PLAN 2.4): enqueue API, worker, sync log. `ChannelSyncService` is what N-C (order status pushes)
 * and N-E import. RealtimeService is global.
 */
@Module({
  imports: [ApprovalsModule], // AuditTrailService
  controllers: [SyncController],
  providers: [ChannelSyncRepository, ChannelSyncService, ChannelSyncWorker, ProviderRegistry],
  exports: [ChannelSyncService, ChannelSyncRepository, ProviderRegistry],
})
export class SyncModule {}
