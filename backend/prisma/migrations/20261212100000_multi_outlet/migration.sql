-- Phase 9 multi-outlet (docs/phase-9/PLAN.md 2.1, 2.2). Order: enums and tables first, then the data copy
-- (per-outlet 86, invoice series), then the old columns and unique indexes go, then permissions and chart.

-- AlterEnum
ALTER TYPE "StockMovementType" ADD VALUE 'PRODUCTION_IN';
ALTER TYPE "StockMovementType" ADD VALUE 'PRODUCTION_OUT';

-- AlterEnum
ALTER TYPE "JournalSource" ADD VALUE 'INTER_OUTLET';
ALTER TYPE "JournalSource" ADD VALUE 'FRANCHISE_SUPPLY';
ALTER TYPE "JournalSource" ADD VALUE 'ROYALTY';
ALTER TYPE "JournalSource" ADD VALUE 'FRANCHISE_RECEIPT';

-- CreateEnum
CREATE TYPE "OutletKind" AS ENUM ('OUTLET', 'CENTRAL_KITCHEN');

-- CreateEnum
CREATE TYPE "OutletOwnership" AS ENUM ('COMPANY_OWNED', 'FRANCHISE');

-- CreateEnum
CREATE TYPE "IndentStatus" AS ENUM ('DRAFT', 'SUBMITTED', 'ACCEPTED', 'DISPATCHED', 'RECEIVED', 'REJECTED', 'CANCELLED');

-- CreateEnum
CREATE TYPE "FranchiseStatementStatus" AS ENUM ('DRAFT', 'ISSUED', 'PAID', 'VOID');

-- AlterTable
ALTER TABLE "outlets" ADD COLUMN     "gstin" TEXT,
ADD COLUMN     "kind" "OutletKind" NOT NULL DEFAULT 'OUTLET',
ADD COLUMN     "legalName" TEXT,
ADD COLUMN     "ownership" "OutletOwnership" NOT NULL DEFAULT 'COMPANY_OWNED',
ADD COLUMN     "phone" TEXT,
ADD COLUMN     "stateCode" TEXT;

-- AlterTable
ALTER TABLE "stock_items" ADD COLUMN     "supplyGstPercent" DECIMAL(5,2);

-- AlterTable
ALTER TABLE "invoice_counters" ADD COLUMN     "seriesKey" TEXT NOT NULL DEFAULT '';

-- AlterTable
ALTER TABLE "invoices" ADD COLUMN     "seriesKey" TEXT NOT NULL DEFAULT '';

-- CreateTable
CREATE TABLE "franchise_agreements" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "franchiseeName" TEXT NOT NULL,
    "contactName" TEXT,
    "phone" TEXT,
    "email" TEXT,
    "startDate" DATE NOT NULL,
    "royaltyPercent" DECIMAL(5,2) NOT NULL,
    "marketingFeePercent" DECIMAL(5,2) NOT NULL DEFAULT 0,
    "supplyMarkupPercent" DECIMAL(5,2) NOT NULL DEFAULT 0,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "franchise_agreements_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "product_outlets" (
    "productId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "price" DECIMAL(12,2),
    "listed" BOOLEAN NOT NULL DEFAULT true,
    "is86" BOOLEAN NOT NULL DEFAULT false,
    "auto86" BOOLEAN NOT NULL DEFAULT false,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "product_outlets_pkey" PRIMARY KEY ("productId","outletId")
);

-- CreateTable
CREATE TABLE "variant_outlet_prices" (
    "variantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "price" DECIMAL(12,2) NOT NULL,

    CONSTRAINT "variant_outlet_prices_pkey" PRIMARY KEY ("variantId","outletId")
);

-- CreateTable
CREATE TABLE "combo_outlets" (
    "comboId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "price" DECIMAL(12,2),
    "listed" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "combo_outlets_pkey" PRIMARY KEY ("comboId","outletId")
);

-- CreateTable
CREATE TABLE "indents" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "fromOutletId" TEXT NOT NULL,
    "toOutletId" TEXT NOT NULL,
    "toLocationId" TEXT NOT NULL,
    "fromLocationId" TEXT,
    "status" "IndentStatus" NOT NULL DEFAULT 'DRAFT',
    "neededBy" DATE NOT NULL,
    "note" TEXT,
    "rejectReason" TEXT,
    "isFranchise" BOOLEAN NOT NULL DEFAULT false,
    "supplyInvoiceNo" TEXT,
    "subtotal" DECIMAL(14,2),
    "cgst" DECIMAL(14,2),
    "sgst" DECIMAL(14,2),
    "igst" DECIMAL(14,2),
    "total" DECIMAL(14,2),
    "createdById" TEXT NOT NULL,
    "submittedAt" TIMESTAMP(3),
    "acceptedAt" TIMESTAMP(3),
    "acceptedById" TEXT,
    "dispatchedAt" TIMESTAMP(3),
    "dispatchedById" TEXT,
    "receivedAt" TIMESTAMP(3),
    "receivedById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "indents_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "indent_lines" (
    "id" TEXT NOT NULL,
    "indentId" TEXT NOT NULL,
    "stockItemId" TEXT NOT NULL,
    "qtyRequested" DECIMAL(14,3) NOT NULL,
    "qtyApproved" DECIMAL(14,3),
    "qtyDispatched" DECIMAL(14,3),
    "qtyReceived" DECIMAL(14,3),
    "unitCost" DECIMAL(14,6),
    "unitPrice" DECIMAL(14,6),
    "gstPercent" DECIMAL(5,2),
    "shortReason" TEXT,
    "note" TEXT,

    CONSTRAINT "indent_lines_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "production_recipes" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outputStockItemId" TEXT NOT NULL,
    "outputQty" DECIMAL(14,3) NOT NULL,
    "note" TEXT,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "production_recipes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "production_recipe_lines" (
    "id" TEXT NOT NULL,
    "recipeId" TEXT NOT NULL,
    "stockItemId" TEXT NOT NULL,
    "qty" DECIMAL(14,3) NOT NULL,

    CONSTRAINT "production_recipe_lines_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "production_batches" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "locationId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "recipeId" TEXT NOT NULL,
    "multiplier" DECIMAL(10,3) NOT NULL,
    "outputQty" DECIMAL(14,3) NOT NULL,
    "inputs" JSONB NOT NULL,
    "totalCost" DECIMAL(14,2) NOT NULL,
    "unitCost" DECIMAL(14,6) NOT NULL,
    "note" TEXT,
    "createdById" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "production_batches_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "franchise_statements" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "number" TEXT NOT NULL,
    "month" TEXT NOT NULL,
    "periodStart" DATE NOT NULL,
    "periodEnd" DATE NOT NULL,
    "netSales" DECIMAL(14,2) NOT NULL,
    "royaltyPercent" DECIMAL(5,2) NOT NULL,
    "royaltyAmount" DECIMAL(14,2) NOT NULL,
    "marketingPercent" DECIMAL(5,2) NOT NULL,
    "marketingAmount" DECIMAL(14,2) NOT NULL,
    "gstPercent" DECIMAL(5,2) NOT NULL,
    "cgst" DECIMAL(14,2) NOT NULL,
    "sgst" DECIMAL(14,2) NOT NULL,
    "igst" DECIMAL(14,2) NOT NULL,
    "total" DECIMAL(14,2) NOT NULL,
    "amountPaid" DECIMAL(14,2) NOT NULL DEFAULT 0,
    "status" "FranchiseStatementStatus" NOT NULL DEFAULT 'DRAFT',
    "issuedAt" TIMESTAMP(3),
    "issuedById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "franchise_statements_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "franchise_receipts" (
    "id" TEXT NOT NULL,
    "tenantId" TEXT NOT NULL,
    "outletId" TEXT NOT NULL,
    "statementId" TEXT,
    "indentId" TEXT,
    "date" DATE NOT NULL,
    "amount" DECIMAL(14,2) NOT NULL,
    "method" TEXT NOT NULL,
    "reference" TEXT,
    "createdById" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "franchise_receipts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "multi_outlet_configs" (
    "tenantId" TEXT NOT NULL,
    "franchisorStateCode" TEXT NOT NULL DEFAULT '33',
    "royaltyGstPercent" DECIMAL(5,2) NOT NULL DEFAULT 18,
    "defaultSupplyGstPercent" DECIMAL(5,2) NOT NULL DEFAULT 5,
    "allowLiquorInterOutlet" BOOLEAN NOT NULL DEFAULT false,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "multi_outlet_configs_pkey" PRIMARY KEY ("tenantId")
);

-- CreateIndex
CREATE UNIQUE INDEX "franchise_agreements_outletId_key" ON "franchise_agreements"("outletId");

-- CreateIndex
CREATE INDEX "franchise_agreements_tenantId_idx" ON "franchise_agreements"("tenantId");

-- CreateIndex
CREATE INDEX "product_outlets_outletId_idx" ON "product_outlets"("outletId");

-- CreateIndex
CREATE INDEX "variant_outlet_prices_outletId_idx" ON "variant_outlet_prices"("outletId");

-- CreateIndex
CREATE INDEX "combo_outlets_outletId_idx" ON "combo_outlets"("outletId");

-- CreateIndex
CREATE INDEX "indents_fromOutletId_status_idx" ON "indents"("fromOutletId", "status");

-- CreateIndex
CREATE INDEX "indents_toOutletId_status_idx" ON "indents"("toOutletId", "status");

-- CreateIndex
CREATE UNIQUE INDEX "indents_tenantId_number_key" ON "indents"("tenantId", "number");

-- CreateIndex
CREATE INDEX "indent_lines_indentId_idx" ON "indent_lines"("indentId");

-- CreateIndex
CREATE UNIQUE INDEX "production_recipes_tenantId_outputStockItemId_key" ON "production_recipes"("tenantId", "outputStockItemId");

-- CreateIndex
CREATE INDEX "production_recipe_lines_recipeId_idx" ON "production_recipe_lines"("recipeId");

-- CreateIndex
CREATE INDEX "production_batches_outletId_createdAt_idx" ON "production_batches"("outletId", "createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "production_batches_tenantId_number_key" ON "production_batches"("tenantId", "number");

-- CreateIndex
CREATE UNIQUE INDEX "franchise_statements_tenantId_number_key" ON "franchise_statements"("tenantId", "number");

-- CreateIndex
CREATE UNIQUE INDEX "franchise_statements_outletId_month_key" ON "franchise_statements"("outletId", "month");

-- CreateIndex
CREATE INDEX "franchise_receipts_outletId_date_idx" ON "franchise_receipts"("outletId", "date");

-- CreateIndex
CREATE INDEX "franchise_receipts_statementId_idx" ON "franchise_receipts"("statementId");

-- AddForeignKey
ALTER TABLE "franchise_agreements" ADD CONSTRAINT "franchise_agreements_outletId_fkey" FOREIGN KEY ("outletId") REFERENCES "outlets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "product_outlets" ADD CONSTRAINT "product_outlets_productId_fkey" FOREIGN KEY ("productId") REFERENCES "products"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "product_outlets" ADD CONSTRAINT "product_outlets_outletId_fkey" FOREIGN KEY ("outletId") REFERENCES "outlets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "variant_outlet_prices" ADD CONSTRAINT "variant_outlet_prices_variantId_fkey" FOREIGN KEY ("variantId") REFERENCES "product_variants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "variant_outlet_prices" ADD CONSTRAINT "variant_outlet_prices_outletId_fkey" FOREIGN KEY ("outletId") REFERENCES "outlets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "combo_outlets" ADD CONSTRAINT "combo_outlets_comboId_fkey" FOREIGN KEY ("comboId") REFERENCES "combos"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "combo_outlets" ADD CONSTRAINT "combo_outlets_outletId_fkey" FOREIGN KEY ("outletId") REFERENCES "outlets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "indents" ADD CONSTRAINT "indents_fromOutletId_fkey" FOREIGN KEY ("fromOutletId") REFERENCES "outlets"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "indents" ADD CONSTRAINT "indents_toOutletId_fkey" FOREIGN KEY ("toOutletId") REFERENCES "outlets"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "indent_lines" ADD CONSTRAINT "indent_lines_indentId_fkey" FOREIGN KEY ("indentId") REFERENCES "indents"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "indent_lines" ADD CONSTRAINT "indent_lines_stockItemId_fkey" FOREIGN KEY ("stockItemId") REFERENCES "stock_items"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "production_recipes" ADD CONSTRAINT "production_recipes_outputStockItemId_fkey" FOREIGN KEY ("outputStockItemId") REFERENCES "stock_items"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "production_recipe_lines" ADD CONSTRAINT "production_recipe_lines_recipeId_fkey" FOREIGN KEY ("recipeId") REFERENCES "production_recipes"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "production_recipe_lines" ADD CONSTRAINT "production_recipe_lines_stockItemId_fkey" FOREIGN KEY ("stockItemId") REFERENCES "stock_items"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "production_batches" ADD CONSTRAINT "production_batches_recipeId_fkey" FOREIGN KEY ("recipeId") REFERENCES "production_recipes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "franchise_statements" ADD CONSTRAINT "franchise_statements_outletId_fkey" FOREIGN KEY ("outletId") REFERENCES "outlets"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "franchise_receipts" ADD CONSTRAINT "franchise_receipts_statementId_fkey" FOREIGN KEY ("statementId") REFERENCES "franchise_statements"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- ---------------------------------------------------------------------------------------------------------
-- Data: 86 moves from the product to every active outlet of its tenant (D-3), then the old columns go.
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO "product_outlets" ("productId", "outletId", "tenantId", "price", "listed", "is86", "auto86", "updatedAt")
SELECT p."id", o."id", p."tenantId", NULL::DECIMAL(12,2), true, true, p."auto86", CURRENT_TIMESTAMP
FROM "products" p
JOIN "outlets" o ON o."tenantId" = p."tenantId" AND o."isActive" = true
WHERE p."is86" = true
ON CONFLICT DO NOTHING;

ALTER TABLE "products" DROP COLUMN "is86",
DROP COLUMN "auto86";

-- ---------------------------------------------------------------------------------------------------------
-- Data: invoice series per prefix (D-5 as integrated). Invoices take "<tenantId>:<prefix>", the prefix being
-- the part of the number before the first "/". Every prefix an outlet uses gets a counter per existing period,
-- starting at the old shared counter's value so no issued number can repeat.
-- ---------------------------------------------------------------------------------------------------------
UPDATE "invoices" i
SET "seriesKey" = o."tenantId" || ':' || split_part(i."invoiceNumber", '/', 1)
FROM "orders" o
WHERE o."id" = i."orderId";

INSERT INTO "invoice_counters" ("id", "countryProfileId", "seriesKey", "periodKey", "lastSeq")
SELECT gen_random_uuid()::text, s."countryProfileId", s."seriesKey", s."periodKey", s."lastSeq"
FROM (
  SELECT DISTINCT c."countryProfileId", ou."tenantId" || ':' || COALESCE(os."invoicePrefix", 'INV') AS "seriesKey",
         c."periodKey", c."lastSeq"
  FROM "outlets" ou
  LEFT JOIN "outlet_settings" os ON os."outletId" = ou."id"
  JOIN "invoice_country_profiles" p ON p."countryCode" = COALESCE(os."countryCode", 'IN')
  JOIN "invoice_counters" c ON c."countryProfileId" = p."id" AND c."seriesKey" = ''
) s
WHERE NOT EXISTS (
  SELECT 1 FROM "invoice_counters" x
  WHERE x."countryProfileId" = s."countryProfileId" AND x."seriesKey" = s."seriesKey" AND x."periodKey" = s."periodKey"
);

-- Old shared counters are superseded by the per-outlet ones.
DELETE FROM "invoice_counters" WHERE "seriesKey" = '';

-- DropIndex
DROP INDEX "invoice_counters_countryProfileId_periodKey_key";

-- DropIndex
DROP INDEX "invoices_invoiceNumber_key";

-- DropIndex
DROP INDEX "orders_invoiceNumber_key";

-- CreateIndex
CREATE UNIQUE INDEX "invoice_counters_countryProfileId_seriesKey_periodKey_key" ON "invoice_counters"("countryProfileId", "seriesKey", "periodKey");

-- CreateIndex
CREATE UNIQUE INDEX "invoices_seriesKey_invoiceNumber_key" ON "invoices"("seriesKey", "invoiceNumber");

-- CreateIndex
CREATE UNIQUE INDEX "orders_outletId_invoiceNumber_key" ON "orders"("outletId", "invoiceNumber");

-- ---------------------------------------------------------------------------------------------------------
-- Permissions (PLAN 2.2). The seven new keys follow the existing ones (sortOrder 31-37).
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO "permissions" ("key", "group", "label", "description", "limitUnit", "sortOrder") VALUES
  ('outlets.manage', 'Admin', 'Manage outlets & franchise terms', NULL, NULL, 31),
  ('menu.central', 'Menu & stock', 'Edit the central menu', NULL, NULL, 32),
  ('ho.view', 'Reports', 'Head office (all outlets)', NULL, NULL, 33),
  ('supply.indent', 'Menu & stock', 'Stock requests (indents)', NULL, NULL, 34),
  ('supply.dispatch', 'Menu & stock', 'Dispatch & incoming requests', NULL, NULL, 35),
  ('supply.production', 'Menu & stock', 'Central kitchen production', NULL, NULL, 36),
  ('franchise.manage', 'People & money', 'Franchise statements & receipts', NULL, NULL, 37)
ON CONFLICT DO NOTHING;

-- menu.central keeps today's behaviour: every persona that has menu.edit at EDIT.
INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT pp."personaId", 'menu.central', 'EDIT'::"AccessLevel", NULL::DECIMAL(12,2)
FROM "persona_permissions" pp
WHERE pp."permissionKey" = 'menu.edit' AND pp."level" = 'EDIT'::"AccessLevel"
ON CONFLICT DO NOTHING;

-- Default grants by persona key for every existing tenant.
INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT p."id", v."permissionKey", v."level"::"AccessLevel", NULL::DECIMAL(12,2)
FROM "personas" p
JOIN (VALUES
  ('admin', 'outlets.manage', 'EDIT'),
  ('admin', 'ho.view', 'EDIT'),
  ('admin', 'supply.indent', 'EDIT'),
  ('admin', 'supply.dispatch', 'EDIT'),
  ('admin', 'supply.production', 'EDIT'),
  ('admin', 'franchise.manage', 'EDIT'),
  ('manager', 'supply.indent', 'EDIT'),
  ('manager', 'supply.dispatch', 'EDIT'),
  ('manager', 'supply.production', 'EDIT'),
  ('storekeeper', 'supply.indent', 'EDIT'),
  ('storekeeper', 'supply.dispatch', 'EDIT'),
  ('storekeeper', 'supply.production', 'EDIT'),
  ('chef', 'supply.indent', 'VIEW'),
  ('chef', 'supply.production', 'EDIT'),
  ('accountant', 'ho.view', 'VIEW'),
  ('accountant', 'franchise.manage', 'EDIT')
) AS v("personaKey", "permissionKey", "level") ON v."personaKey" = p."key"
ON CONFLICT DO NOTHING;

-- New persona "outletadmin" for every existing tenant: the admin grants minus outlets.manage, ho.view,
-- franchise.manage, menu.central and every accounting.* key.
INSERT INTO "personas" ("id", "tenantId", "key", "name", "description", "homeRoute", "loginMethod", "isSystem", "createdAt", "updatedAt")
SELECT gen_random_uuid()::text, t."id", 'outletadmin', 'Outlet admin', NULL::TEXT, '/dashboard', 'PASSWORD'::"PersonaLoginMethod", false, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
FROM "tenants" t
ON CONFLICT ("tenantId", "key") DO NOTHING;

INSERT INTO "persona_permissions" ("personaId", "permissionKey", "level", "limitValue")
SELECT oa."id", pp."permissionKey", pp."level", pp."limitValue"
FROM "personas" oa
JOIN "personas" ad ON ad."tenantId" = oa."tenantId" AND ad."key" = 'admin'
JOIN "persona_permissions" pp ON pp."personaId" = ad."id"
WHERE oa."key" = 'outletadmin'
  AND pp."permissionKey" NOT IN ('outlets.manage', 'ho.view', 'franchise.manage', 'menu.central')
  AND pp."permissionKey" NOT LIKE 'accounting.%'
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------------------------------------
-- Chart additions for tenants that already have a chart (PLAN 2.1). A tenant that already has the systemKey
-- is skipped; if the code is taken the next free code in the same hundred is used (reported as a NOTICE).
-- Tenants without a chart get these from DEFAULT_CHART when accounting is set up.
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
      ('1070', 'Franchise receivable', 'ASSET', 'FRANCHISE_RECEIVABLE', '1000'),
      ('1150', 'Inter-outlet clearing', 'ASSET', 'INTER_OUTLET_CLEARING', '1000'),
      ('2080', 'Franchisor payable', 'LIABILITY', 'FRANCHISOR_PAYABLE', '2000'),
      ('4980', 'Royalty income', 'INCOME', 'ROYALTY_INCOME', '4000'),
      ('4985', 'Franchise marketing fee income', 'INCOME', 'MARKETING_FEE_INCOME', '4000'),
      ('4990', 'Supply sales to franchisees', 'INCOME', 'SUPPLY_SALES', '4000'),
      ('6130', 'Royalty & franchise fees', 'EXPENSE', 'EXP_ROYALTY', '6000')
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
