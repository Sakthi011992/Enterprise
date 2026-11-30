import { Module, forwardRef } from '@nestjs/common';
import { GuestConfigModule } from '../guest-config/guest-config.module';
import { AuthModule } from '../auth/auth.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { OrdersModule } from '../orders/orders.module';
import { QueueConfigModule } from '../queue-config/queue-config.module';
import { QueueMessagingModule } from '../queue-messaging/queue-messaging.module';
import { TabsModule } from '../tabs/tabs.module';
import { QueueHooksModule } from './queue-hooks';
import { QueueJobsService } from './queue-jobs.service';
import { QueueMonitorAccessGuard } from './queue-monitor-access.guard';
import { QueueMonitorService } from './queue-monitor.service';
import { QueuePublicController } from './queue-public.controller';
import { QueuePublicService } from './queue-public.service';
import { QueueRateLimiter } from './queue-rate-limiter';
import { QueueController } from './queue.controller';
import { QueueRepository } from './queue.repository';
import { QueueService } from './queue.service';

/**
 * Walk-in queue (Phase 5 Q-B). Floor, orders and tabs reach it only through the global QueueHooks, so none of
 * them imports this module. QueueMessagingModule (Q-C) imports this module back with forwardRef, hence the
 * forwardRef on this side too. PrintService, RealtimeService and PermissionsService are global.
 * Q-C should provide the QUEUE_INBOUND token (useExisting QueueInboundService) for the dev endpoint.
 */
@Module({
  imports: [
    GuestConfigModule,
    QueueHooksModule,
    QueueConfigModule,
    forwardRef(() => QueueMessagingModule),
    TabsModule,
    OrdersModule,
    AuthModule,
    NotificationsModule,
  ],
  controllers: [QueueController, QueuePublicController],
  providers: [
    QueueRepository,
    QueueService,
    QueuePublicService,
    QueueMonitorService,
    QueueJobsService,
    QueueRateLimiter,
    QueueMonitorAccessGuard,
  ],
  exports: [QueueService],
})
export class QueueModule {}
