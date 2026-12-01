import { Module } from '@nestjs/common';
import { CrmConfigModule } from '../crm-config/crm-config.module';
import { OrdersModule } from '../orders/orders.module';
import { CrmHooksModule } from './crm-hooks';
import { CrmImportService } from './crm-import.service';
import { CrmController, CrmOrdersController } from './crm.controller';
import { CrmRepository } from './crm.repository';
import { CrmService } from './crm.service';

/**
 * Customers, loyalty and the POS/payments integration (Phase 6 R-B). Payments, queue and guest ordering reach it
 * only through the global CrmHooks, so none of them imports this module (no cycle). It imports OrdersModule for
 * the order view; OrdersModule does not import it. Register it after CrmConfigModule in AppModule so the literal
 * `GET /crm/config` route is matched first.
 */
@Module({
  imports: [CrmConfigModule, CrmHooksModule, OrdersModule],
  controllers: [CrmController, CrmOrdersController],
  providers: [CrmRepository, CrmService, CrmImportService],
  exports: [CrmService],
})
export class CrmModule {}
