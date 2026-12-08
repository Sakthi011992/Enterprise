import { Global, Module } from '@nestjs/common';
import { EntitlementGuard } from './entitlement.guard';
import { EntitlementService } from './entitlement.service';
import { EntitlementsController } from './entitlements.controller';
import { EntitlementsRepository } from './entitlements.repository';
import { EntitlementsService } from './entitlements.service';
import { LimitService } from './limit.service';

/**
 * Phase 11 S-C. Global: other modules inject EntitlementService (check / invalidate / flagsFor) and LimitService
 * (assertCanAdd / meter / remaining). AppModule registers EntitlementGuard as the last APP_GUARD.
 */
@Global()
@Module({
  controllers: [EntitlementsController],
  providers: [EntitlementsRepository, EntitlementService, LimitService, EntitlementsService, EntitlementGuard],
  exports: [EntitlementService, LimitService, EntitlementsRepository, EntitlementGuard],
})
export class EntitlementsModule {}
