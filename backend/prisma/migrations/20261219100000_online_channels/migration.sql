-- Phase 10 online channels (docs/phase-10/PLAN.md 2.1). New enum values are added here but never used in data
-- statements of this migration (Postgres cannot use a value added in the same transaction).

-- AlterEnum
ALTER TYPE "PaymentMethod" ADD VALUE 'AGGREGATOR';

-- AlterEnum
ALTER TYPE "OrderSource" ADD VALUE 'AGGREGATOR';
ALTER TYPE "OrderSource" ADD VALUE 'ONLINE';

-- AlterEnum
ALTER TYPE "QueueMessageKind" ADD VALUE 'ONLINE_OTP';
ALTER TYPE "QueueMessageKind" ADD VALUE 'ONLINE_UPDATE';

-- AlterEnum
ALTER TYPE "JournalSource" ADD VALUE 'AGGREGATOR_SETTLEMENT';

-- CreateEnum
CREATE TYPE "ChannelKind" AS ENUM ('SWIGGY', 'ZOMATO', 'OWN');

-- CreateEnum
CREATE TYPE "ChannelProvider" AS ENUM ('URBANPIPER', 'MOCK', 'NONE');

-- CreateEnum
CREATE TYPE "OnlineFulfilment" AS ENUM ('DELIVERY', 'PICKUP');

-- CreateEnum
CREATE TYPE "OnlineDeliveredBy" AS ENUM ('PARTNER', 'SELF');

-- CreateEnum
CREATE TYPE "OnlineOrderStatus" AS ENUM ('PLACED', 'ACKNOWLEDGED', 'FOOD_READY', 'DISPATCHED', 'COMPLETED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "OnlinePaymentMode" AS ENUM ('PREPAID_PLATFORM', 'PAY_AT_PICKUP', 'CASH_ON_DELIVERY', 'UPI_ON_DELIVERY');

-- CreateEnum
CREATE TYPE "CancelledBy" AS ENUM ('RESTAURANT', 'CUSTOMER', 'PLATFORM');

-- CreateEnum
CREATE TYPE "SyncJobKind" AS ENUM ('ORDER_STATUS', 'MENU_PUBLISH', 'ITEM_TOGGLE', 'STORE_TOGGLE');

-- CreateEnum
CREATE TYPE "SyncJobStatus" AS ENUM ('PENDING', 'SENT', 'CONFIRMED', 'FAILED');

-- CreateEnum
CREATE TYPE "SettlementStatus" AS ENUM ('DRAFT', 'POSTED', 'VOID');

-- AlterTable
ALTER TABLE "products" ADD COLUMN     "channels" TEXT[] DEFAULT ARRAY['POS', 'QR', 'KIOSK']::TEXT[],
ADD COLUMN     "foodType" TEXT;

-- AlterTable
ALTER TABLE "orders" ADD COLUMN     "channelId" TEXT,
ADD COLUMN     "ecoTax" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "onlineOrderId" TEXT;

-- CreateTable
CREATE TABLE "online_channels" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "kind" "ChannelKind" NOT NULL,
    "provider" "ChannelProvider" NOT NULL DEFAULT 'MOCK',
    "enabled" BOOLEAN NOT NULL DEFAULT false,
    "storeRefId" TEXT,
    "autoAccept" BOOLEAN NOT NULL DEFAULT false,
    "autoAcceptUserId" TEXT,
    "acceptWithinSec" INTEGER NOT NULL DEFAULT 180,
    "prepMinutes" INTEGER NOT NULL DEFAULT 20,
    "autoReadyOnBump" BOOLEAN NOT NULL DEFAULT true,
    "priceMarkupPercent" DECIMAL(5,2) NOT NULL DEFAULT 0,
    "priceRounding" TEXT NOT NULL DEFAULT 'NONE',
    "hours" JSONB,
    "pausedUntil" TIMESTAMP(3),
    "pickupEnabled" BOOLEAN NOT NULL DEFAULT true,
    "deliveryEnabled" BOOLEAN NOT NULL DEFAULT false,
    "deliveryPincodes" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "deliveryFee" DECIMAL(10,2) NOT NULL DEFAULT 0,
    "freeDeliveryAbove" DECIMAL(10,2),
    "minOrder" DECIMAL(10,2) NOT NULL DEFAULT 0,
    "packagingCharge" DECIMAL(10,2) NOT NULL DEFAULT 0,
    "deliveryMinutes" INTEGER NOT NULL DEFAULT 30,
    "scheduleDays" INTEGER NOT NULL DEFAULT 0,
    "lastMenuPublishAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "online_channels_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "channel_credentials" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "provider" "ChannelProvider" NOT NULL,
    "username" TEXT,
    "apiKeyEnc" TEXT,
    "bizId" TEXT,
    "webhookToken" TEXT NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "channel_credentials_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "online_channel_items" (
    "channelId" TEXT NOT NULL,
    "productId" TEXT NOT NULL,
    "variantId" TEXT NOT NULL DEFAULT '',
    "tenantId" TEXT NOT NULL,
    "price" DECIMAL(12,2),
    "listed" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "online_channel_items_pkey" PRIMARY KEY ("channelId","productId","variantId")
);

-- CreateTable
CREATE TABLE "online_orders" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "channelId" TEXT NOT NULL,
    "kind" "ChannelKind" NOT NULL,
    "externalId" TEXT NOT NULL,
    "platformOrderId" TEXT,
    "displayNumber" TEXT NOT NULL,
    "status" "OnlineOrderStatus" NOT NULL DEFAULT 'PLACED',
    "fulfilment" "OnlineFulfilment" NOT NULL DEFAULT 'DELIVERY',
    "deliveredBy" "OnlineDeliveredBy" NOT NULL DEFAULT 'PARTNER',
    "paymentMode" "OnlinePaymentMode" NOT NULL DEFAULT 'PREPAID_PLATFORM',
    "ecoTax" BOOLEAN NOT NULL DEFAULT false,
    "customerName" TEXT,
    "customerPhone" TEXT,
    "address" JSONB,
    "instructions" TEXT,
    "scheduledFor" TIMESTAMP(3),
    "lines" JSONB NOT NULL,
    "needsAttention" BOOLEAN NOT NULL DEFAULT false,
    "subtotal" DECIMAL(12,2) NOT NULL,
    "packaging" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "deliveryFee" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "discount" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "platformDiscount" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "tax" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "total" DECIMAL(12,2) NOT NULL,
    "prepMinutes" INTEGER,
    "readyBy" TIMESTAMP(3),
    "orderId" TEXT,
    "customerId" TEXT,
    "publicToken" TEXT,
    "otp" TEXT,
    "riderName" TEXT,
    "riderPhone" TEXT,
    "riderStatus" TEXT,
    "acceptedAt" TIMESTAMP(3),
    "acceptedById" TEXT,
    "readyAt" TIMESTAMP(3),
    "dispatchedAt" TIMESTAMP(3),
    "completedAt" TIMESTAMP(3),
    "cancelledAt" TIMESTAMP(3),
    "cancelledBy" "CancelledBy",
    "cancelReason" TEXT,
    "rawPayload" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "online_orders_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "online_order_events" (
    "id" TEXT NOT NULL,
    "onlineOrderId" TEXT NOT NULL,
    "kind" TEXT NOT NULL,
    "fromStatus" TEXT,
    "toStatus" TEXT,
    "actorId" TEXT,
    "message" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "online_order_events_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "channel_sync_jobs" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "channelId" TEXT NOT NULL,
    "kind" "SyncJobKind" NOT NULL,
    "onlineOrderId" TEXT,
    "payload" JSONB NOT NULL,
    "status" "SyncJobStatus" NOT NULL DEFAULT 'PENDING',
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "nextAttemptAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "referenceId" TEXT,
    "lastError" TEXT,
    "response" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "channel_sync_jobs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "aggregator_settlements" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "channelId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "periodFrom" DATE NOT NULL,
    "periodTo" DATE NOT NULL,
    "payoutDate" DATE NOT NULL,
    "reference" TEXT,
    "ordersCount" INTEGER NOT NULL,
    "expected" DECIMAL(14,2) NOT NULL,
    "commission" DECIMAL(14,2) NOT NULL,
    "commissionGst" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "tds" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "otherDeductions" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "otherNote" TEXT,
    "adjustments" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "payout" DECIMAL(14,2) NOT NULL,
    "difference" DECIMAL(14,2) NOT NULL,
    "status" "SettlementStatus" NOT NULL DEFAULT 'DRAFT',
    "postedAt" TIMESTAMP(3),
    "createdById" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "aggregator_settlements_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "orders_onlineOrderId_key" ON "orders"("onlineOrderId");

-- CreateIndex
CREATE INDEX "online_channels_tenantId_idx" ON "online_channels"("tenantId");

-- CreateIndex
CREATE UNIQUE INDEX "online_channels_outletId_kind_key" ON "online_channels"("outletId", "kind");

-- CreateIndex
CREATE UNIQUE INDEX "channel_credentials_webhookToken_key" ON "channel_credentials"("webhookToken");

-- CreateIndex
CREATE UNIQUE INDEX "channel_credentials_tenantId_provider_key" ON "channel_credentials"("tenantId", "provider");

-- CreateIndex
CREATE UNIQUE INDEX "online_orders_orderId_key" ON "online_orders"("orderId");

-- CreateIndex
CREATE UNIQUE INDEX "online_orders_publicToken_key" ON "online_orders"("publicToken");

-- CreateIndex
CREATE INDEX "online_orders_outletId_status_idx" ON "online_orders"("outletId", "status");

-- CreateIndex
CREATE INDEX "online_orders_outletId_createdAt_idx" ON "online_orders"("outletId", "createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "online_orders_channelId_externalId_key" ON "online_orders"("channelId", "externalId");

-- CreateIndex
CREATE INDEX "online_order_events_onlineOrderId_createdAt_idx" ON "online_order_events"("onlineOrderId", "createdAt");

-- CreateIndex
CREATE INDEX "channel_sync_jobs_status_nextAttemptAt_idx" ON "channel_sync_jobs"("status", "nextAttemptAt");

-- CreateIndex
CREATE INDEX "channel_sync_jobs_channelId_createdAt_idx" ON "channel_sync_jobs"("channelId", "createdAt");

-- CreateIndex
CREATE INDEX "channel_sync_jobs_referenceId_idx" ON "channel_sync_jobs"("referenceId");

-- CreateIndex
CREATE INDEX "aggregator_settlements_channelId_periodFrom_idx" ON "aggregator_settlements"("channelId", "periodFrom");

-- CreateIndex
CREATE UNIQUE INDEX "aggregator_settlements_tenantId_number_key" ON "aggregator_settlements"("tenantId", "number");

-- AddForeignKey
ALTER TABLE "online_order_events" ADD CONSTRAINT "online_order_events_onlineOrderId_fkey" FOREIGN KEY ("onlineOrderId") REFERENCES "online_orders"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- ---------------------------------------------------------------------------------------------------------
-- Data: every active non-liquor product with a category and a price above 0 is listed for delivery (channels
-- themselves start disabled and unpublished). Liquor = the product's tax class, else its category's, is liquor.
-- ---------------------------------------------------------------------------------------------------------
UPDATE "products" p
SET "channels" = array_append(p."channels", 'DELIVERY')
WHERE p."isActive" = true
  AND p."deletedAt" IS NULL
  AND p."categoryId" IS NOT NULL
  AND p."price" > 0
  AND NOT ('DELIVERY' = ANY (p."channels"))
  AND NOT EXISTS (
    SELECT 1
    FROM "categories" c
    LEFT JOIN "tax_classes" tc ON tc."id" = COALESCE(p."taxClassId", c."taxClassId")
    WHERE c."id" = p."categoryId" AND tc."isLiquor" = true
  );

-- ---------------------------------------------------------------------------------------------------------
-- Permissions (PLAN 3, N-A). sortOrder 38-40 follow the Phase 9 keys.
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO "permissions" ("key", "group", "label", "description", "limitUnit", "sortOrder") VALUES
  ('online.orders', 'Sales', 'Online orders (Swiggy, Zomato, own)', NULL, NULL, 38),
  ('online.manage', 'Admin', 'Online channels, menu & sync', NULL, NULL, 39),
  ('online.settlements', 'People & money', 'Aggregator settlements', NULL, NULL, 40)
ON CONFLICT DO NOTHING;

INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT p."id", v."permissionKey", v."level"::"AccessLevel", NULL::DECIMAL(12,2)
FROM "personas" p
JOIN (VALUES
  ('admin', 'online.orders', 'EDIT'),
  ('admin', 'online.manage', 'EDIT'),
  ('admin', 'online.settlements', 'EDIT'),
  ('manager', 'online.orders', 'EDIT'),
  ('manager', 'online.manage', 'EDIT'),
  ('manager', 'online.settlements', 'VIEW'),
  ('outletadmin', 'online.orders', 'EDIT'),
  ('outletadmin', 'online.manage', 'EDIT'),
  ('cashier', 'online.orders', 'EDIT'),
  ('captain', 'online.orders', 'VIEW'),
  ('chef', 'online.orders', 'VIEW'),
  ('bartender', 'online.orders', 'VIEW'),
  ('accountant', 'online.settlements', 'EDIT')
) AS v("personaKey", "permissionKey", "level") ON v."personaKey" = p."key"
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------------------------------------
-- Chart additions for tenants that already have a chart (same rules as Phase 9: skip a tenant that has the
-- systemKey; a taken code moves to the next free code in the same hundred, reported as a NOTICE).
-- ---------------------------------------------------------------------------------------------------------
DO $$
DECLARE
  d RECORD;
  t RECORD;
  v_parent TEXT;
  v_cand INT;
  v_max INT;
BEGIN
  FOR d IN
    SELECT * FROM (VALUES
      ('1080', 'Aggregator receivable', 'ASSET', 'AGGREGATOR_RECEIVABLE', '1000'),
      ('1210', 'TDS receivable', 'ASSET', 'TDS_RECEIVABLE', '1000'),
      ('4910', 'Delivery & packaging charges', 'INCOME', 'DELIVERY_CHARGES', '4000'),
      ('6140', 'Aggregator commission', 'EXPENSE', 'EXP_AGGREGATOR_COMMISSION', '6000'),
      ('6150', 'Aggregator other deductions', 'EXPENSE', 'EXP_AGGREGATOR_OTHER', '6000')
    ) AS x(acct_code, acct_name, acct_type, sys_key, parent_code)
  LOOP
    FOR t IN SELECT DISTINCT "tenantId" FROM "ledger_accounts" LOOP
      CONTINUE WHEN EXISTS (SELECT 1 FROM "ledger_accounts" a WHERE a."tenantId" = t."tenantId" AND a."systemKey" = d.sys_key);

      SELECT a."id" INTO v_parent FROM "ledger_accounts" a
      WHERE a."tenantId" = t."tenantId" AND a."code" = d.parent_code AND a."isGroup" = true;
      CONTINUE WHEN v_parent IS NULL;

      v_cand := d.acct_code::INT;
      v_max := (v_cand / 100) * 100 + 99;
      WHILE v_cand <= v_max AND EXISTS (SELECT 1 FROM "ledger_accounts" a WHERE a."tenantId" = t."tenantId" AND a."code" = v_cand::TEXT) LOOP
        v_cand := v_cand + 1;
      END LOOP;
      IF v_cand > v_max THEN
        RAISE NOTICE 'tenant %: no free code for % (%), skipped', t."tenantId", d.acct_code, d.sys_key;
        CONTINUE;
      END IF;
      IF v_cand <> d.acct_code::INT THEN
        RAISE NOTICE 'tenant %: code % taken, % (%) created as %', t."tenantId", d.acct_code, d.acct_name, d.sys_key, v_cand;
      END IF;

      INSERT INTO "ledger_accounts" ("id", "tenantId", "code", "name", "type", "parentId", "isGroup", "systemKey", "active", "createdAt", "updatedAt")
      VALUES (gen_random_uuid()::text, t."tenantId", v_cand::TEXT, d.acct_name, d.acct_type::"AccountType", v_parent, false, d.sys_key, true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP);
    END LOOP;
  END LOOP;
END $$;
