import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../approvals/approvals.module';
import { OrdersModule } from '../orders/orders.module';
import { BillShareController } from './bill-share.controller';
import { BillShareRepository } from './bill-share.repository';
import { BillShareService } from './bill-share.service';
import { PublicBillController } from './public-bill.controller';
import { PublicBillLimiter } from './public-bill.limiter';

/**
 * Bill on WhatsApp (Dec 2026): staff send a paid bill's link to the guest, and the guest opens it without a login.
 * Messages go through the Phase 5 outbox (`queue_messages`), so sending, retries and receipts live in queue-messaging.
 */
@Module({
  imports: [OrdersModule, ApprovalsModule],
  controllers: [BillShareController, PublicBillController],
  providers: [BillShareService, BillShareRepository, PublicBillLimiter],
})
export class BillShareModule {}
