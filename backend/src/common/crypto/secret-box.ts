import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';

/**
 * AES-256-GCM box for provider secrets (docs/phase-10/PLAN.md 2.1 / 5). The key comes from the env var
 * `CHANNEL_SECRET_KEY`: 32 bytes as 64 hex characters or as base64. Sealed form: "v1:<iv>:<tag>:<cipher>", each part
 * base64. Without a valid key `isConfigured()` is false and `encrypt` / `decrypt` throw, so callers can answer 503
 * `SECRET_KEY_MISSING` and still run the Mock provider.
 */
const VERSION = 'v1';
const KEY_BYTES = 32;
const IV_BYTES = 12;
const TAG_BYTES = 16;

type Env = Record<string, string | undefined>;

function readKey(env: Env): Buffer | null {
  const raw = env.CHANNEL_SECRET_KEY?.trim();
  if (!raw) return null;
  if (/^[0-9a-fA-F]{64}$/.test(raw)) return Buffer.from(raw, 'hex');
  const b64 = Buffer.from(raw, 'base64');
  return b64.length === KEY_BYTES ? b64 : null;
}

/** True when `CHANNEL_SECRET_KEY` holds a usable 32-byte key. */
export function isConfigured(env: Env = process.env): boolean {
  return readKey(env) !== null;
}

function requireKey(env: Env): Buffer {
  const key = readKey(env);
  if (!key) throw new Error('CHANNEL_SECRET_KEY is missing or is not a 32-byte hex/base64 key');
  return key;
}

/** Seals `plain` into "v1:<iv>:<tag>:<cipher>". A fresh random IV is used every time. */
export function encrypt(plain: string, env: Env = process.env): string {
  const key = requireKey(env);
  const iv = randomBytes(IV_BYTES);
  const cipher = createCipheriv('aes-256-gcm', key, iv);
  const data = Buffer.concat([cipher.update(plain, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return [VERSION, iv.toString('base64'), tag.toString('base64'), data.toString('base64')].join(':');
}

/** Opens a sealed value. Throws on a wrong key, a changed byte or a malformed value. */
export function decrypt(sealed: string, env: Env = process.env): string {
  const key = requireKey(env);
  const parts = sealed.split(':');
  if (parts.length !== 4 || parts[0] !== VERSION) throw new Error('Unsupported secret format');
  const iv = Buffer.from(parts[1], 'base64');
  const tag = Buffer.from(parts[2], 'base64');
  const data = Buffer.from(parts[3], 'base64');
  if (iv.length !== IV_BYTES || tag.length !== TAG_BYTES) throw new Error('Malformed secret');
  const decipher = createDecipheriv('aes-256-gcm', key, iv);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(data), decipher.final()]).toString('utf8');
}
