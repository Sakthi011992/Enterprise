import { Injectable } from '@nestjs/common';
import { JwtService, JwtSignOptions } from '@nestjs/jwt';
import { PlatformConfig } from '../platform-config';
import {
  PLATFORM_AUD,
  PLATFORM_CHALLENGE_AUD,
  PlatformChallengeClaims,
  PlatformTokenClaims,
} from '../platform.constants';

/**
 * Signs and verifies every platform token. Access and refresh tokens carry aud `platform`; the login challenge carries
 * aud `platform-challenge`. Each kind has its own key derived from the platform secret, so a token of one kind (or a
 * tenant token) never verifies as another.
 */
@Injectable()
export class PlatformTokenService {
  constructor(
    private jwt: JwtService,
    private config: PlatformConfig,
  ) {}

  signAccess(claims: Omit<PlatformTokenClaims, 'typ'>): Promise<string> {
    return this.jwt.signAsync(
      { ...claims, typ: 'access' },
      { secret: this.config.jwtSecret(), audience: PLATFORM_AUD, expiresIn: this.config.get('PLATFORM_ACCESS_EXPIRES', '15m') as JwtSignOptions['expiresIn'] },
    );
  }

  signRefresh(claims: Omit<PlatformTokenClaims, 'typ'>): Promise<string> {
    return this.jwt.signAsync(
      { ...claims, typ: 'refresh' },
      { secret: this.config.refreshSecret(), audience: PLATFORM_AUD, expiresIn: this.config.get('PLATFORM_REFRESH_EXPIRES', '12h') as JwtSignOptions['expiresIn'] },
    );
  }

  signChallenge(claims: PlatformChallengeClaims): Promise<string> {
    return this.jwt.signAsync(claims, { secret: this.config.challengeSecret(), audience: PLATFORM_CHALLENGE_AUD, expiresIn: '5m' });
  }

  /** Throws when the token is invalid, expired, signed with another key or has another audience. */
  async verifyAccess(token: string): Promise<PlatformTokenClaims> {
    const claims = await this.jwt.verifyAsync<PlatformTokenClaims>(token, { secret: this.config.jwtSecret(), audience: PLATFORM_AUD });
    if (claims.typ !== 'access') throw new Error('Not an access token');
    return claims;
  }

  async verifyRefresh(token: string): Promise<PlatformTokenClaims> {
    const claims = await this.jwt.verifyAsync<PlatformTokenClaims>(token, { secret: this.config.refreshSecret(), audience: PLATFORM_AUD });
    if (claims.typ !== 'refresh') throw new Error('Not a refresh token');
    return claims;
  }

  verifyChallenge(token: string): Promise<PlatformChallengeClaims> {
    return this.jwt.verifyAsync<PlatformChallengeClaims>(token, { secret: this.config.challengeSecret(), audience: PLATFORM_CHALLENGE_AUD });
  }
}
