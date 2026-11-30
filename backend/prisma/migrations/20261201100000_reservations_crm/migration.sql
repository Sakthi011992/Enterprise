-- Phase 6: CRM & loyalty, reservations (docs/phase-6/PLAN.md 2.1)

-- CreateEnum
CREATE TYPE "CustomerSource" AS ENUM ('STAFF', 'POS', 'RESERVATION', 'QUEUE', 'IMPORT', 'GUEST_QR');

-- CreateEnum
CREATE TYPE "LoyaltyEntryType" AS ENUM ('EARN', 'REDEEM', 'ADJUST', 'REVERSE');

-- CreateEnum
CREATE TYPE "ReservationStatus" AS ENUM ('UNCONFIRMED', 'CONFIRMED', 'SEATED', 'COMPLETED', 'CANCELLED', 'NO_SHOW');

-- CreateEnum
CREATE TYPE "ReservationSource" AS ENUM ('HOST', 'PHONE', 'ONLINE');

-- CreateEnum
CREATE TYPE "DepositStatus" AS ENUM ('NONE', 'REQUIRED', 'PAID', 'APPLIED', 'REFUNDED', 'FORFEITED');

-- AlterEnum (new values are not used in this migration)
ALTER TYPE "PaymentMethod" ADD VALUE 'LOYALTY';

-- AlterEnum
ALTER TYPE "QueueMessageKind" ADD VALUE 'RES_CONFIRMED';
ALTER TYPE "QueueMessageKind" ADD VALUE 'RES_REMINDER';
ALTER TYPE "QueueMessageKind" ADD VALUE 'RES_CANCELLED';
ALTER TYPE "QueueMessageKind" ADD VALUE 'RES_NO_SHOW';
ALTER TYPE "QueueMessageKind" ADD VALUE 'RES_CONFIRM_ACK';

-- AlterTable
ALTER TABLE "orders" ADD COLUMN     "customerId" TEXT;

-- AlterTable
ALTER TABLE "queue_messages" ADD COLUMN     "reservationId" TEXT;

-- CreateTable
CREATE TABLE "customers" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "phoneE164" TEXT,
    "phoneHash" TEXT,
    "email" TEXT,
    "birthday" DATE,
    "notes" TEXT,
    "tierKey" TEXT NOT NULL DEFAULT 'MEMBER',
    "pointsBalance" INTEGER NOT NULL DEFAULT 0,
    "visits" INTEGER NOT NULL DEFAULT 0,
    "lifetimeSpend" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "lastVisitAt" TIMESTAMP(3),
    "consentWhatsapp" BOOLEAN NOT NULL DEFAULT false,
    "consentSms" BOOLEAN NOT NULL DEFAULT false,
    "consentEmail" BOOLEAN NOT NULL DEFAULT false,
    "consentUpdatedAt" TIMESTAMP(3),
    "source" "CustomerSource" NOT NULL DEFAULT 'STAFF',
    "erasedAt" TIMESTAMP(3),
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "customers_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "loyalty_entries" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "customerId" TEXT NOT NULL,
    "type" "LoyaltyEntryType" NOT NULL,
    "points" INTEGER NOT NULL,
    "orderId" TEXT,
    "paymentId" TEXT,
    "reason" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "loyalty_entries_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "reservations" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "customerId" TEXT,
    "publicToken" TEXT NOT NULL,
    "guestName" TEXT NOT NULL,
    "phoneE164" TEXT,
    "phoneHash" TEXT,
    "whatsappConsent" BOOLEAN NOT NULL DEFAULT false,
    "partySize" INTEGER NOT NULL,
    "startAt" TIMESTAMP(3) NOT NULL,
    "endAt" TIMESTAMP(3) NOT NULL,
    "areaId" TEXT,
    "occasion" TEXT,
    "notes" TEXT,
    "status" "ReservationStatus" NOT NULL DEFAULT 'CONFIRMED',
    "source" "ReservationSource" NOT NULL DEFAULT 'HOST',
    "depositStatus" "DepositStatus" NOT NULL DEFAULT 'NONE',
    "depositAmount" DECIMAL(12,2),
    "depositMethod" "PaymentMethod",
    "depositReference" TEXT,
    "depositOrderId" TEXT,
    "confirmedAt" TIMESTAMP(3),
    "reminderSentAt" TIMESTAMP(3),
    "holdAlertedAt" TIMESTAMP(3),
    "lastReply" TEXT,
    "seatedAt" TIMESTAMP(3),
    "closedAt" TIMESTAMP(3),
    "closedReason" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "reservations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "reservation_tables" (
    "reservationId" TEXT NOT NULL,
    "tableId" TEXT NOT NULL,

    CONSTRAINT "reservation_tables_pkey" PRIMARY KEY ("reservationId","tableId")
);

-- CreateTable
CREATE TABLE "crm_configs" (
    "tenantId" TEXT NOT NULL,
    "config" JSONB NOT NULL,
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "crm_configs_pkey" PRIMARY KEY ("tenantId")
);

-- CreateTable
CREATE TABLE "reservation_configs" (
    "outletId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "config" JSONB NOT NULL,
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "reservation_configs_pkey" PRIMARY KEY ("outletId")
);

-- CreateIndex
CREATE INDEX "customers_tenantId_lastVisitAt_idx" ON "customers"("tenantId", "lastVisitAt");

-- CreateIndex
CREATE INDEX "customers_tenantId_tierKey_idx" ON "customers"("tenantId", "tierKey");

-- CreateIndex
CREATE UNIQUE INDEX "customers_tenantId_phoneHash_key" ON "customers"("tenantId", "phoneHash");

-- CreateIndex
CREATE INDEX "loyalty_entries_customerId_createdAt_idx" ON "loyalty_entries"("customerId", "createdAt");

-- CreateIndex
CREATE INDEX "loyalty_entries_orderId_idx" ON "loyalty_entries"("orderId");

-- CreateIndex
CREATE UNIQUE INDEX "reservations_publicToken_key" ON "reservations"("publicToken");

-- CreateIndex
CREATE INDEX "reservations_outletId_startAt_idx" ON "reservations"("outletId", "startAt");

-- CreateIndex
CREATE INDEX "reservations_outletId_status_idx" ON "reservations"("outletId", "status");

-- CreateIndex
CREATE INDEX "reservations_phoneHash_idx" ON "reservations"("phoneHash");

-- CreateIndex
CREATE INDEX "reservations_tenantId_idx" ON "reservations"("tenantId");

-- CreateIndex
CREATE INDEX "reservation_tables_tableId_idx" ON "reservation_tables"("tableId");

-- CreateIndex
CREATE INDEX "orders_customerId_idx" ON "orders"("customerId");

-- CreateIndex
CREATE INDEX "queue_messages_reservationId_idx" ON "queue_messages"("reservationId");

-- AddForeignKey
ALTER TABLE "orders" ADD CONSTRAINT "orders_customerId_fkey" FOREIGN KEY ("customerId") REFERENCES "customers"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "loyalty_entries" ADD CONSTRAINT "loyalty_entries_customerId_fkey" FOREIGN KEY ("customerId") REFERENCES "customers"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservations" ADD CONSTRAINT "reservations_customerId_fkey" FOREIGN KEY ("customerId") REFERENCES "customers"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservation_tables" ADD CONSTRAINT "reservation_tables_reservationId_fkey" FOREIGN KEY ("reservationId") REFERENCES "reservations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Permissions crm.customers, crm.loyalty, reservations (PLAN.md 2.1): they sit right after
-- guests.orders.confirm (sortOrder 13); everything after moves down by 3.
UPDATE "permissions" SET "sortOrder" = "sortOrder" + 3 WHERE "sortOrder" >= 14;

INSERT INTO "permissions" ("key", "group", "label", "description", "limitUnit", "sortOrder") VALUES
  ('crm.customers', 'Guests & displays', 'Customers & loyalty', NULL, NULL, 14),
  ('crm.loyalty', 'Guests & displays', 'Adjust points & loyalty rules', NULL, NULL, 15),
  ('reservations', 'Guests & displays', 'Reservations', NULL, NULL, 16)
ON CONFLICT DO NOTHING;

-- Default grants for every existing tenant's personas (NONE grants are simply absent).
INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT p."id", v."permissionKey", v."level"::"AccessLevel", NULL::DECIMAL(12,2)
FROM "personas" p
JOIN (VALUES
  ('admin', 'crm.customers', 'EDIT'),
  ('admin', 'crm.loyalty', 'EDIT'),
  ('admin', 'reservations', 'EDIT'),
  ('manager', 'crm.customers', 'EDIT'),
  ('manager', 'crm.loyalty', 'EDIT'),
  ('manager', 'reservations', 'EDIT'),
  ('cashier', 'crm.customers', 'EDIT'),
  ('cashier', 'crm.loyalty', 'VIEW'),
  ('cashier', 'reservations', 'EDIT'),
  ('captain', 'crm.customers', 'EDIT'),
  ('captain', 'crm.loyalty', 'VIEW'),
  ('captain', 'reservations', 'EDIT'),
  ('waiter', 'crm.customers', 'VIEW'),
  ('waiter', 'reservations', 'VIEW'),
  ('bartender', 'crm.customers', 'VIEW'),
  ('bartender', 'reservations', 'VIEW')
) AS v("personaKey", "permissionKey", "level") ON v."personaKey" = p."key"
ON CONFLICT DO NOTHING;
