import { randomBytes } from 'node:crypto';
import { base32Decode, base32Encode, decryptSecret, encryptSecret, generateSecret, otpauthUrl, totpCode, verifyTotp } from './totp';

// RFC 6238 appendix B, SHA-1 secret "12345678901234567890"; the RFC lists 8 digits, we use the last 6.
const RFC_SECRET = base32Encode(Buffer.from('12345678901234567890', 'ascii'));
const at = (seconds: number) => new Date(seconds * 1000);

describe('base32', () => {
  it('matches the RFC 4648 test vectors (no padding)', () => {
    const enc = (s: string) => base32Encode(Buffer.from(s, 'ascii'));
    expect(enc('')).toBe('');
    expect(enc('f')).toBe('MY');
    expect(enc('fo')).toBe('MZXQ');
    expect(enc('foo')).toBe('MZXW6');
    expect(enc('foob')).toBe('MZXW6YQ');
    expect(enc('fooba')).toBe('MZXW6YTB');
    expect(enc('foobar')).toBe('MZXW6YTBOI');
  });
  it('decodes them back, ignoring case, spaces, dashes and padding', () => {
    expect(base32Decode('MZXW6YTBOI').toString('ascii')).toBe('foobar');
    expect(base32Decode('mzxw 6ytb-oi======').toString('ascii')).toBe('foobar');
    expect(base32Decode('MY======').toString('ascii')).toBe('f');
    expect(base32Decode('').length).toBe(0);
  });
  it('round-trips random bytes', () => {
    for (let n = 0; n < 40; n++) {
      const bytes = randomBytes(n);
      expect(base32Decode(base32Encode(bytes)).equals(bytes)).toBe(true);
    }
  });
  it('rejects characters outside the alphabet', () => {
    expect(() => base32Decode('MZXW1')).toThrow('Invalid base32 character');
    expect(() => base32Decode('abc!')).toThrow();
  });
});

describe('generateSecret / otpauthUrl', () => {
  it('is 20 random bytes as 32 base32 characters', () => {
    const a = generateSecret();
    expect(a).toMatch(/^[A-Z2-7]{32}$/);
    expect(base32Decode(a).length).toBe(20);
    expect(generateSecret()).not.toBe(a);
  });
  it('builds the otpauth URL with an escaped label and the issuer', () => {
    const url = otpauthUrl('super admin@platform.local', 'JBSWY3DPEHPK3PXP', 'Pegs & Bottles');
    expect(url).toBe(
      'otpauth://totp/Pegs%20%26%20Bottles:super%20admin%40platform.local?secret=JBSWY3DPEHPK3PXP&issuer=Pegs%20%26%20Bottles&algorithm=SHA1&digits=6&period=30',
    );
  });
});

describe('totpCode (RFC 6238 SHA-1 vectors, last 6 digits)', () => {
  const vectors: [number, string][] = [
    [59, '287082'],
    [1111111109, '081804'],
    [1111111111, '050471'],
    [1234567890, '005924'],
    [2000000000, '279037'],
    [20000000000, '353130'],
  ];
  it.each(vectors)('time %i gives %s', (seconds, code) => {
    expect(totpCode(RFC_SECRET, at(seconds))).toBe(code);
  });
  it('is stable inside a 30 s step and changes at the boundary', () => {
    expect(totpCode(RFC_SECRET, at(30))).toBe(totpCode(RFC_SECRET, at(59)));
    expect(totpCode(RFC_SECRET, at(59))).not.toBe(totpCode(RFC_SECRET, at(60)));
  });
});

describe('verifyTotp', () => {
  const now = at(1111111111); // step 37037037, code 050471
  it('accepts the current code', () => {
    expect(verifyTotp(RFC_SECRET, '050471', now)).toBe(true);
  });
  it('accepts the previous and the next step by default (window 1) but not two away', () => {
    expect(verifyTotp(RFC_SECRET, totpCode(RFC_SECRET, at(1111111111 - 30)), now)).toBe(true);
    expect(verifyTotp(RFC_SECRET, totpCode(RFC_SECRET, at(1111111111 + 30)), now)).toBe(true);
    expect(verifyTotp(RFC_SECRET, totpCode(RFC_SECRET, at(1111111111 - 60)), now)).toBe(false);
    expect(verifyTotp(RFC_SECRET, totpCode(RFC_SECRET, at(1111111111 + 60)), now)).toBe(false);
  });
  it('honours a custom window, including 0', () => {
    const prev = totpCode(RFC_SECRET, at(1111111111 - 30));
    const far = totpCode(RFC_SECRET, at(1111111111 - 60));
    expect(verifyTotp(RFC_SECRET, prev, now, 0)).toBe(false);
    expect(verifyTotp(RFC_SECRET, '050471', now, 0)).toBe(true);
    expect(verifyTotp(RFC_SECRET, far, now, 2)).toBe(true);
  });
  it('ignores spaces and rejects malformed or wrong codes', () => {
    expect(verifyTotp(RFC_SECRET, '050 471', now)).toBe(true);
    expect(verifyTotp(RFC_SECRET, '050472', now)).toBe(false);
    expect(verifyTotp(RFC_SECRET, '50471', now)).toBe(false);
    expect(verifyTotp(RFC_SECRET, '0504711', now)).toBe(false);
    expect(verifyTotp(RFC_SECRET, 'abcdef', now)).toBe(false);
    expect(verifyTotp(RFC_SECRET, '', now)).toBe(false);
    expect(verifyTotp(RFC_SECRET, undefined as unknown as string, now)).toBe(false);
  });
  it('skips steps before the epoch', () => {
    expect(verifyTotp(RFC_SECRET, totpCode(RFC_SECRET, at(30)), at(0), 1)).toBe(true); // step +1 is still checked
    expect(verifyTotp(RFC_SECRET, totpCode(RFC_SECRET, at(0)), at(0), 1)).toBe(true);
  });
  it('verifies a freshly generated secret', () => {
    const secret = generateSecret();
    expect(verifyTotp(secret, totpCode(secret, now), now)).toBe(true);
  });
});

describe('encryptSecret / decryptSecret (Phase 10 secret box)', () => {
  const env = { CHANNEL_SECRET_KEY: randomBytes(32).toString('hex') };
  it('round-trips a TOTP secret', () => {
    const secret = generateSecret();
    const sealed = encryptSecret(secret, env);
    expect(sealed.startsWith('v1:')).toBe(true);
    expect(sealed).not.toContain(secret);
    expect(decryptSecret(sealed, env)).toBe(secret);
  });
  it('throws without a key', () => {
    expect(() => encryptSecret('x', {})).toThrow();
    expect(() => decryptSecret('v1:a:b:c', {})).toThrow();
  });
  it('reads process.env by default', () => {
    const saved = process.env.CHANNEL_SECRET_KEY;
    try {
      process.env.CHANNEL_SECRET_KEY = env.CHANNEL_SECRET_KEY;
      expect(decryptSecret(encryptSecret('ABC'))).toBe('ABC');
    } finally {
      if (saved === undefined) delete process.env.CHANNEL_SECRET_KEY;
      else process.env.CHANNEL_SECRET_KEY = saved;
    }
  });
});
