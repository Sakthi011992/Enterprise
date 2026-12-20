import { MiddlewareConsumer, Module, NestModule } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerModule } from '@nestjs/throttler';
import { AppThrottlerGuard, rateLimitOptions } from './common/security/rate-limit';
import { PrismaModule } from './prisma/prisma.module';
import { AuthModule } from './modules/auth/auth.module';
import { UsersModule } from './modules/users/users.module';
import { ProductsModule } from './modules/products/products.module';
import { TaxModule } from './modules/tax/tax.module';
import { OrdersModule } from './modules/orders/orders.module';
import { PaymentsModule } from './modules/payments/payments.module';
import { ReportsModule } from './modules/reports/reports.module';
import { UploadsModule } from './modules/uploads/uploads.module';
import { InvoiceModule } from './modules/invoice/invoice.module';
import { ThemesModule } from './themes/themes.module';
import { BlobStorageModule } from './common/storage/blob-storage.module';
import { LocalisationModule } from './modules/localisation/localisation.module';
import { BrandingModule } from './modules/branding/branding.module';
import { ProductImagesModule } from './modules/product-images/product-images.module';
import { KioskModule } from './modules/kiosk/kiosk.module';
import { LoginMethodModule } from './modules/login-method/login-method.module';
import { PaymentConfigModule } from './modules/payment-config/payment-config.module';
import { PermissionsModule } from './modules/personas/permissions.module';
import { PersonasModule } from './modules/personas/personas.module';
import { OutletsModule } from './modules/outlets/outlets.module';
import { DevicesModule } from './modules/devices/devices.module';
import { NotificationsModule } from './modules/notifications/notifications.module';
import { MenuModule } from './modules/menu/menu.module';
import { MenuOutletsModule } from './modules/menu-outlets/menu-outlets.module';
import { CategoriesModule } from './modules/categories/categories.module';
import { ModifiersModule } from './modules/modifiers/modifiers.module';
import { CombosModule } from './modules/combos/combos.module';
import { PriceRulesModule } from './modules/price-rules/price-rules.module';
import { TaxClassesModule } from './modules/tax-classes/tax-classes.module';
import { OutletSettingsModule } from './modules/outlet-settings/outlet-settings.module';
import { FloorModule } from './modules/floor/floor.module';
import { PrintingModule } from './modules/printing/printing.module';
import { ApprovalsModule } from './modules/approvals/approvals.module';
import { DayCloseModule } from './modules/day-close/day-close.module';
import { CashDrawerModule } from './modules/cash-drawer/cash-drawer.module';
import { StockCoreModule } from './modules/stock-core/stock-core.module';
import { InventoryModule } from './modules/inventory/inventory.module';
import { ProcurementModule } from './modules/procurement/procurement.module';
import { TabsModule } from './modules/tabs/tabs.module';
import { KdsModule } from './modules/kds/kds.module';
import { RealtimeModule } from './modules/realtime/realtime.module';
import { GuestConfigModule } from './modules/guest-config/guest-config.module';
import { CrmConfigModule } from './modules/crm-config/crm-config.module';
import { CrmModule } from './modules/crm/crm.module';
import { HrConfigModule } from './modules/hr-config/hr-config.module';
import { HrAttendanceModule } from './modules/hr/attendance/hr-attendance.module';
import { HrPayrollModule } from './modules/hr/payroll/hr-payroll.module';
import { HrTipsModule } from './modules/hr/tips/hr-tips.module';
import { HrModule } from './modules/hr/hr.module'; // Phase 8 H-B
import { ReservationConfigModule } from './modules/reservation-config/reservation-config.module';
import { AccountingConfigModule } from './modules/accounting-config/accounting-config.module';
import { AccountingModule } from './modules/accounting/accounting.module';
import { BankModule } from './modules/accounting/bank/bank.module';
import { ExportModule } from './modules/accounting/export/export.module';
import { ReservationsModule } from './modules/reservations/reservations.module';
import { PayablesModule } from './modules/accounting/payables/payables.module'; // Phase 7 A-C
import { ExpensesModule } from './modules/accounting/expenses/expenses.module'; // Phase 7 A-C
import { CashModule } from './modules/accounting/cash/cash.module'; // Phase 7 A-C
import { ReceivablesModule } from './modules/accounting/receivables/receivables.module'; // Phase 7 A-C
import { QueueConfigModule } from './modules/queue-config/queue-config.module';
import { QueueMessagingModule } from './modules/queue-messaging/queue-messaging.module';
import { QueueModule } from './modules/queue/queue.module';
import { GuestAuthModule } from './modules/guest-auth/guest-auth.module';
import { GuestCoreModule } from './modules/guest/guest-core.module';
import { GuestModule } from './modules/guest/guest.module';
import { GuestRequestsModule } from './modules/guest-requests/guest-requests.module';
import { JwtAuthGuard } from './common/guards/jwt-auth.guard';
import { PermissionGuard } from './common/guards/permission.guard';
import { RolesGuard } from './common/guards/roles.guard';
import { FranchiseScopeGuard } from './common/guards/franchise-scope.guard';
import { OutletScopeModule } from './common/tenancy/outlet-scope.module';
import { MultiOutletModule } from './modules/multi-outlet/multi-outlet.module';
import { OnlineModule } from './modules/online/online.module';
import { SupplyModule } from './modules/supply/supply.module';
import { HoModule } from './modules/ho/ho.module'; // Phase 9 M-D
import { FranchiseModule } from './modules/franchise/franchise.module'; // Phase 9 M-D
import { AlertsModule } from './modules/support/alerts.module'; // phase 11 S-D
import { DiagnosticsModule } from './modules/diagnostics/diagnostics.module'; // phase 11 S-D
import { SupportModule } from './modules/support/support.module'; // phase 11 S-D
import { AiModule } from './modules/ai/ai.module'; // Phase 11 S-E
import { PlatformModule } from './modules/platform/platform.module'; // Phase 11 S-B
import { TenantContextMiddleware } from './common/tenancy/tenant-context.middleware';
import { EntitlementsModule } from './modules/entitlements/entitlements.module'; // Phase 11 S-C
import { EntitlementGuard } from './modules/entitlements/entitlement.guard'; // Phase 11 S-C
import { SubscriptionModule } from './modules/subscription/subscription.module'; // Phase 11 S-C

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    PrismaModule,
    BlobStorageModule,
    StockCoreModule,
    RealtimeModule,
    PermissionsModule,
    OutletScopeModule, // Phase 9 M-A: global OutletScopeService + FranchiseScopeGuard provider
    AuthModule,
    UsersModule,
    PersonasModule,
    OutletsModule,
    DevicesModule,
    NotificationsModule,
    ProductsModule,
    TaxModule,
    TaxClassesModule,
    CategoriesModule,
    ModifiersModule,
    CombosModule,
    PriceRulesModule,
    OutletSettingsModule,
    FloorModule,
    MenuModule,
    MenuOutletsModule,
    PrintingModule,
    OrdersModule,
    PaymentsModule,
    ApprovalsModule,
    DayCloseModule,
    CashDrawerModule,
    ReportsModule,
    UploadsModule,
    InvoiceModule,
    ThemesModule,
    LocalisationModule,
    BrandingModule,
    ProductImagesModule,
    KioskModule,
    LoginMethodModule,
    PaymentConfigModule,
    InventoryModule,
    ProcurementModule,
    TabsModule,
    KdsModule,
    GuestConfigModule,
    GuestAuthModule,
    GuestCoreModule,
    GuestModule,
    GuestRequestsModule,
    QueueConfigModule,
    QueueMessagingModule,
    QueueModule,
    // Phase 6. Config modules first: literal `config` paths must register before `:id` routes.
    CrmConfigModule,
    ReservationConfigModule,
    AccountingConfigModule,
    // Phase 7 A-C: literal `accounting/...` paths; CashModule is @Global (reservation hook provider).
    PayablesModule,
    ExpensesModule,
    CashModule,
    ReceivablesModule,
    AccountingModule, // Phase 7 A-B: after AccountingConfigModule (literal GET /accounting/config first)
    // Phase 7 A-D: literal /accounting/bank and /accounting/export paths (no /accounting/:id).
    BankModule,
    ExportModule,
    // Phase 6 R-B: after the config modules (literal `crm/config` must win over any param route).
    CrmModule,
    ReservationsModule, // Phase 6 R-C: after the config modules
    // Phase 8 H-A: literal `hr/config`; H-B registers HrModule after this line.
    HrConfigModule,
    HrAttendanceModule, // Phase 8 H-C: /hr/clock, /hr/attendance/**, tips and payroll export (after HrConfigModule)
    HrTipsModule,
    HrPayrollModule,
    HrModule, // Phase 8 H-B: after HrConfigModule (literal /hr/config first); no GET /hr/:id
    MultiOutletModule, // Phase 9 M-A: literal /multi-outlet/config
    SupplyModule, // Phase 9 M-C: /supply/** (indents, board, recipes, production)
    HoModule, // Phase 9 M-D: /ho/**
    FranchiseModule, // Phase 9 M-D: /franchise/**
    OnlineModule, // Phase 10 N-A: online channels (global hooks; sub-modules are added by N-B..N-E)
    EntitlementsModule, // Phase 11 S-C: @Global EntitlementService + LimitService, GET /entitlements
    SubscriptionModule, // Phase 11 S-C: /subscription/**
    // phase 11 S-D: alerts and diagnostics are @Global; SupportModule serves /support/** and /platform/support/**
    AlertsModule,
    DiagnosticsModule,
    SupportModule,
    AiModule, // Phase 11 S-E: /ai/**
    PlatformModule, // Phase 11 S-B: /platform/** (global)
    ThrottlerModule.forRoot(rateLimitOptions()),
  ],
  providers: [
    // Security hardening (Dec 2026): per-address rate limits run first (src/common/security/rate-limit.ts).
    { provide: APP_GUARD, useClass: AppThrottlerGuard },
    // Registration order is run order: authenticate, then @Can, then legacy @Roles.
    { provide: APP_GUARD, useClass: JwtAuthGuard },
    { provide: APP_GUARD, useClass: PermissionGuard },
    { provide: APP_GUARD, useClass: FranchiseScopeGuard }, // Phase 9: @CompanyScope() routes
    { provide: APP_GUARD, useClass: RolesGuard },
    { provide: APP_GUARD, useClass: EntitlementGuard }, // Phase 11 S-C: plan features, outlet toggles, read-only / suspended modes
  ],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(TenantContextMiddleware).forRoutes('*');
  }
}
