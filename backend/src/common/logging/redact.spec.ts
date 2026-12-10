import { MASK, maskDigits, redact, redactObject } from './redact';

describe('redact (text)', () => {
  it('masks phones and keeps the last four digits', () => {
    expect(redact('Rang 9876577720 twice')).toBe('Rang ••••7720 twice');
    expect(redact('Rang 98765 77720')).toBe('Rang ••••7720');
    expect(redact('Rang 98765-77720')).toBe('Rang ••••7720');
    expect(redact('Call +91 98765 77720 now')).toBe('Call ••••7720 now');
    expect(redact('Call +919876577720')).toBe('Call ••••7720');
    expect(redact('Intl +44 20 7946 0958')).toBe('Intl ••••0958');
  });
  it('masks card-like digit runs of 13 to 19 digits', () => {
    expect(redact('card 4111111111111111 ok')).toBe('card [card] ok');
    expect(redact('card 4111 1111 1111 1111 ok')).toBe('card [card] ok');
    expect(redact('card 4111-1111-1111-1111 ok')).toBe('card [card] ok');
    expect(redact('13 digits 1234567890123')).toBe('13 digits [card]');
    expect(redact('19 digits 1234567890123456789')).toBe('19 digits [card]');
  });
  it('leaves other numbers, ids, dates and uuids alone', () => {
    expect(redact('count 12345 and 123456789')).toBe('count 12345 and 123456789');
    expect(redact('20 digits 12345678901234567890')).toBe('20 digits 12345678901234567890');
    expect(redact('order ORD-20261208-0042 done')).toBe('order ORD-20261208-0042 done');
    expect(redact('at 2026-12-08 10:15:30 and 2026-12-08T10:15:30.123Z and 2026-12-08')).toBe(
      'at 2026-12-08 10:15:30 and 2026-12-08T10:15:30.123Z and 2026-12-08',
    );
    expect(redact('id 3f2c9d1a-1234-5678-9abc-0123456789ab')).toBe('id 3f2c9d1a-1234-5678-9abc-0123456789ab');
    expect(redact('Intl +123 4567')).toBe('Intl +123 4567');
    expect(redact('+1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6')).toBe('+1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6');
  });
  it('masks e-mails', () => {
    expect(redact('mail priya.s+x@pegs-and-bottles.co.in please')).toBe('mail [email] please');
  });
  it('masks JWT-like tokens', () => {
    expect(redact('auth eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.abc_DEF-123 end')).toBe('auth [token] end');
  });
  it('masks pin / password / otp / token / secret pairs', () => {
    expect(redact('login pin=1234 ok')).toBe(`login pin=${MASK} ok`);
    expect(redact('password: hunter2, next')).toBe(`password: ${MASK}, next`);
    expect(redact('PASSWORD="two words" x')).toBe(`PASSWORD=${MASK} x`);
    expect(redact("otp='998877'")).toBe(`otp=${MASK}`);
    expect(redact('token=abc123&x=1')).toBe(`token=${MASK}&x=1`);
    expect(redact('api_key = sk-123')).toBe(`api_key = ${MASK}`);
    expect(redact('{"pin":"1234","x":1}')).toBe(`{"pin":${MASK},"x":1}`);
  });
  it('masks name and phone pairs', () => {
    expect(redact('name: Ravi, phone=98765')).toBe(`name: ${MASK}, phone=${MASK}`);
    expect(redact('{"customerName":"Priya S"}')).toBe(`{"customerName":${MASK}}`);
  });
  it('masks amounts after the rupee sign', () => {
    expect(redact('paid ₹1,250.50 and ₹ 99 and ₹7')).toBe('paid ₹••• and ₹••• and ₹•••');
  });
  it('passes null, undefined and empty text through, and coerces non-strings', () => {
    expect(redact('')).toBe('');
    expect(redact(null as unknown as string)).toBeNull();
    expect(redact(undefined as unknown as string)).toBeUndefined();
    expect(redact(12 as unknown as string)).toBe('12');
  });
  it('handles a message with several kinds at once', () => {
    expect(redact('Priya (priya@x.in, 9876577720) paid ₹500 with 4111 1111 1111 1111')).toBe(
      'Priya ([email], ••••7720) paid ₹••• with [card]',
    );
  });
});

describe('maskDigits', () => {
  it('keeps the last four digits only', () => {
    expect(maskDigits('+91 98765 77720')).toBe('••••7720');
    expect(maskDigits('12')).toBe('••••12');
  });
});

describe('redactObject', () => {
  it('masks values of sensitive keys and redacts the other strings', () => {
    const input = {
      customerName: 'Priya',
      phone: '+91 98765 77720',
      Email: 'a@b.co',
      cardNumber: '4111111111111111',
      pin: 2580,
      password: 'x',
      accessToken: 'abc',
      otp: '1234',
      deliveryAddress: { line1: '1 Main St' },
      note: 'rang 9876577720',
      outletId: 'o-1',
      qty: 3,
      ok: true,
      none: null,
      missing: undefined,
    };
    expect(redactObject(input)).toEqual({
      customerName: MASK,
      phone: '••••7720',
      Email: MASK,
      cardNumber: MASK,
      pin: MASK,
      password: MASK,
      accessToken: MASK,
      otp: MASK,
      deliveryAddress: MASK,
      note: 'rang ••••7720',
      outletId: 'o-1',
      qty: 3,
      ok: true,
      none: null,
      missing: undefined,
    });
  });
  it('masks a short phone value completely and keeps null / undefined under sensitive keys', () => {
    expect(redactObject({ phone: '12', email: null, name: undefined, mobilePhone: 98765 })).toEqual({
      phone: MASK,
      email: null,
      name: undefined,
      mobilePhone: MASK,
    });
  });
  it('walks nested objects and arrays and keeps dates', () => {
    const when = new Date('2026-12-08T10:00:00Z');
    const out = redactObject({ a: [{ phone: '9876577720', x: 'ok' }, 'call 9876577720'], b: { c: { d: when } } });
    expect(out).toEqual({ a: [{ phone: '••••7720', x: 'ok' }, 'call ••••7720'], b: { c: { d: when } } });
    expect(out.b.c.d).toBe(when);
  });
  it('does not change its input', () => {
    const input = { phone: '9876577720', nested: { note: 'x 9876577720' } };
    const snapshot = JSON.parse(JSON.stringify(input));
    redactObject(input);
    expect(input).toEqual(snapshot);
  });
  it('survives cycles and stops at depth 8', () => {
    const loop: Record<string, unknown> = { a: 1 };
    loop.self = loop;
    expect(redactObject(loop)).toEqual({ a: 1, self: '[Circular]' });
    const shared = { v: 1 };
    expect(redactObject({ x: shared, y: shared })).toEqual({ x: { v: 1 }, y: { v: 1 } });
    let deep: Record<string, unknown> = { leaf: 'end' };
    for (let i = 0; i < 10; i++) deep = { next: deep };
    expect(JSON.stringify(redactObject(deep))).toContain('"[Truncated]"');
  });
  it('returns primitives unchanged (strings are redacted)', () => {
    expect(redactObject(5)).toBe(5);
    expect(redactObject(null)).toBeNull();
    expect(redactObject('9876577720')).toBe('••••7720');
  });
});
