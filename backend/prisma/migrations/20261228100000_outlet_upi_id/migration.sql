-- Pay screen redesign (Dec 2026): the outlet's UPI ID (VPA) and payee name, used to
-- draw a UPI QR with the bill amount. Both optional; no QR until they are set.
ALTER TABLE "outlet_settings" ADD COLUMN "upiId" TEXT;
ALTER TABLE "outlet_settings" ADD COLUMN "upiPayeeName" TEXT;
