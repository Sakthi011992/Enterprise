import { Module } from '@nestjs/common';
import { ApprovalsModule } from '../approvals/approvals.module';
import { DataExportRepository } from './data-export.repository';
import { DataExportService } from './data-export.service';
import { SubscriptionController } from './subscription.controller';
import { SubscriptionRepository } from './subscription.repository';
import { SubscriptionService } from './subscription.service';

/**
 * Phase 11 S-C: the tenant's subscription pages. EntitlementService / LimitService come from the global
 * EntitlementsModule; AlertService (S-D) and SaasInvoicePdfService (S-B) come from their global modules, optional.
 */
@Module({
  imports: [ApprovalsModule], // AuditTrailService
  controllers: [SubscriptionController],
  providers: [SubscriptionService, SubscriptionRepository, DataExportService, DataExportRepository],
})
export class SubscriptionModule {}
