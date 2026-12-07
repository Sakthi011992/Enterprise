import { randomBytes } from 'node:crypto';
import { decrypt, encrypt, isConfigured } from './secret-box';

const hexKey = randomBytes(32).toString('hex');
const b64Key = randomBytes(32).toString('base64');
const hexEnv = { CHANNEL_SECRET_KEY: hexKey };
const b64Env = { CHANNEL_SECRET_KEY: b64Key };

describe('secret-box', () => {
  it('isConfigured accepts a 32-byte hex or base64 key and nothing else', () => {
    expect(isConfigured(hexEnv)).toBe(true);
    expect(isConfigured(b64Env)).toBe(true);
    expect(isConfigured({})).toBe(false);
    expect(isConfigured({ CHANNEL_SECRET_KEY: '  ' })).toBe(false);
    expect(isConfigured({ CHANNEL_SECRET_KEY: 'too-short' })).toBe(false);
    expect(isConfigured({ CHANNEL_SECRET_KEY: randomBytes(16).toString('base64') })).toBe(false);
  });

  it('isConfigured reads process.env by default', () => {
    const saved = process.env.CHANNEL_SECRET_KEY;
    try {
      process.env.CHANNEL_SECRET_KEY = hexKey;
      expect(isConfigured()).toBe(true);
      expect(decrypt(encrypt('x'))).toBe('x');
      delete process.env.CHANNEL_SECRET_KEY;
      expect(isConfigured()).toBe(false);
    } finally {
      if (saved === undefined) delete process.env.CHANNEL_SECRET_KEY;
      else process.env.CHANNEL_SECRET_KEY = saved;
    }
  });

  it('round-trips with a hex and with a base64 key', () => {
    for (const env of [hexEnv, b64Env]) {
      const sealed = encrypt('up-api-key-123 ₹', env);
      expect(sealed.startsWith('v1:')).toBe(true);
      expect(sealed.split(':')).toHaveLength(4);
      expect(decrypt(sealed, env)).toBe('up-api-key-123 ₹');
    }
    expect(decrypt(encrypt('', hexEnv), hexEnv)).toBe('');
  });

  it('uses a fresh IV every time', () => {
    expect(encrypt('same', hexEnv)).not.toBe(encrypt('same', hexEnv));
  });

  it('detects a changed cipher text, tag or IV', () => {
    const [v, iv, tag, data] = encrypt('secret', hexEnv).split(':');
    const flip = (b64: string) => {
      const b = Buffer.from(b64, 'base64');
      b[0] ^= 1;
      return b.toString('base64');
    };
    expect(() => decrypt([v, iv, tag, flip(data)].join(':'), hexEnv)).toThrow();
    expect(() => decrypt([v, iv, flip(tag), data].join(':'), hexEnv)).toThrow();
    expect(() => decrypt([v, flip(iv), tag, data].join(':'), hexEnv)).toThrow();
  });

  it('refuses a wrong key', () => {
    const sealed = encrypt('secret', hexEnv);
    expect(() => decrypt(sealed, { CHANNEL_SECRET_KEY: randomBytes(32).toString('hex') })).toThrow();
  });

  it('refuses malformed and unknown-version values', () => {
    expect(() => decrypt('nonsense', hexEnv)).toThrow('Unsupported secret format');
    expect(() => decrypt('v2:a:b:c', hexEnv)).toThrow('Unsupported secret format');
    expect(() => decrypt('v1:AAAA:BBBB:CCCC', hexEnv)).toThrow('Malformed secret');
  });

  it('throws without a key', () => {
    expect(() => encrypt('x', {})).toThrow('CHANNEL_SECRET_KEY');
    expect(() => decrypt('v1:a:b:c', {})).toThrow('CHANNEL_SECRET_KEY');
  });
});
