import { Global, Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { PlatformAuditRepository } from './audit/platform-audit.repository';
import { PlatformAuditService } from './audit/platform-audit.service';
import { PlatformAuthController, PlatformUsersController } from './auth/platform-auth.controller';
import { PlatformAuthGuard } from './auth/platform-auth.guard';
import { PlatformAuthRepository } from './auth/platform-auth.repository';
import { PlatformAuthService } from './auth/platform-auth.service';
import { PlatformTokenService } from './auth/platform-token.service';
import { BillingController } from './billing/billing.controller';
import { BillingJob } from './billing/billing.job';
import { BillingRepository } from './billing/billing.repository';
import { BillingService } from './billing/billing.service';
import { InvoiceIssuer } from './billing/invoice-issuer.service';
import { CatalogController } from './catalog/catalog.controller';
import { CatalogRepository } from './catalog/catalog.repository';
import { CatalogService } from './catalog/catalog.service';
import { FlagsController } from './flags/flags.controller';
import { FlagsRepository } from './flags/flags.repository';
import { FlagsService } from './flags/flags.service';
import { PlatformConfig } from './platform-config';
import { PlatformHooks } from './platform-hooks';
import { RevenueController } from './revenue/revenue.controller';
import { RevenueRepository } from './revenue/revenue.repository';
import { RevenueService } from './revenue/revenue.service';
import { SaasInvoicePdfService } from './saas-invoice-pdf.service';
import { PlanRequestsService } from './tenants/plan-requests.service';
import { SubscriptionChangeService } from './tenants/subscription-change.service';
import { TenantBootstrapService } from './tenants/tenant-bootstrap.service';
import { TenantNotifier } from './tenants/tenant-notifier.service';
import { TenantsController } from './tenants/tenants.controller';
import { TenantsRepository } from './tenants/tenants.repository';
import { TenantsService } from './tenants/tenants.service';

/**
 * Phase 11 S-B: the platform (vendor) side. Routes under /platform/**, guarded by PlatformAuthGuard (aud `platform`).
 * @Global so S-D's /platform/support controllers can use the guard and the audit service, and S-C the invoice PDF.
 */
@Global()
@Module({
  imports: [ConfigModule, JwtModule.register({})],
  controllers: [PlatformAuthController, PlatformUsersController, TenantsController, CatalogController, FlagsController, BillingController, RevenueController],
  providers: [
    PlatformConfig,
    PlatformHooks,
    PlatformTokenService,
    PlatformAuthRepository,
    PlatformAuthService,
    PlatformAuthGuard,
    PlatformAuditRepository,
    PlatformAuditService,
    TenantsRepository,
    TenantNotifier,
    TenantBootstrapService,
    TenantsService,
    SubscriptionChangeService,
    PlanRequestsService,
    CatalogRepository,
    CatalogService,
    FlagsRepository,
    FlagsService,
    BillingRepository,
    InvoiceIssuer,
    BillingService,
    BillingJob,
    SaasInvoicePdfService,
    RevenueRepository,
    RevenueService,
  ],
  exports: [PlatformAuthGuard, PlatformAuditService, PlatformAuthRepository, PlatformTokenService, PlatformConfig, SaasInvoicePdfService],
})
export class PlatformModule {}
