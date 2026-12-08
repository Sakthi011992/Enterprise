import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { decrypt, encrypt } from './secret-box';

/**
 * TOTP (RFC 6238) with HMAC-SHA1, 30 s steps and 6 digits, built on `node:crypto` only (docs/phase-11/PLAN.md 2.3).
 * Secrets are base32 (RFC 4648, no padding) so any authenticator app can scan or type them.
 */
const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
const STEP_SECONDS = 30;
const DIGITS = 6;
const SECRET_BYTES = 20;

/** RFC 4648 base32 without padding. */
export function base32Encode(bytes: Uint8Array): string {
  let bits = 0;
  let value = 0;
  let out = '';
  for (const byte of bytes) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += ALPHABET[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += ALPHABET[(value << (5 - bits)) & 31];
  return out;
}

/** Decodes base32 (any case; spaces, dashes and `=` padding are ignored). Throws on any other character. */
export function base32Decode(text: string): Buffer {
  const clean = text.replace(/[\s=-]/g, '').toUpperCase();
  let bits = 0;
  let value = 0;
  const out: number[] = [];
  for (const ch of clean) {
    const idx = ALPHABET.indexOf(ch);
    if (idx < 0) throw new Error('Invalid base32 character');
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      out.push((value >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return Buffer.from(out);
}

/** A new random secret: 20 random bytes as base32 (32 characters). */
export function generateSecret(): string {
  return base32Encode(randomBytes(SECRET_BYTES));
}

/** The `otpauth://` URL an authenticator app scans (also shown as a QR code by the client). */
export function otpauthUrl(email: string, secret: string, issuer: string): string {
  const label = `${encodeURIComponent(issuer)}:${encodeURIComponent(email)}`;
  const query = [
    `secret=${secret}`,
    `issuer=${encodeURIComponent(issuer)}`,
    'algorithm=SHA1',
    `digits=${DIGITS}`,
    `period=${STEP_SECONDS}`,
  ].join('&');
  return `otpauth://totp/${label}?${query}`;
}

function hotp(key: Buffer, counter: number): string {
  const msg = Buffer.alloc(8);
  msg.writeUInt32BE(Math.floor(counter / 0x100000000), 0);
  msg.writeUInt32BE(counter >>> 0, 4);
  const mac = createHmac('sha1', key).update(msg).digest();
  const offset = mac[mac.length - 1] & 0x0f;
  const bin =
    ((mac[offset] & 0x7f) << 24) | ((mac[offset + 1] & 0xff) << 16) | ((mac[offset + 2] & 0xff) << 8) | (mac[offset + 3] & 0xff);
  return String(bin % 10 ** DIGITS).padStart(DIGITS, '0');
}

/** The code valid at `now` (what an authenticator shows). */
export function totpCode(secret: string, now: Date): string {
  return hotp(base32Decode(secret), Math.floor(now.getTime() / 1000 / STEP_SECONDS));
}

/**
 * True when `code` is the code of the current step or of up to `window` steps before or after it (clock drift).
 * Spaces in the code are ignored. Compared in constant time.
 */
export function verifyTotp(secret: string, code: string, now: Date, window = 1): boolean {
  const given = String(code ?? '').replace(/\s/g, '');
  if (!/^\d{6}$/.test(given)) return false;
  const key = base32Decode(secret);
  const counter = Math.floor(now.getTime() / 1000 / STEP_SECONDS);
  const givenBuf = Buffer.from(given);
  let ok = false;
  for (let step = -window; step <= window; step++) {
    if (counter + step < 0) continue;
    if (timingSafeEqual(Buffer.from(hotp(key, counter + step)), givenBuf)) ok = true;
  }
  return ok;
}

type Env = Record<string, string | undefined>;

/**
 * Seals a TOTP secret for `PlatformUser.totpSecretEnc`. Reuses the Phase 10 AES-256-GCM box (`secret-box.ts`), so
 * it needs the same `CHANNEL_SECRET_KEY` env var and throws without it.
 */
export function encryptSecret(secret: string, env: Env = process.env): string {
  return encrypt(secret, env);
}

/** Opens a value sealed by `encryptSecret`. */
export function decryptSecret(sealed: string, env: Env = process.env): string {
  return decrypt(sealed, env);
}
