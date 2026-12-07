import { Module } from '@nestjs/common';
import { OnlineHooksModule } from './online-hooks';
import { SettlementsModule } from './settlements/settlements.module'; // phase 10 N-D
import { OnlineOrdersModule } from './orders/online-orders.module';
import { OnlineNotifierModule } from './notifier/online-notifier.module';
import { OnlinePublicModule } from './public/online-public.module';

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
