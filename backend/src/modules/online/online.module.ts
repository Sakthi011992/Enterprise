import { Module } from '@nestjs/common';
import { ChannelsModule } from './channels/channels.module';
import { MenuModule } from './menu/menu.module';
import { OnlineHooksModule } from './online-hooks';
import { SettlementsModule } from './settlements/settlements.module'; // phase 10 N-D
import { OnlineOrdersModule } from './orders/online-orders.module';
import { OnlineNotifierModule } from './notifier/online-notifier.module';
import { OnlinePublicModule } from './public/online-public.module';
import { SimulatorModule } from './simulator/simulator.module';
import { SyncModule } from './sync/sync.module';
import { WebhooksModule } from './webhooks/webhooks.module';

/**
 * Phase 10 online channels (docs/phase-10/PLAN.md). N-A ships only the skeleton: the global hook holder.
 * Each workstream adds its module to `imports` on its own line, so merges stay trivial:
 *   // phase 10 N-B: ChannelsModule, WebhooksModule, SyncModule, MenuModule, SimulatorModule
 *   // phase 10 N-C: OnlineOrdersModule
 *   // phase 10 N-D: SettlementsModule
 *   // phase 10 N-E: PublicOrderingModule, NotifierModule
 */
@Module({
  imports: [
    OnlineHooksModule,
    // phase 10 N-B
    SyncModule,
    ChannelsModule,
    WebhooksModule,
    MenuModule,
    SimulatorModule,
    // phase 10 N-C
    OnlineOrdersModule,
    // phase 10 N-D
    SettlementsModule,
    // phase 10 N-E
    OnlinePublicModule,
    OnlineNotifierModule,
  ],
})
export class OnlineModule {}
