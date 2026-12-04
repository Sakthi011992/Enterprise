-- AlterEnum
ALTER TYPE "QueueMessageKind" ADD VALUE 'STAFF_ROSTER';

-- AlterEnum
ALTER TYPE "JournalSource" ADD VALUE 'TIP_PAYOUT';

-- CreateEnum
CREATE TYPE "ShiftStatus" AS ENUM ('DRAFT', 'PUBLISHED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "AttendanceEventType" AS ENUM ('CLOCK_IN', 'BREAK_START', 'BREAK_END', 'CLOCK_OUT');

-- CreateEnum
CREATE TYPE "LeaveStatus" AS ENUM ('PENDING', 'APPROVED', 'DECLINED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "SwapStatus" AS ENUM ('OFFERED', 'ACCEPTED', 'APPROVED', 'DECLINED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "TipSplitMethod" AS ENUM ('HOURS_X_POINTS', 'EQUAL', 'HOURS');

-- CreateEnum
CREATE TYPE "TipPoolStatus" AS ENUM ('DRAFT', 'LOCKED');

-- CreateTable
CREATE TABLE "staff_profiles" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "roleKey" TEXT NOT NULL,
    "designation" TEXT,
    "defaultStationId" TEXT,
    "hourlyCost" DECIMAL(10,2),
    "maxWeeklyHours" INTEGER NOT NULL DEFAULT 48,
    "joinedOn" DATE,
    "whatsappConsent" BOOLEAN NOT NULL DEFAULT false,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "staff_profiles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "stations" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "active" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "stations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "shift_templates" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "startTime" TEXT NOT NULL,
    "endTime" TEXT NOT NULL,
    "breakMinutes" INTEGER NOT NULL DEFAULT 30,
    "color" TEXT,
    "active" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "shift_templates_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "shifts" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "staffId" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "startAt" TIMESTAMP(3) NOT NULL,
    "endAt" TIMESTAMP(3) NOT NULL,
    "templateId" TEXT,
    "stationId" TEXT,
    "breakMinutes" INTEGER NOT NULL DEFAULT 30,
    "note" TEXT,
    "status" "ShiftStatus" NOT NULL DEFAULT 'DRAFT',
    "publishedAt" TIMESTAMP(3),
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "shifts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "attendance_events" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "staffId" TEXT NOT NULL,
    "shiftId" TEXT,
    "type" "AttendanceEventType" NOT NULL,
    "at" TIMESTAMP(3) NOT NULL,
    "source" TEXT NOT NULL,
    "deviceId" TEXT,
    "editedById" TEXT,
    "editReason" TEXT,
    "voidedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "attendance_events_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "leave_requests" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "staffId" TEXT NOT NULL,
    "typeKey" TEXT NOT NULL,
    "fromDate" DATE NOT NULL,
    "toDate" DATE NOT NULL,
    "days" DECIMAL(4,1) NOT NULL,
    "reason" TEXT,
    "status" "LeaveStatus" NOT NULL DEFAULT 'PENDING',
    "decidedById" TEXT,
    "decidedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "leave_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "leave_balances" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "staffId" TEXT NOT NULL,
    "typeKey" TEXT NOT NULL,
    "year" INTEGER NOT NULL,
    "entitled" DECIMAL(5,1) NOT NULL,
    "adjusted" DECIMAL(5,1) NOT NULL DEFAULT 0,

    CONSTRAINT "leave_balances_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "shift_swaps" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "shiftId" TEXT NOT NULL,
    "fromStaffId" TEXT NOT NULL,
    "toStaffId" TEXT NOT NULL,
    "status" "SwapStatus" NOT NULL DEFAULT 'OFFERED',
    "note" TEXT,
    "decidedById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "shift_swaps_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tip_pools" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "weekStart" DATE NOT NULL,
    "tips" DECIMAL(12,2) NOT NULL,
    "serviceCharge" DECIMAL(12,2) NOT NULL,
    "houseShare" DECIMAL(12,2) NOT NULL,
    "pool" DECIMAL(12,2) NOT NULL,
    "method" "TipSplitMethod" NOT NULL DEFAULT 'HOURS_X_POINTS',
    "status" "TipPoolStatus" NOT NULL DEFAULT 'DRAFT',
    "journalId" TEXT,
    "lockedById" TEXT,
    "lockedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "tip_pools_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tip_pool_lines" (
    "id" TEXT NOT NULL,
    "poolId" TEXT NOT NULL,
    "staffId" TEXT NOT NULL,
    "points" DECIMAL(4,2) NOT NULL,
    "hours" DECIMAL(6,2) NOT NULL,
    "share" DECIMAL(7,4) NOT NULL,
    "amount" DECIMAL(12,2) NOT NULL,
    "adjustment" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "adjustNote" TEXT,

    CONSTRAINT "tip_pool_lines_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "hr_configs" (
    "outletId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "config" JSONB NOT NULL,
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "hr_configs_pkey" PRIMARY KEY ("outletId")
);

-- CreateIndex
CREATE UNIQUE INDEX "staff_profiles_outletId_userId_key" ON "staff_profiles"("outletId", "userId");

-- CreateIndex
CREATE INDEX "staff_profiles_tenantId_idx" ON "staff_profiles"("tenantId");

-- CreateIndex
CREATE UNIQUE INDEX "stations_outletId_name_key" ON "stations"("outletId", "name");

-- CreateIndex
CREATE UNIQUE INDEX "shift_templates_outletId_name_key" ON "shift_templates"("outletId", "name");

-- CreateIndex
CREATE INDEX "shifts_outletId_date_idx" ON "shifts"("outletId", "date");

-- CreateIndex
CREATE INDEX "shifts_staffId_date_idx" ON "shifts"("staffId", "date");

-- CreateIndex
CREATE INDEX "attendance_events_outletId_at_idx" ON "attendance_events"("outletId", "at");

-- CreateIndex
CREATE INDEX "attendance_events_staffId_at_idx" ON "attendance_events"("staffId", "at");

-- CreateIndex
CREATE INDEX "leave_requests_outletId_status_idx" ON "leave_requests"("outletId", "status");

-- CreateIndex
CREATE INDEX "leave_requests_staffId_fromDate_idx" ON "leave_requests"("staffId", "fromDate");

-- CreateIndex
CREATE UNIQUE INDEX "leave_balances_staffId_typeKey_year_key" ON "leave_balances"("staffId", "typeKey", "year");

-- CreateIndex
CREATE INDEX "shift_swaps_outletId_status_idx" ON "shift_swaps"("outletId", "status");

-- CreateIndex
CREATE UNIQUE INDEX "tip_pools_outletId_weekStart_key" ON "tip_pools"("outletId", "weekStart");

-- CreateIndex
CREATE UNIQUE INDEX "tip_pool_lines_poolId_staffId_key" ON "tip_pool_lines"("poolId", "staffId");

-- AddForeignKey
ALTER TABLE "tip_pool_lines" ADD CONSTRAINT "tip_pool_lines_poolId_fkey" FOREIGN KEY ("poolId") REFERENCES "tip_pools"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Permissions: the five hr.* keys follow accounting.ledger (sortOrder 22-26); reports.view and admin.* move up by 5.
UPDATE "permissions" SET "sortOrder" = "sortOrder" + 5 WHERE "sortOrder" >= 22;

INSERT INTO "permissions" ("key", "group", "label", "description", "limitUnit", "sortOrder") VALUES
  ('hr.roster', 'People & money', 'Roster & shift templates', NULL, NULL, 22),
  ('hr.attendance', 'People & money', 'Attendance', NULL, NULL, 23),
  ('hr.leave', 'People & money', 'Leave', NULL, NULL, 24),
  ('hr.tips', 'People & money', 'Tips & service charge', NULL, NULL, 25),
  ('hr.payroll', 'People & money', 'Payroll export', NULL, NULL, 26)
ON CONFLICT DO NOTHING;

-- New persona "hr" for every existing tenant (idempotent on the (tenantId, key) unique index).
INSERT INTO "personas" ("id", "tenantId", "key", "name", "description", "homeRoute", "loginMethod", "isSystem", "createdAt", "updatedAt")
SELECT gen_random_uuid()::text, t."id", 'hr', 'HR', NULL::TEXT, '/staff', 'PASSWORD'::"PersonaLoginMethod", false, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
FROM "tenants" t
ON CONFLICT ("tenantId", "key") DO NOTHING;

-- Default grants for every existing tenant's personas (NONE grants are simply absent).
INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT p."id", v."permissionKey", v."level"::"AccessLevel", NULL::DECIMAL(12,2)
FROM "personas" p
JOIN (VALUES
  ('admin', 'hr.roster', 'EDIT'),
  ('admin', 'hr.attendance', 'EDIT'),
  ('admin', 'hr.leave', 'EDIT'),
  ('admin', 'hr.tips', 'EDIT'),
  ('admin', 'hr.payroll', 'EDIT'),
  ('manager', 'hr.roster', 'EDIT'),
  ('manager', 'hr.attendance', 'EDIT'),
  ('manager', 'hr.leave', 'EDIT'),
  ('manager', 'hr.tips', 'EDIT'),
  ('manager', 'hr.payroll', 'EDIT'),
  ('hr', 'hr.roster', 'EDIT'),
  ('hr', 'hr.attendance', 'EDIT'),
  ('hr', 'hr.leave', 'EDIT'),
  ('hr', 'hr.tips', 'EDIT'),
  ('hr', 'hr.payroll', 'EDIT'),
  ('hr', 'admin.users', 'VIEW'),
  ('hr', 'accounting.view', 'VIEW'),
  ('accountant', 'hr.tips', 'VIEW'),
  ('accountant', 'hr.payroll', 'EDIT')
) AS v("personaKey", "permissionKey", "level") ON v."personaKey" = p."key"
ON CONFLICT DO NOTHING;

-- Chart additions for tenants that already have a chart (those with the 2000 / 4000 groups): 2070 Payroll payable
-- under 2000, 4970 Service charge income under 4000. Skips a tenant that already has the code or the systemKey.
INSERT INTO "ledger_accounts" ("id", "tenantId", "code", "name", "type", "parentId", "isGroup", "systemKey", "active", "createdAt", "updatedAt")
SELECT gen_random_uuid()::text, g."tenantId", '2070', 'Payroll payable', 'LIABILITY'::"AccountType", g."id", false, 'PAYROLL_PAYABLE', true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
FROM "ledger_accounts" g
WHERE g."code" = '2000' AND g."isGroup" = true
  AND NOT EXISTS (SELECT 1 FROM "ledger_accounts" x WHERE x."tenantId" = g."tenantId" AND (x."code" = '2070' OR x."systemKey" = 'PAYROLL_PAYABLE'));

INSERT INTO "ledger_accounts" ("id", "tenantId", "code", "name", "type", "parentId", "isGroup", "systemKey", "active", "createdAt", "updatedAt")
SELECT gen_random_uuid()::text, g."tenantId", '4970', 'Service charge income', 'INCOME'::"AccountType", g."id", false, 'SERVICE_CHARGE_INCOME', true, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
FROM "ledger_accounts" g
WHERE g."code" = '4000' AND g."isGroup" = true
  AND NOT EXISTS (SELECT 1 FROM "ledger_accounts" x WHERE x."tenantId" = g."tenantId" AND (x."code" = '4970' OR x."systemKey" = 'SERVICE_CHARGE_INCOME'));
