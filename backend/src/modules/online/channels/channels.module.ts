import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { SyncModule } from '../sync/sync.module';
import { ChannelsController, CredentialsController } from './channels.controller';
import { ChannelsRepository } from './channels.repository';
import { ChannelsService } from './channels.service';
import { CredentialsService } from './credentials.service';

/** Channel admin and provider credentials (PLAN 2.4). */
@Module({
  imports: [ApprovalsModule, SyncModule],
  controllers: [ChannelsController, CredentialsController],
  providers: [ChannelsRepository, ChannelsService, CredentialsService],
  exports: [ChannelsService],
})
export class ChannelsModule {}
