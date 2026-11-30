import { createHmac, timingSafeEqual } from 'crypto';

/** Verifies Meta's `X-Hub-Signature-256: sha256=<hex>` over the raw request body. Fails closed. */
export function verifyWhatsAppSignature(
  rawBody: Buffer | string | undefined,
  header: string | undefined,
  appSecret: string | undefined,
): boolean {
  if (!rawBody || !header || !appSecret) return false;
  const m = /^sha256=([0-9a-fA-F]{64})$/.exec(header.trim());
  if (!m) return false;
  const expected = createHmac('sha256', appSecret).update(rawBody).digest();
  const given = Buffer.from(m[1], 'hex');
  return given.length === expected.length && timingSafeEqual(given, expected);
}
