-- Phase 5: walk-in queue and tokens (docs/phase-5/PLAN.md 2.1)

-- CreateEnum
CREATE TYPE "QueueStatus" AS ENUM ('WAITING', 'ON_HOLD', 'CALLED', 'SEATED', 'CANCELLED', 'NO_SHOW');

-- CreateEnum
CREATE TYPE "QueueSource" AS ENUM ('HOST', 'SELF');

-- CreateEnum
CREATE TYPE "QueueMessageKind" AS ENUM ('TOKEN_CREATED', 'CALLED', 'GRACE_EXTENDED', 'GRACE_REFUSED', 'NO_SHOW', 'CANCELLED', 'STATUS', 'HELP');

-- CreateEnum
CREATE TYPE "QueueMessageChannel" AS ENUM ('WHATSAPP', 'SMS');

-- CreateEnum
CREATE TYPE "QueueMessageStatus" AS ENUM ('QUEUED', 'SENT', 'DELIVERED', 'READ', 'FAILED');

-- CreateTable
CREATE TABLE "queue_entries" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "businessDate" DATE NOT NULL,
    "token" TEXT NOT NULL,
    "publicToken" TEXT NOT NULL,
    "guestName" TEXT NOT NULL,
    "phoneE164" TEXT,
    "phoneHash" TEXT,
    "partySize" INTEGER NOT NULL,
    "areaId" TEXT,
    "notes" TEXT,
    "whatsappConsent" BOOLEAN NOT NULL DEFAULT false,
    "source" "QueueSource" NOT NULL DEFAULT 'HOST',
    "status" "QueueStatus" NOT NULL DEFAULT 'WAITING',
    "quotedMinutes" INTEGER NOT NULL,
    "callCount" INTEGER NOT NULL DEFAULT 0,
    "calledAt" TIMESTAMP(3),
    "graceUntil" TIMESTAMP(3),
    "graceExtended" BOOLEAN NOT NULL DEFAULT false,
    "graceAlertedAt" TIMESTAMP(3),
    "lastReply" TEXT,
    "tableId" TEXT,
    "tabId" TEXT,
    "closedReason" TEXT,
    "seatedAt" TIMESTAMP(3),
    "closedAt" TIMESTAMP(3),
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "queue_entries_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "queue_messages" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "entryId" TEXT,
    "direction" TEXT NOT NULL,
    "channel" "QueueMessageChannel" NOT NULL DEFAULT 'WHATSAPP',
    "kind" "QueueMessageKind",
    "toE164" TEXT,
    "body" TEXT NOT NULL,
    "locale" TEXT NOT NULL DEFAULT 'en',
    "status" "QueueMessageStatus" NOT NULL DEFAULT 'QUEUED',
    "providerId" TEXT,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "error" TEXT,
    "nextAttemptAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "queue_messages_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "queue_configs" (
    "outletId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "config" JSONB NOT NULL,
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "queue_configs_pkey" PRIMARY KEY ("outletId")
);

-- CreateIndex
CREATE UNIQUE INDEX "queue_entries_publicToken_key" ON "queue_entries"("publicToken");

-- CreateIndex
CREATE INDEX "queue_entries_outletId_status_idx" ON "queue_entries"("outletId", "status");

-- CreateIndex
CREATE INDEX "queue_entries_phoneHash_idx" ON "queue_entries"("phoneHash");

-- CreateIndex
CREATE INDEX "queue_entries_tenantId_idx" ON "queue_entries"("tenantId");

-- CreateIndex
CREATE UNIQUE INDEX "queue_entries_outletId_businessDate_token_key" ON "queue_entries"("outletId", "businessDate", "token");

-- CreateIndex
CREATE INDEX "queue_messages_status_nextAttemptAt_idx" ON "queue_messages"("status", "nextAttemptAt");

-- CreateIndex
CREATE INDEX "queue_messages_providerId_idx" ON "queue_messages"("providerId");

-- CreateIndex
CREATE INDEX "queue_messages_tenantId_entryId_idx" ON "queue_messages"("tenantId", "entryId");

-- AddForeignKey
ALTER TABLE "queue_messages" ADD CONSTRAINT "queue_messages_entryId_fkey" FOREIGN KEY ("entryId") REFERENCES "queue_entries"("id") ON DELETE SET NULL ON UPDATE CASCADE;
