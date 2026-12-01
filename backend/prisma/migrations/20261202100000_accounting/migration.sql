-- Phase 7: accounting (docs/phase-7/PLAN.md 2.1)

-- CreateEnum
CREATE TYPE "AccountType" AS ENUM ('ASSET', 'LIABILITY', 'EQUITY', 'INCOME', 'EXPENSE');

-- CreateEnum
CREATE TYPE "JournalSource" AS ENUM ('MANUAL', 'DAY_CLOSE', 'COGS', 'WASTAGE', 'BILL', 'DEBIT_NOTE', 'VENDOR_PAYMENT', 'EXPENSE', 'CASH_MOVEMENT', 'HOUSE_SETTLEMENT', 'BANK_MATCH', 'OPENING');

-- CreateEnum
CREATE TYPE "BillStatus" AS ENUM ('OPEN', 'PARTLY_PAID', 'PAID', 'CANCELLED');

-- CreateEnum
CREATE TYPE "CashMovementType" AS ENUM ('PAID_IN', 'PAID_OUT');

-- CreateEnum
CREATE TYPE "BankLineStatus" AS ENUM ('UNMATCHED', 'MATCHED', 'IGNORED');

-- AlterEnum (the new value is not used in this migration)
ALTER TYPE "PaymentMethod" ADD VALUE 'HOUSE_ACCOUNT';

-- AlterTable
ALTER TABLE "customers" ADD COLUMN     "houseAccountEnabled" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "creditLimit" DECIMAL(14,2),
ADD COLUMN     "houseBalance" DECIMAL(14,2) NOT NULL DEFAULT 0;

-- AlterTable
ALTER TABLE "day_closes" ADD COLUMN     "denominations" JSONB,
ADD COLUMN     "openingFloat" DECIMAL(12,2),
ADD COLUMN     "differenceReason" TEXT,
ADD COLUMN     "lockedAt" TIMESTAMP(3),
ADD COLUMN     "lockedById" TEXT,
ADD COLUMN     "journalId" TEXT;

-- CreateTable
CREATE TABLE "ledger_accounts" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "type" "AccountType" NOT NULL,
    "parentId" TEXT,
    "isGroup" BOOLEAN NOT NULL DEFAULT false,
    "systemKey" TEXT,
    "tallyName" TEXT,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ledger_accounts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "journal_entries" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT,
    "number" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "source" "JournalSource" NOT NULL,
    "sourceId" TEXT,
    "narration" TEXT NOT NULL,
    "reversalOfId" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "journal_entries_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "journal_lines" (
    "id" TEXT NOT NULL,
    "entryId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "accountId" TEXT NOT NULL,
    "debit" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "credit" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "partyType" TEXT,
    "partyId" TEXT,
    "memo" TEXT,
    "bankLineId" TEXT,

    CONSTRAINT "journal_lines_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "vendor_bills" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "vendorId" TEXT NOT NULL,
    "grnId" TEXT,
    "vendorInvoiceNo" TEXT,
    "billDate" DATE NOT NULL,
    "dueDate" DATE NOT NULL,
    "taxableValue" DECIMAL(14,2) NOT NULL,
    "gstAmount" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "total" DECIMAL(14,2) NOT NULL,
    "debitNotes" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "paid" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "status" "BillStatus" NOT NULL DEFAULT 'OPEN',
    "notes" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "vendor_bills_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "vendor_payments" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "vendorId" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "amount" DECIMAL(14,2) NOT NULL,
    "paidFrom" TEXT NOT NULL,
    "mode" TEXT NOT NULL,
    "reference" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "vendor_payments_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "vendor_payment_allocations" (
    "paymentId" TEXT NOT NULL,
    "billId" TEXT NOT NULL,
    "amount" DECIMAL(14,2) NOT NULL,

    CONSTRAINT "vendor_payment_allocations_pkey" PRIMARY KEY ("paymentId","billId")
);

-- CreateTable
CREATE TABLE "expenses" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "category" TEXT NOT NULL,
    "paidTo" TEXT NOT NULL,
    "amount" DECIMAL(14,2) NOT NULL,
    "gstAmount" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "paidFrom" TEXT NOT NULL,
    "reference" TEXT,
    "receiptUrl" TEXT,
    "notes" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "deletedAt" TIMESTAMP(3),

    CONSTRAINT "expenses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "cash_movements" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "businessDate" DATE NOT NULL,
    "type" "CashMovementType" NOT NULL,
    "amount" DECIMAL(12,2) NOT NULL,
    "reason" TEXT NOT NULL,
    "counterKey" TEXT,
    "refType" TEXT,
    "refId" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "cash_movements_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "house_account_entries" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "customerId" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "kind" TEXT NOT NULL,
    "amount" DECIMAL(14,2) NOT NULL,
    "orderId" TEXT,
    "paymentId" TEXT,
    "mode" TEXT,
    "reference" TEXT,
    "createdById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "house_account_entries_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "bank_statement_lines" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "importId" TEXT NOT NULL,
    "accountKey" TEXT NOT NULL DEFAULT 'BANK',
    "date" DATE NOT NULL,
    "description" TEXT NOT NULL,
    "reference" TEXT,
    "debit" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "credit" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "balance" DECIMAL(14,2),
    "status" "BankLineStatus" NOT NULL DEFAULT 'UNMATCHED',
    "hash" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "bank_statement_lines_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "accounting_configs" (
    "tenantId" TEXT NOT NULL,
    "config" JSONB NOT NULL,
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "accounting_configs_pkey" PRIMARY KEY ("tenantId")
);

-- CreateIndex
CREATE INDEX "ledger_accounts_tenantId_type_idx" ON "ledger_accounts"("tenantId", "type");

-- CreateIndex
CREATE UNIQUE INDEX "ledger_accounts_tenantId_code_key" ON "ledger_accounts"("tenantId", "code");

-- CreateIndex
CREATE UNIQUE INDEX "ledger_accounts_tenantId_systemKey_key" ON "ledger_accounts"("tenantId", "systemKey");

-- CreateIndex
CREATE INDEX "journal_entries_tenantId_date_idx" ON "journal_entries"("tenantId", "date");

-- CreateIndex
CREATE UNIQUE INDEX "journal_entries_tenantId_number_key" ON "journal_entries"("tenantId", "number");

-- CreateIndex
CREATE UNIQUE INDEX "journal_entries_tenantId_source_sourceId_key" ON "journal_entries"("tenantId", "source", "sourceId");

-- CreateIndex
CREATE INDEX "journal_lines_tenantId_accountId_idx" ON "journal_lines"("tenantId", "accountId");

-- CreateIndex
CREATE INDEX "journal_lines_entryId_idx" ON "journal_lines"("entryId");

-- CreateIndex
CREATE INDEX "journal_lines_partyType_partyId_idx" ON "journal_lines"("partyType", "partyId");

-- CreateIndex
CREATE UNIQUE INDEX "vendor_bills_grnId_key" ON "vendor_bills"("grnId");

-- CreateIndex
CREATE INDEX "vendor_bills_tenantId_vendorId_status_idx" ON "vendor_bills"("tenantId", "vendorId", "status");

-- CreateIndex
CREATE INDEX "vendor_bills_tenantId_dueDate_idx" ON "vendor_bills"("tenantId", "dueDate");

-- CreateIndex
CREATE UNIQUE INDEX "vendor_bills_tenantId_number_key" ON "vendor_bills"("tenantId", "number");

-- CreateIndex
CREATE UNIQUE INDEX "vendor_payments_tenantId_number_key" ON "vendor_payments"("tenantId", "number");

-- CreateIndex
CREATE INDEX "expenses_tenantId_outletId_date_idx" ON "expenses"("tenantId", "outletId", "date");

-- CreateIndex
CREATE INDEX "cash_movements_outletId_businessDate_idx" ON "cash_movements"("outletId", "businessDate");

-- CreateIndex
CREATE INDEX "house_account_entries_tenantId_customerId_date_idx" ON "house_account_entries"("tenantId", "customerId", "date");

-- CreateIndex
CREATE INDEX "bank_statement_lines_tenantId_status_date_idx" ON "bank_statement_lines"("tenantId", "status", "date");

-- CreateIndex
CREATE UNIQUE INDEX "bank_statement_lines_tenantId_hash_key" ON "bank_statement_lines"("tenantId", "hash");

-- AddForeignKey
ALTER TABLE "journal_lines" ADD CONSTRAINT "journal_lines_entryId_fkey" FOREIGN KEY ("entryId") REFERENCES "journal_entries"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "vendor_payment_allocations" ADD CONSTRAINT "vendor_payment_allocations_paymentId_fkey" FOREIGN KEY ("paymentId") REFERENCES "vendor_payments"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "vendor_payment_allocations" ADD CONSTRAINT "vendor_payment_allocations_billId_fkey" FOREIGN KEY ("billId") REFERENCES "vendor_bills"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- Permissions accounting.* (PLAN.md 2.1): they sit right after reservations (sortOrder 16);
-- everything after moves down by 5.
UPDATE "permissions" SET "sortOrder" = "sortOrder" + 5 WHERE "sortOrder" >= 17;

INSERT INTO "permissions" ("key", "group", "label", "description", "limitUnit", "sortOrder") VALUES
  ('accounting.view', 'People & money', 'Accounting', NULL, NULL, 17),
  ('accounting.expenses', 'People & money', 'Expenses & cash movements', NULL, NULL, 18),
  ('accounting.payables', 'People & money', 'Vendor bills & payments', NULL, NULL, 19),
  ('accounting.receivables', 'People & money', 'House accounts', NULL, NULL, 20),
  ('accounting.ledger', 'People & money', 'Ledger, journals, bank & export', NULL, NULL, 21)
ON CONFLICT DO NOTHING;

-- New persona "accountant" for every existing tenant (idempotent on the (tenantId, key) unique index).
INSERT INTO "personas" ("id", "tenantId", "key", "name", "description", "homeRoute", "loginMethod", "isSystem", "createdAt", "updatedAt")
SELECT gen_random_uuid()::text, t."id", 'accountant', 'Accountant', NULL::TEXT, '/accounting', 'PASSWORD'::"PersonaLoginMethod", false, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
FROM "tenants" t
ON CONFLICT ("tenantId", "key") DO NOTHING;

-- Default grants for every existing tenant's personas (NONE grants are simply absent).
INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT p."id", v."permissionKey", v."level"::"AccessLevel", NULL::DECIMAL(12,2)
FROM "personas" p
JOIN (VALUES
  ('admin', 'accounting.view', 'EDIT'),
  ('admin', 'accounting.expenses', 'EDIT'),
  ('admin', 'accounting.payables', 'EDIT'),
  ('admin', 'accounting.receivables', 'EDIT'),
  ('admin', 'accounting.ledger', 'EDIT'),
  ('manager', 'accounting.view', 'EDIT'),
  ('manager', 'accounting.expenses', 'EDIT'),
  ('manager', 'accounting.payables', 'EDIT'),
  ('manager', 'accounting.receivables', 'EDIT'),
  ('manager', 'accounting.ledger', 'EDIT'),
  ('accountant', 'accounting.view', 'EDIT'),
  ('accountant', 'accounting.expenses', 'EDIT'),
  ('accountant', 'accounting.payables', 'EDIT'),
  ('accountant', 'accounting.receivables', 'EDIT'),
  ('accountant', 'accounting.ledger', 'EDIT'),
  ('accountant', 'reports.view', 'VIEW'),
  ('accountant', 'stock.purchaseOrders', 'VIEW'),
  ('accountant', 'crm.customers', 'VIEW'),
  ('cashier', 'accounting.view', 'VIEW'),
  ('cashier', 'accounting.expenses', 'LIMITED'),
  ('cashier', 'accounting.receivables', 'LIMITED'),
  ('storekeeper', 'accounting.view', 'VIEW'),
  ('storekeeper', 'accounting.payables', 'VIEW')
) AS v("personaKey", "permissionKey", "level") ON v."personaKey" = p."key"
ON CONFLICT DO NOTHING;
