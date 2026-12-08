import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../../approvals/approvals.module';
import { OrdersModule } from '../../orders/orders.module';
import { EXTERNAL_ORDER_PORT, OrdersExternalAdapter } from './external-order.port';
import { OnlineOrdersController } from './online-orders.controller';
import { OnlineOrdersRepository } from './online-orders.repository';
import { OnlineOrdersService } from './online-orders.service';

/**
 * Online order lifecycle (Phase 10 N-C). PermissionsService, RealtimeService and OnlineHooks are global.
 * The service is exported so N-B's webhook handler can also call it directly if it prefers the hook binding.
 */
@Module({
  imports: [OrdersModule, ApprovalsModule],
  controllers: [OnlineOrdersController],
  providers: [
    OnlineOrdersRepository,
    OnlineOrdersService,
    OrdersExternalAdapter,
    { provide: EXTERNAL_ORDER_PORT, useExisting: OrdersExternalAdapter },
  ],
  exports: [OnlineOrdersService],
})
export class OnlineOrdersModule {}
