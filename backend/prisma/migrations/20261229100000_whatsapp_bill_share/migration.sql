-- WhatsApp bill sharing (Dec 2026): a new message kind, the order a bill message belongs to, template variables
-- for messages that have no queue entry or booking, and the secret token of the guest bill page.
ALTER TYPE "QueueMessageKind" ADD VALUE 'BILL_SHARED';

ALTER TABLE "queue_messages" ADD COLUMN "orderId" TEXT;
ALTER TABLE "queue_messages" ADD COLUMN "vars" JSONB;
CREATE INDEX "queue_messages_orderId_idx" ON "queue_messages"("orderId");

ALTER TABLE "invoices" ADD COLUMN "publicToken" TEXT;
CREATE UNIQUE INDEX "invoices_publicToken_key" ON "invoices"("publicToken");
