import { Injectable } from '@nestjs/common';
import { randomBytes } from 'crypto';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';

export const ORDER_TOKEN_TTL_SECONDS = 30 * 60;

/** Claims of an order token: the verified phone for one outlet. `kind` keeps guest and staff tokens out. */
export interface OrderTokenClaims {
  kind: 'online-order';
  phone: string;
  outletId: string;
  tenantId: string;
}

/**
 * Signs and verifies order tokens (30 min). Secret: `ONLINE_ORDER_JWT_SECRET`, else `GUEST_JWT_SECRET` (the guest
 * token verifier insists on `kind: 'guest'`, so the two never validate on each other), else a random per-process
 * secret (tokens then die on restart, which is fine for 30 minutes).
 */
@Injectable()
export class OnlineTokenService {
  private readonly secret: string;

  constructor(
    private jwt: JwtService,
    config: ConfigService,
  ) {
    this.secret =
      config.get<string>('ONLINE_ORDER_JWT_SECRET') ||
      config.get<string>('GUEST_JWT_SECRET') ||
      randomBytes(32).toString('hex');
  }

  sign(claims: Omit<OrderTokenClaims, 'kind'>): string {
    return this.jwt.sign({ ...claims, kind: 'online-order' }, { secret: this.secret, expiresIn: ORDER_TOKEN_TTL_SECONDS });
  }

  /** The claims, or null when the token is invalid, expired or not an order token. */
  verify(token: string): OrderTokenClaims | null {
    try {
      const p = this.jwt.verify<Partial<OrderTokenClaims>>(token, { secret: this.secret });
      if (!p || p.kind !== 'online-order' || !p.phone || !p.outletId || !p.tenantId) return null;
      return { kind: 'online-order', phone: p.phone, outletId: p.outletId, tenantId: p.tenantId };
    } catch {
      return null;
    }
  }
}
