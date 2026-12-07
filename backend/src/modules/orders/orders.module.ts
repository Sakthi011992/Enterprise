import { Module } from '@nestjs/common';
import { TaxModule } from '../tax/tax.module';
import { ApprovalsModule } from '../approvals/approvals.module';
import { TabsLimitModule } from '../tabs/tabs-limit.module';
import { InvoiceModule } from '../invoice/invoice.module'; // Phase 10 N-D: settleExternal issues invoices of own orders
import { OrdersController } from './orders.controller';
import { OrdersRepository } from './orders.repository';
import { OrdersService } from './orders.service';
import { OrderLineResolver } from './order-line-resolver';
import { OrderPricingService } from './order-pricing.service';

/** Orders, lines, discounts, voids, table moves and bills. PaymentsModule builds on the exported pricing service. */
@Module({
  imports: [TaxModule, ApprovalsModule, TabsLimitModule, InvoiceModule],
  controllers: [OrdersController],
  providers: [OrdersService, OrdersRepository, OrderLineResolver, OrderPricingService],
  exports: [OrdersService, OrdersRepository, OrderPricingService, OrderLineResolver],
})
export class OrdersModule {}
