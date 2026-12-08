-- Phase 11 SaaS platform, monitoring & support, AI assistant (docs/phase-11/PLAN.md 2.1). Tenant ids on the new
-- tables are plain columns (no FK to tenants), as in Phase 10; only parent/child and plan relations are real FKs.

-- CreateEnum
CREATE TYPE "PlatformRole" AS ENUM ('SUPER_ADMIN', 'SUPPORT');

-- CreateEnum
CREATE TYPE "FeatureStatus" AS ENUM ('BETA', 'GA', 'DEPRECATED');

-- CreateEnum
CREATE TYPE "BillingCycle" AS ENUM ('MONTHLY', 'YEARLY');

-- CreateEnum
CREATE TYPE "PlanFeatureMode" AS ENUM ('INCLUDED', 'ADDON');

-- CreateEnum
CREATE TYPE "SubscriptionStatus" AS ENUM ('TRIAL', 'ACTIVE', 'PAST_DUE', 'GRACE', 'READ_ONLY', 'SUSPENDED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "PlanRequestKind" AS ENUM ('UPGRADE', 'DOWNGRADE', 'ADD_ADDON', 'REMOVE_ADDON', 'CHANGE_CYCLE');

-- CreateEnum
CREATE TYPE "PlanRequestStatus" AS ENUM ('PENDING', 'APPROVED', 'REJECTED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "SaasInvoiceStatus" AS ENUM ('DRAFT', 'ISSUED', 'PAID', 'OVERDUE', 'VOID');

-- CreateEnum
CREATE TYPE "FlagStage" AS ENUM ('OFF', 'INTERNAL', 'BETA', 'PERCENT_25', 'ALL');

-- CreateEnum
CREATE TYPE "DiagLevel" AS ENUM ('OFF', 'ERRORS_ONLY', 'STANDARD', 'FULL_DIAGNOSTIC');

-- CreateEnum
CREATE TYPE "DiagSeverity" AS ENUM ('DEBUG', 'INFO', 'WARN', 'ERROR');

-- CreateEnum
CREATE TYPE "DiagSource" AS ENUM ('API', 'CLIENT', 'DEVICE', 'PRINT', 'PAYMENT', 'WHATSAPP', 'CHANNEL', 'CHECK');

-- CreateEnum
CREATE TYPE "TicketPriority" AS ENUM ('P1', 'P2', 'P3');

-- CreateEnum
CREATE TYPE "SupportTicketStatus" AS ENUM ('OPEN', 'IN_PROGRESS', 'WAITING_CUSTOMER', 'RESOLVED', 'CLOSED');

-- CreateEnum
CREATE TYPE "SupportSessionStatus" AS ENUM ('REQUESTED', 'APPROVED', 'DECLINED', 'ACTIVE', 'ENDED', 'EXPIRED');

-- CreateEnum
CREATE TYPE "AiMessageRole" AS ENUM ('USER', 'ASSISTANT', 'TOOL');

-- CreateEnum
CREATE TYPE "ChangeSetKind" AS ENUM ('MENU', 'STAFF', 'INVENTORY_ITEMS', 'VENDORS', 'PRICE_RULE', 'TRANSLATIONS');

-- CreateEnum
CREATE TYPE "ChangeSetStatus" AS ENUM ('DRAFT', 'APPLIED', 'PARTIALLY_APPLIED', 'UNDONE', 'DISCARDED');

-- CreateEnum
CREATE TYPE "ChangeItemAction" AS ENUM ('CREATE', 'UPDATE', 'SKIP');

-- CreateEnum
CREATE TYPE "ChangeItemState" AS ENUM ('READY', 'NEEDS_INPUT', 'APPLIED', 'SKIPPED', 'FAILED', 'UNDONE');

-- AlterTable
ALTER TABLE "devices" ADD COLUMN     "appVersion" TEXT,
ADD COLUMN     "lastErrorAt" TIMESTAMP(3),
ADD COLUMN     "mode" TEXT;

-- CreateTable
CREATE TABLE "platform_users" (
    "id" TEXT NOT NULL,
    "email" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "passwordHash" TEXT NOT NULL,
    "role" "PlatformRole" NOT NULL,
    "totpSecretEnc" TEXT,
    "totpEnabled" BOOLEAN NOT NULL DEFAULT false,
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "lastLoginAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "platform_users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_trusted_devices" (
    "id" TEXT NOT NULL,
    "platformUserId" TEXT NOT NULL,
    "tokenHash" TEXT NOT NULL,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "userAgent" TEXT,
    "ip" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "platform_trusted_devices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_audit_logs" (
    "id" TEXT NOT NULL,
    "platformUserId" TEXT,
    "tenantId" TEXT,
    "action" TEXT NOT NULL,
    "entity" TEXT,
    "entityId" TEXT,
    "reason" TEXT,
    "metadata" JSONB,
    "ip" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "platform_audit_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "features" (
    "key" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "module" TEXT NOT NULL,
    "description" TEXT,
    "dependsOn" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "core" BOOLEAN NOT NULL DEFAULT false,
    "status" "FeatureStatus" NOT NULL DEFAULT 'GA',
    "sortOrder" INTEGER NOT NULL DEFAULT 0,

    CONSTRAINT "features_pkey" PRIMARY KEY ("key")
);

-- CreateTable
CREATE TABLE "plans" (
    "id" TEXT NOT NULL,
    "key" TEXT NOT NULL,
    "version" INTEGER NOT NULL,
    "name" TEXT NOT NULL,
    "priceMonthly" DECIMAL(12,2),
    "priceYearly" DECIMAL(12,2),
    "isPublic" BOOLEAN NOT NULL DEFAULT true,
    "publishedAt" TIMESTAMP(3),
    "publishedById" TEXT,
    "notes" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "plans_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "plan_features" (
    "planId" TEXT NOT NULL,
    "featureKey" TEXT NOT NULL,
    "mode" "PlanFeatureMode" NOT NULL DEFAULT 'INCLUDED',

    CONSTRAINT "plan_features_pkey" PRIMARY KEY ("planId", "featureKey")
);

-- CreateTable
CREATE TABLE "plan_limits" (
    "planId" TEXT NOT NULL,
    "key" TEXT NOT NULL,
    "value" INTEGER,

    CONSTRAINT "plan_limits_pkey" PRIMARY KEY ("planId", "key")
);

-- CreateTable
CREATE TABLE "addons" (
    "id" TEXT NOT NULL,
    "key" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "featureKeys" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "limitDeltas" JSONB,
    "priceMonthly" DECIMAL(12,2) NOT NULL,
    "priceYearly" DECIMAL(12,2) NOT NULL,
    "stackable" BOOLEAN NOT NULL DEFAULT false,
    "isActive" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "addons_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "subscriptions" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "planId" TEXT NOT NULL,
    "cycle" "BillingCycle" NOT NULL DEFAULT 'MONTHLY',
    "status" "SubscriptionStatus" NOT NULL DEFAULT 'TRIAL',
    "trialEndsAt" TIMESTAMP(3),
    "currentPeriodStart" DATE NOT NULL,
    "currentPeriodEnd" DATE NOT NULL,
    "customPrice" DECIMAL(12,2),
    "couponId" TEXT,
    "couponCyclesLeft" INTEGER,
    "pendingPlanId" TEXT,
    "pendingCycle" "BillingCycle",
    "statusChangedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "cancelledAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "subscriptions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "subscription_addons" (
    "subscriptionId" TEXT NOT NULL,
    "addonId" TEXT NOT NULL,
    "quantity" INTEGER NOT NULL DEFAULT 1,
    "startedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "subscription_addons_pkey" PRIMARY KEY ("subscriptionId", "addonId")
);

-- CreateTable
CREATE TABLE "tenant_feature_overrides" (
    "tenantId" TEXT NOT NULL,
    "featureKey" TEXT NOT NULL,
    "enabled" BOOLEAN NOT NULL,
    "until" TIMESTAMP(3),
    "reason" TEXT,
    "setById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "tenant_feature_overrides_pkey" PRIMARY KEY ("tenantId", "featureKey")
);

-- CreateTable
CREATE TABLE "tenant_limit_overrides" (
    "tenantId" TEXT NOT NULL,
    "key" TEXT NOT NULL,
    "value" INTEGER,
    "reason" TEXT,

    CONSTRAINT "tenant_limit_overrides_pkey" PRIMARY KEY ("tenantId", "key")
);

-- CreateTable
CREATE TABLE "outlet_feature_toggles" (
    "outletId" TEXT NOT NULL,
    "featureKey" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "enabled" BOOLEAN NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "outlet_feature_toggles_pkey" PRIMARY KEY ("outletId", "featureKey")
);

-- CreateTable
CREATE TABLE "usage_meters" (
    "tenantId" TEXT NOT NULL,
    "key" TEXT NOT NULL,
    "period" TEXT NOT NULL,
    "used" INTEGER NOT NULL DEFAULT 0,

    CONSTRAINT "usage_meters_pkey" PRIMARY KEY ("tenantId", "key", "period")
);

-- CreateTable
CREATE TABLE "plan_change_requests" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "kind" "PlanRequestKind" NOT NULL,
    "planKey" TEXT,
    "addonKey" TEXT,
    "cycle" "BillingCycle",
    "note" TEXT,
    "status" "PlanRequestStatus" NOT NULL DEFAULT 'PENDING',
    "requestedById" TEXT NOT NULL,
    "decidedById" TEXT,
    "decidedAt" TIMESTAMP(3),
    "decisionNote" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "plan_change_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "coupons" (
    "id" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "percentOff" DECIMAL(5,2),
    "amountOff" DECIMAL(12,2),
    "cycles" INTEGER NOT NULL DEFAULT 1,
    "validUntil" TIMESTAMP(3),
    "isActive" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "coupons_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "saas_invoices" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "periodStart" DATE NOT NULL,
    "periodEnd" DATE NOT NULL,
    "lines" JSONB NOT NULL,
    "subtotal" DECIMAL(12,2) NOT NULL,
    "cgst" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "sgst" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "igst" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "total" DECIMAL(12,2) NOT NULL,
    "status" "SaasInvoiceStatus" NOT NULL DEFAULT 'ISSUED',
    "issuedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "dueAt" TIMESTAMP(3) NOT NULL,
    "paidAt" TIMESTAMP(3),
    "paymentRef" TEXT,
    "paymentMethod" TEXT,
    "recordedById" TEXT,
    "tenantGstin" TEXT,
    "tenantStateCode" TEXT,

    CONSTRAINT "saas_invoices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tenant_profiles" (
    "tenantId" TEXT NOT NULL,
    "city" TEXT,
    "stateCode" TEXT,
    "gstin" TEXT,
    "billingEmail" TEXT,
    "billingPhone" TEXT,

    CONSTRAINT "tenant_profiles_pkey" PRIMARY KEY ("tenantId")
);

-- CreateTable
CREATE TABLE "feature_flags" (
    "key" TEXT NOT NULL,
    "description" TEXT,
    "stage" "FlagStage" NOT NULL DEFAULT 'INTERNAL',
    "previousStage" "FlagStage",
    "killed" BOOLEAN NOT NULL DEFAULT false,
    "killedReason" TEXT,
    "errorThresholdPct" DECIMAL(5,2) NOT NULL DEFAULT 2,
    "normalErrorPct" DECIMAL(5,2),
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "feature_flags_pkey" PRIMARY KEY ("key")
);

-- CreateTable
CREATE TABLE "tenant_flags" (
    "tenantId" TEXT NOT NULL,
    "flagKey" TEXT NOT NULL,
    "enabled" BOOLEAN NOT NULL,
    "reason" TEXT,
    "setById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "tenant_flags_pkey" PRIMARY KEY ("tenantId", "flagKey")
);

-- CreateTable
CREATE TABLE "beta_tenants" (
    "tenantId" TEXT NOT NULL,
    "addedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "beta_tenants_pkey" PRIMARY KEY ("tenantId")
);

-- CreateTable
CREATE TABLE "diagnostics_consents" (
    "tenantId" TEXT NOT NULL,
    "level" "DiagLevel" NOT NULL DEFAULT 'ERRORS_ONLY',
    "fullUntil" TIMESTAMP(3),
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "diagnostics_consents_pkey" PRIMARY KEY ("tenantId")
);

-- CreateTable
CREATE TABLE "diag_events" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT,
    "deviceId" TEXT,
    "source" "DiagSource" NOT NULL,
    "severity" "DiagSeverity" NOT NULL,
    "code" TEXT,
    "message" TEXT NOT NULL,
    "featureKey" TEXT,
    "flagKeys" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "requestId" TEXT,
    "traceId" TEXT,
    "appVersion" TEXT,
    "durationMs" INTEGER,
    "context" JSONB,
    "fingerprint" TEXT,
    "count" INTEGER NOT NULL DEFAULT 1,
    "status" TEXT NOT NULL DEFAULT 'OPEN',
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "lastSeenAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "diag_events_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "health_check_runs" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "outletId" TEXT,
    "check" TEXT NOT NULL,
    "ok" BOOLEAN NOT NULL,
    "durationMs" INTEGER NOT NULL,
    "detail" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "health_check_runs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "support_tickets" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "number" INTEGER NOT NULL,
    "outletId" TEXT,
    "deviceId" TEXT,
    "subject" TEXT NOT NULL,
    "description" TEXT,
    "priority" "TicketPriority" NOT NULL DEFAULT 'P3',
    "status" "SupportTicketStatus" NOT NULL DEFAULT 'OPEN',
    "source" TEXT NOT NULL DEFAULT 'TENANT',
    "attachments" JSONB,
    "createdById" TEXT,
    "assignedToId" TEXT,
    "resolution" TEXT,
    "customerMessage" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "closedAt" TIMESTAMP(3),

    CONSTRAINT "support_tickets_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "support_ticket_notes" (
    "id" TEXT NOT NULL,
    "ticketId" TEXT NOT NULL,
    "authorKind" TEXT NOT NULL,
    "authorId" TEXT,
    "body" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "support_ticket_notes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "support_sessions" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "ticketId" TEXT,
    "deviceId" TEXT,
    "requestedById" TEXT NOT NULL,
    "reason" TEXT NOT NULL,
    "scope" TEXT[] DEFAULT ARRAY['LOGS']::TEXT[],
    "minutes" INTEGER NOT NULL DEFAULT 30,
    "status" "SupportSessionStatus" NOT NULL DEFAULT 'REQUESTED',
    "approvedById" TEXT,
    "approvedAt" TIMESTAMP(3),
    "endsAt" TIMESTAMP(3),
    "endedAt" TIMESTAMP(3),
    "endedBy" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "support_sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "support_actions" (
    "id" TEXT NOT NULL,
    "sessionId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "action" TEXT NOT NULL,
    "target" TEXT,
    "result" TEXT,
    "platformUserId" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "support_actions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_alerts" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT,
    "kind" TEXT NOT NULL,
    "severity" "TicketPriority" NOT NULL,
    "title" TEXT NOT NULL,
    "detail" TEXT,
    "acknowledgedAt" TIMESTAMP(3),
    "sentAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "platform_alerts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_sessions" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT,
    "userId" TEXT NOT NULL,
    "title" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ai_sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_messages" (
    "id" TEXT NOT NULL,
    "sessionId" TEXT NOT NULL,
    "role" "AiMessageRole" NOT NULL,
    "content" TEXT NOT NULL,
    "attachments" JSONB,
    "changeSetId" TEXT,
    "credits" INTEGER NOT NULL DEFAULT 0,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_messages_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_files" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "mime" TEXT NOT NULL,
    "size" INTEGER NOT NULL,
    "storageKey" TEXT NOT NULL,
    "sheets" JSONB,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_files_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "change_sets" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT,
    "sessionId" TEXT,
    "kind" "ChangeSetKind" NOT NULL,
    "title" TEXT NOT NULL,
    "status" "ChangeSetStatus" NOT NULL DEFAULT 'DRAFT',
    "summary" JSONB,
    "createdById" TEXT NOT NULL,
    "appliedById" TEXT,
    "appliedAt" TIMESTAMP(3),
    "undoneById" TEXT,
    "undoneAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "change_sets_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "change_set_items" (
    "id" TEXT NOT NULL,
    "changeSetId" TEXT NOT NULL,
    "row" INTEGER,
    "entity" TEXT NOT NULL,
    "action" "ChangeItemAction" NOT NULL,
    "targetId" TEXT,
    "data" JSONB NOT NULL,
    "before" JSONB,
    "issues" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "state" "ChangeItemState" NOT NULL DEFAULT 'READY',
    "createdId" TEXT,
    "error" TEXT,

    CONSTRAINT "change_set_items_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "column_mapping_profiles" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "kind" "ChangeSetKind" NOT NULL,
    "name" TEXT NOT NULL,
    "headerSignature" TEXT NOT NULL,
    "mapping" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "column_mapping_profiles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_insights" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "kind" TEXT NOT NULL,
    "text" TEXT NOT NULL,
    "facts" JSONB NOT NULL,
    "byAi" BOOLEAN NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_insights_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "platform_users_email_key" ON "platform_users"("email");

-- CreateIndex
CREATE UNIQUE INDEX "platform_trusted_devices_tokenHash_key" ON "platform_trusted_devices"("tokenHash");

-- CreateIndex
CREATE INDEX "platform_trusted_devices_platformUserId_idx" ON "platform_trusted_devices"("platformUserId");

-- CreateIndex
CREATE INDEX "platform_audit_logs_tenantId_createdAt_idx" ON "platform_audit_logs"("tenantId", "createdAt");

-- CreateIndex
CREATE INDEX "platform_audit_logs_createdAt_idx" ON "platform_audit_logs"("createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "plans_key_version_key" ON "plans"("key", "version");

-- CreateIndex
CREATE UNIQUE INDEX "addons_key_key" ON "addons"("key");

-- CreateIndex
CREATE UNIQUE INDEX "subscriptions_tenantId_key" ON "subscriptions"("tenantId");

-- CreateIndex
CREATE INDEX "subscriptions_planId_idx" ON "subscriptions"("planId");

-- CreateIndex
CREATE INDEX "subscriptions_status_idx" ON "subscriptions"("status");

-- CreateIndex
CREATE INDEX "outlet_feature_toggles_tenantId_idx" ON "outlet_feature_toggles"("tenantId");

-- CreateIndex
CREATE INDEX "plan_change_requests_status_idx" ON "plan_change_requests"("status");

-- CreateIndex
CREATE INDEX "plan_change_requests_tenantId_idx" ON "plan_change_requests"("tenantId");

-- CreateIndex
CREATE UNIQUE INDEX "coupons_code_key" ON "coupons"("code");

-- CreateIndex
CREATE UNIQUE INDEX "saas_invoices_number_key" ON "saas_invoices"("number");

-- CreateIndex
CREATE INDEX "saas_invoices_tenantId_issuedAt_idx" ON "saas_invoices"("tenantId", "issuedAt");

-- CreateIndex
CREATE INDEX "saas_invoices_status_dueAt_idx" ON "saas_invoices"("status", "dueAt");

-- CreateIndex
CREATE INDEX "diag_events_tenantId_createdAt_idx" ON "diag_events"("tenantId", "createdAt");

-- CreateIndex
CREATE INDEX "diag_events_tenantId_fingerprint_idx" ON "diag_events"("tenantId", "fingerprint");

-- CreateIndex
CREATE INDEX "diag_events_createdAt_idx" ON "diag_events"("createdAt");

-- CreateIndex
CREATE INDEX "health_check_runs_tenantId_createdAt_idx" ON "health_check_runs"("tenantId", "createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "support_tickets_number_key" ON "support_tickets"("number");

-- CreateIndex
CREATE INDEX "support_tickets_tenantId_status_idx" ON "support_tickets"("tenantId", "status");

-- CreateIndex
CREATE INDEX "support_tickets_status_priority_idx" ON "support_tickets"("status", "priority");

-- CreateIndex
CREATE INDEX "support_ticket_notes_ticketId_idx" ON "support_ticket_notes"("ticketId");

-- CreateIndex
CREATE INDEX "support_sessions_tenantId_status_idx" ON "support_sessions"("tenantId", "status");

-- CreateIndex
CREATE INDEX "support_actions_tenantId_createdAt_idx" ON "support_actions"("tenantId", "createdAt");

-- CreateIndex
CREATE INDEX "platform_alerts_createdAt_idx" ON "platform_alerts"("createdAt");

-- CreateIndex
CREATE INDEX "ai_sessions_tenantId_userId_idx" ON "ai_sessions"("tenantId", "userId");

-- CreateIndex
CREATE INDEX "ai_messages_sessionId_createdAt_idx" ON "ai_messages"("sessionId", "createdAt");

-- CreateIndex
CREATE INDEX "ai_files_tenantId_idx" ON "ai_files"("tenantId");

-- CreateIndex
CREATE INDEX "ai_files_expiresAt_idx" ON "ai_files"("expiresAt");

-- CreateIndex
CREATE INDEX "change_sets_tenantId_createdAt_idx" ON "change_sets"("tenantId", "createdAt");

-- CreateIndex
CREATE INDEX "change_set_items_changeSetId_idx" ON "change_set_items"("changeSetId");

-- CreateIndex
CREATE UNIQUE INDEX "column_mapping_profiles_tenantId_kind_headerSignature_key" ON "column_mapping_profiles"("tenantId", "kind", "headerSignature");

-- CreateIndex
CREATE UNIQUE INDEX "ai_insights_outletId_date_kind_key" ON "ai_insights"("outletId", "date", "kind");

-- AddForeignKey
ALTER TABLE "platform_trusted_devices" ADD CONSTRAINT "platform_trusted_devices_platformUserId_fkey" FOREIGN KEY ("platformUserId") REFERENCES "platform_users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "plan_features" ADD CONSTRAINT "plan_features_planId_fkey" FOREIGN KEY ("planId") REFERENCES "plans"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "plan_limits" ADD CONSTRAINT "plan_limits_planId_fkey" FOREIGN KEY ("planId") REFERENCES "plans"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "subscriptions" ADD CONSTRAINT "subscriptions_planId_fkey" FOREIGN KEY ("planId") REFERENCES "plans"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "subscription_addons" ADD CONSTRAINT "subscription_addons_subscriptionId_fkey" FOREIGN KEY ("subscriptionId") REFERENCES "subscriptions"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "subscription_addons" ADD CONSTRAINT "subscription_addons_addonId_fkey" FOREIGN KEY ("addonId") REFERENCES "addons"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "support_ticket_notes" ADD CONSTRAINT "support_ticket_notes_ticketId_fkey" FOREIGN KEY ("ticketId") REFERENCES "support_tickets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ai_messages" ADD CONSTRAINT "ai_messages_sessionId_fkey" FOREIGN KEY ("sessionId") REFERENCES "ai_sessions"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "change_set_items" ADD CONSTRAINT "change_set_items_changeSetId_fkey" FOREIGN KEY ("changeSetId") REFERENCES "change_sets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- ---------------------------------------------------------------------------------------------------------
-- Data: feature catalog, plans v1 and add-ons (PLAN 2.2; same rows as src/modules/saas/saas-catalog.ts).
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO "features" ("key", "name", "module", "description", "dependsOn", "core", "status", "sortOrder") VALUES
  ('pos', 'POS, tables, bar tabs, happy hours', 'Sales', NULL, ARRAY[]::TEXT[], true, 'GA', 1),
  ('kds', 'Kitchen & bar display', 'Sales', NULL, ARRAY[]::TEXT[], false, 'GA', 2),
  ('qr_ordering', 'QR ordering & guest requests', 'Guests', NULL, ARRAY[]::TEXT[], false, 'GA', 3),
  ('inventory', 'Inventory & liquor variance', 'Stock', 'Includes recipes, counts and wastage', ARRAY[]::TEXT[], false, 'GA', 4),
  ('procurement', 'Vendors, POs, GRNs', 'Stock', NULL, ARRAY['inventory']::TEXT[], false, 'GA', 5),
  ('queue', 'Walk-in queue + WhatsApp', 'Guests', NULL, ARRAY[]::TEXT[], false, 'GA', 6),
  ('online_ordering', 'Own online ordering page', 'Online', NULL, ARRAY['qr_ordering']::TEXT[], false, 'GA', 7),
  ('aggregators', 'Swiggy / Zomato', 'Online', NULL, ARRAY[]::TEXT[], false, 'GA', 8),
  ('signage', 'Digital signage + Display Control', 'Displays', 'Future phase; flag only', ARRAY[]::TEXT[], false, 'BETA', 9),
  ('campaigns', 'Brand campaigns', 'Displays', 'Future phase; flag only', ARRAY[]::TEXT[], false, 'BETA', 10),
  ('crm', 'CRM & loyalty', 'Guests', NULL, ARRAY[]::TEXT[], false, 'GA', 11),
  ('reservations', 'Reservations & events', 'Guests', NULL, ARRAY[]::TEXT[], false, 'GA', 12),
  ('accounting', 'Accounting', 'Finance', NULL, ARRAY[]::TEXT[], false, 'GA', 13),
  ('hr', 'Staff & HR', 'People', NULL, ARRAY[]::TEXT[], false, 'GA', 14),
  ('multi_outlet', 'Head office, central kitchen, franchise, outlet prices', 'Outlets', NULL, ARRAY['inventory']::TEXT[], false, 'GA', 15),
  ('ai_assistant', 'AI Assistant & insights', 'AI', NULL, ARRAY[]::TEXT[], false, 'GA', 16)
ON CONFLICT DO NOTHING;

INSERT INTO "plans" ("id", "key", "version", "name", "priceMonthly", "priceYearly", "isPublic", "publishedAt", "createdAt") VALUES
  (gen_random_uuid()::text, 'starter', 1, 'Starter', 1499.00, 14990.00, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'growth', 1, 'Growth', 2999.00, 29990.00, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'pro', 1, 'Pro', 5999.00, 59990.00, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  (gen_random_uuid()::text, 'enterprise', 1, 'Enterprise', NULL, NULL, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
ON CONFLICT DO NOTHING;

INSERT INTO "plan_features" ("planId", "featureKey", "mode")
SELECT pl."id", v."featureKey", v."mode"::"PlanFeatureMode"
FROM "plans" pl
JOIN (VALUES
  ('starter', 'pos', 'INCLUDED'),
  ('starter', 'kds', 'INCLUDED'),
  ('starter', 'qr_ordering', 'INCLUDED'),
  ('growth', 'pos', 'INCLUDED'),
  ('growth', 'kds', 'INCLUDED'),
  ('growth', 'qr_ordering', 'INCLUDED'),
  ('growth', 'inventory', 'INCLUDED'),
  ('growth', 'procurement', 'INCLUDED'),
  ('growth', 'queue', 'INCLUDED'),
  ('growth', 'online_ordering', 'INCLUDED'),
  ('growth', 'aggregators', 'ADDON'),
  ('growth', 'signage', 'ADDON'),
  ('growth', 'ai_assistant', 'ADDON'),
  ('pro', 'pos', 'INCLUDED'),
  ('pro', 'kds', 'INCLUDED'),
  ('pro', 'qr_ordering', 'INCLUDED'),
  ('pro', 'inventory', 'INCLUDED'),
  ('pro', 'procurement', 'INCLUDED'),
  ('pro', 'queue', 'INCLUDED'),
  ('pro', 'online_ordering', 'INCLUDED'),
  ('pro', 'signage', 'INCLUDED'),
  ('pro', 'crm', 'INCLUDED'),
  ('pro', 'reservations', 'INCLUDED'),
  ('pro', 'accounting', 'INCLUDED'),
  ('pro', 'hr', 'INCLUDED'),
  ('pro', 'multi_outlet', 'INCLUDED'),
  ('pro', 'ai_assistant', 'INCLUDED'),
  ('pro', 'aggregators', 'ADDON'),
  ('pro', 'campaigns', 'ADDON'),
  ('enterprise', 'pos', 'INCLUDED'),
  ('enterprise', 'kds', 'INCLUDED'),
  ('enterprise', 'qr_ordering', 'INCLUDED'),
  ('enterprise', 'inventory', 'INCLUDED'),
  ('enterprise', 'procurement', 'INCLUDED'),
  ('enterprise', 'queue', 'INCLUDED'),
  ('enterprise', 'online_ordering', 'INCLUDED'),
  ('enterprise', 'aggregators', 'INCLUDED'),
  ('enterprise', 'signage', 'INCLUDED'),
  ('enterprise', 'campaigns', 'INCLUDED'),
  ('enterprise', 'crm', 'INCLUDED'),
  ('enterprise', 'reservations', 'INCLUDED'),
  ('enterprise', 'accounting', 'INCLUDED'),
  ('enterprise', 'hr', 'INCLUDED'),
  ('enterprise', 'multi_outlet', 'INCLUDED'),
  ('enterprise', 'ai_assistant', 'INCLUDED')
) AS v("planKey", "featureKey", "mode") ON v."planKey" = pl."key" AND pl."version" = 1
ON CONFLICT DO NOTHING;

INSERT INTO "plan_limits" ("planId", "key", "value")
SELECT pl."id", v."key", v."value"
FROM "plans" pl
JOIN (VALUES
  ('starter', 'users', 5),
  ('starter', 'screens', 2),
  ('starter', 'outlets', 1),
  ('starter', 'whatsapp_messages', 0),
  ('starter', 'ai_credits', 0),
  ('starter', 'storage_gb', 2),
  ('growth', 'users', 15),
  ('growth', 'screens', 5),
  ('growth', 'outlets', 1),
  ('growth', 'whatsapp_messages', 5000),
  ('growth', 'ai_credits', 0),
  ('growth', 'storage_gb', 10),
  ('pro', 'users', 50),
  ('pro', 'screens', 20),
  ('pro', 'outlets', 3),
  ('pro', 'whatsapp_messages', 20000),
  ('pro', 'ai_credits', 500),
  ('pro', 'storage_gb', 50),
  ('enterprise', 'users', NULL::INTEGER),
  ('enterprise', 'screens', NULL::INTEGER),
  ('enterprise', 'outlets', NULL::INTEGER),
  ('enterprise', 'whatsapp_messages', NULL::INTEGER),
  ('enterprise', 'ai_credits', NULL::INTEGER),
  ('enterprise', 'storage_gb', NULL::INTEGER)
) AS v("planKey", "key", "value") ON v."planKey" = pl."key" AND pl."version" = 1
ON CONFLICT DO NOTHING;

INSERT INTO "addons" ("id", "key", "name", "featureKeys", "limitDeltas", "priceMonthly", "priceYearly", "stackable", "isActive") VALUES
  (gen_random_uuid()::text, 'signage', 'Digital signage', ARRAY['signage']::TEXT[], NULL, 499.00, 4990.00, false, true),
  (gen_random_uuid()::text, 'ai_assistant', 'AI Assistant', ARRAY['ai_assistant']::TEXT[], '{"ai_credits":500}'::JSONB, 799.00, 7990.00, false, true),
  (gen_random_uuid()::text, 'whatsapp_pack', 'WhatsApp pack (+5,000 messages)', ARRAY[]::TEXT[], '{"whatsapp_messages":5000}'::JSONB, 999.00, 9990.00, true, true),
  (gen_random_uuid()::text, 'screen_pack', 'Screen pack (+5 screens)', ARRAY[]::TEXT[], '{"screens":5}'::JSONB, 499.00, 4990.00, true, true),
  (gen_random_uuid()::text, 'aggregators', 'Aggregators (Swiggy / Zomato)', ARRAY['aggregators']::TEXT[], NULL, 999.00, 9990.00, false, true),
  (gen_random_uuid()::text, 'campaigns', 'Brand campaigns', ARRAY['campaigns']::TEXT[], NULL, 1499.00, 14990.00, false, true)
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------------------------------------
-- Data: every existing tenant moves to Enterprise v1 at price 0 (D-3), ACTIVE, current period = this month;
-- diagnostics consent ERRORS_ONLY; tenant profile with state code 33 (Tamil Nadu).
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO "subscriptions" ("id", "tenantId", "planId", "cycle", "status", "currentPeriodStart", "currentPeriodEnd", "customPrice", "statusChangedAt", "createdAt", "updatedAt")
SELECT
  gen_random_uuid()::text,
  t."id",
  pl."id",
  'MONTHLY'::"BillingCycle",
  'ACTIVE'::"SubscriptionStatus",
  date_trunc('month', CURRENT_DATE)::date,
  (date_trunc('month', CURRENT_DATE) + INTERVAL '1 month' - INTERVAL '1 day')::date,
  0,
  CURRENT_TIMESTAMP,
  CURRENT_TIMESTAMP,
  CURRENT_TIMESTAMP
FROM "tenants" t
CROSS JOIN "plans" pl
WHERE pl."key" = 'enterprise' AND pl."version" = 1
ON CONFLICT DO NOTHING;

INSERT INTO "diagnostics_consents" ("tenantId", "level", "updatedAt")
SELECT t."id", 'ERRORS_ONLY'::"DiagLevel", CURRENT_TIMESTAMP
FROM "tenants" t
ON CONFLICT DO NOTHING;

INSERT INTO "tenant_profiles" ("tenantId", "stateCode")
SELECT t."id", '33'
FROM "tenants" t
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------------------------------------
-- Permissions (PLAN 3, S-A). sortOrder 41-43 follow the Phase 10 keys.
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO "permissions" ("key", "group", "label", "description", "limitUnit", "sortOrder") VALUES
  ('subscription.view', 'Admin', 'Subscription, plan & invoices', NULL, NULL, 41),
  ('support.manage', 'Admin', 'Monitoring, tickets & support access', NULL, NULL, 42),
  ('ai.use', 'Admin', 'AI Assistant', NULL, NULL, 43)
ON CONFLICT DO NOTHING;

INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT p."id", v."permissionKey", v."level"::"AccessLevel", NULL::DECIMAL(12,2)
FROM "personas" p
JOIN (VALUES
  ('admin', 'subscription.view', 'EDIT'),
  ('outletadmin', 'subscription.view', 'VIEW'),
  ('admin', 'support.manage', 'EDIT'),
  ('manager', 'support.manage', 'VIEW'),
  ('outletadmin', 'support.manage', 'VIEW'),
  ('admin', 'ai.use', 'EDIT'),
  ('outletadmin', 'ai.use', 'EDIT'),
  ('manager', 'ai.use', 'EDIT')
) AS v("personaKey", "permissionKey", "level") ON v."personaKey" = p."key"
ON CONFLICT DO NOTHING;
