import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { SyncModule } from '../sync/sync.module';
import { ChannelMenuController } from './channel-menu.controller';
import { ChannelMenuRepository } from './channel-menu.repository';
import { ChannelMenuService } from './channel-menu.service';

/** Channel menu, publish and the 86 item-toggle hook (PLAN 2.4). OnlineHooks is global. */
@Module({
  imports: [ApprovalsModule, SyncModule],
  controllers: [ChannelMenuController],
  providers: [ChannelMenuRepository, ChannelMenuService],
  exports: [ChannelMenuService],
})
export class MenuModule {}
