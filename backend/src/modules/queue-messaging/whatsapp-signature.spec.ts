import { createHmac } from 'crypto';
import { verifyWhatsAppSignature } from './whatsapp-signature';

const secret = 's3cret';
const body = Buffer.from('{"entry":[]}');
const sig = (b: Buffer | string, s = secret) => `sha256=${createHmac('sha256', s).update(b).digest('hex')}`;

describe('verifyWhatsAppSignature', () => {
  it('accepts a valid signature', () => {
    expect(verifyWhatsAppSignature(body, sig(body), secret)).toBe(true);
  });
  it('rejects a signature made with another secret or over another body', () => {
    expect(verifyWhatsAppSignature(body, sig(body, 'other'), secret)).toBe(false);
    expect(verifyWhatsAppSignature(Buffer.from('{"entry":[1]}'), sig(body), secret)).toBe(false);
  });
  it('rejects a missing header, body or secret, and malformed headers', () => {
    expect(verifyWhatsAppSignature(body, undefined, secret)).toBe(false);
    expect(verifyWhatsAppSignature(undefined, sig(body), secret)).toBe(false);
    expect(verifyWhatsAppSignature(body, sig(body), undefined)).toBe(false);
    expect(verifyWhatsAppSignature(body, 'sha256=abc', secret)).toBe(false);
    expect(verifyWhatsAppSignature(body, sig(body).replace('sha256=', 'sha1='), secret)).toBe(false);
  });
});
