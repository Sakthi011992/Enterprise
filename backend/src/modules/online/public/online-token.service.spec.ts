import { JwtService } from '@nestjs/jwt';
import { OnlineTokenService } from './online-token.service';

const config = (secret?: string) => ({ get: (k: string) => (k === 'GUEST_JWT_SECRET' ? secret : undefined) }) as any;

describe('OnlineTokenService', () => {
  it('signs and verifies an order token bound to phone, outlet and tenant', () => {
    const svc = new OnlineTokenService(new JwtService({}), config('s1'));
    const t = svc.sign({ phone: '+919876543210', outletId: 'o1', tenantId: 't1' });
    expect(svc.verify(t)).toEqual({ kind: 'online-order', phone: '+919876543210', outletId: 'o1', tenantId: 't1' });
  });

  it('expires after 30 minutes', () => {
    const jwt = new JwtService({});
    const svc = new OnlineTokenService(jwt, config('s1'));
    const t = svc.sign({ phone: '+919876543210', outletId: 'o1', tenantId: 't1' });
    const { exp, iat } = jwt.decode(t) as { exp: number; iat: number };
    expect(exp - iat).toBe(1800);
  });

  it('rejects other secrets, other token kinds and garbage', () => {
    const jwt = new JwtService({});
    const svc = new OnlineTokenService(jwt, config('s1'));
    expect(svc.verify(new OnlineTokenService(jwt, config('s2')).sign({ phone: 'p', outletId: 'o', tenantId: 't' }))).toBeNull();
    expect(svc.verify(jwt.sign({ kind: 'guest', sessionId: 's', participantId: 'p', tableId: 't', outletId: 'o', tenantId: 't' }, { secret: 's1' }))).toBeNull();
    expect(svc.verify('garbage')).toBeNull();
    expect(svc.verify('')).toBeNull();
  });
});
