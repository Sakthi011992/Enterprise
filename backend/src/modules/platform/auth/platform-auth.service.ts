import { Injectable } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { createHash, randomBytes } from 'node:crypto';
import { decryptSecret, encryptSecret, generateSecret, otpauthUrl, verifyTotp } from '../../../common/crypto/totp';
import { apiError } from '../../../common/filters/api-error';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { PlatformConfig } from '../platform-config';
import { PlatformRoleName, TRUST_TTL_MS } from '../platform.constants';
import { ipAllowed } from './ip-allow';
import { LoginThrottle } from './login-throttle';
import { PlatformAuthRepository } from './platform-auth.repository';
import { PlatformTokenService } from './platform-token.service';

const ISSUER = 'Platform console';
const TOTP_MESSAGE = "That code didn't work. Check the 6-digit code in your authenticator app and try again.";

const sha256 = (v: string): string => createHash('sha256').update(v).digest('hex');

export interface ClientInfo {
  ip?: string;
  userAgent?: string;
}

interface UserRow {
  id: string;
  email: string;
  name: string;
  role: PlatformRoleName | string;
  totpEnabled: boolean;
  totpSecretEnc: string | null;
}

@Injectable()
export class PlatformAuthService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();
  readonly throttle = new LoginThrottle();
  /** A real bcrypt hash of a throwaway value: unknown e-mails cost the same time as wrong passwords. */
  private dummyHash?: string;

  constructor(
    private repo: PlatformAuthRepository,
    private tokens: PlatformTokenService,
    private audit: PlatformAuditService,
    private config: PlatformConfig,
  ) {}

  private view(u: UserRow) {
    return { id: u.id, email: u.email, name: u.name, role: u.role };
  }

  private async assertAllowedIp(client: ClientInfo, email?: string): Promise<void> {
    if (ipAllowed(client.ip, this.config.allowedIps())) return;
    await this.audit.log({ action: 'LOGIN_IP_BLOCKED', ip: client.ip, metadata: { email: email ?? null } });
    throw apiError(403, 'IP_NOT_ALLOWED', 'Platform access is not allowed from this network');
  }

  private async assertNotLocked(email: string, client: ClientInfo): Promise<void> {
    const until = this.throttle.lockedUntil(email, this.clock().getTime());
    if (until === null) return;
    await this.audit.log({ action: 'LOGIN_LOCKED', ip: client.ip, metadata: { email } });
    throw apiError(429, 'TOO_MANY_ATTEMPTS', 'Too many failed attempts. Try again in a few minutes.', {
      lockedUntil: new Date(until).toISOString(),
    });
  }

  private async recordFailure(email: string, userId: string | null, action: string, client: ClientInfo): Promise<void> {
    const lockedUntil = this.throttle.fail(email, this.clock().getTime());
    await this.audit.log({
      platformUserId: userId,
      action,
      ip: client.ip,
      metadata: { email, ...(lockedUntil ? { lockedUntil: new Date(lockedUntil).toISOString() } : {}) },
    });
  }

  /** Step 1: e-mail and password. A valid trust token skips the code. */
  async login(email: string, password: string, trustToken: string | undefined, client: ClientInfo) {
    const key = email.trim().toLowerCase();
    await this.assertAllowedIp(client, key);
    await this.assertNotLocked(key, client);

    const user = await this.repo.findUserByEmail(key);
    this.dummyHash ??= await bcrypt.hash('not-a-real-password', 10);
    const ok = await bcrypt.compare(password, user?.passwordHash ?? this.dummyHash);
    if (!user || !user.isActive || !ok) {
      await this.recordFailure(key, user?.id ?? null, 'LOGIN_FAILED', client);
      throw apiError(401, 'INVALID_CREDENTIALS', 'Invalid e-mail or password');
    }

    const now = this.clock();
    if (trustToken && user.totpEnabled && (await this.repo.findTrusted(user.id, sha256(trustToken), now))) {
      this.throttle.reset(key);
      const session = await this.completeLogin(user, client, 'LOGIN_TRUSTED');
      return { step: 'DONE' as const, ...session };
    }

    if (!user.totpEnabled || !user.totpSecretEnc) {
      const secret = generateSecret();
      const challenge = await this.tokens.signChallenge({ sub: user.id, step: 'TOTP_ENROL', es: secret });
      return { step: 'TOTP_ENROL' as const, challenge, enrol: { secret, otpauthUrl: otpauthUrl(user.email, secret, ISSUER) } };
    }
    const challenge = await this.tokens.signChallenge({ sub: user.id, step: 'TOTP_REQUIRED' });
    return { step: 'TOTP_REQUIRED' as const, challenge };
  }

  /** Step 2: the authenticator code (and, when enrolling, the proposed secret is stored once the code proves it works). */
  async verify(challenge: string, code: string, trustBrowser: boolean, client: ClientInfo) {
    await this.assertAllowedIp(client);
    let claims;
    try {
      claims = await this.tokens.verifyChallenge(challenge);
    } catch {
      throw apiError(401, 'CHALLENGE_EXPIRED', 'Sign in again');
    }
    const user = await this.repo.findUserById(claims.sub);
    if (!user || !user.isActive) throw apiError(401, 'CHALLENGE_EXPIRED', 'Sign in again');

    const key = user.email.toLowerCase();
    await this.assertNotLocked(key, client);

    let secret: string | null = null;
    if (claims.step === 'TOTP_ENROL') secret = claims.es ?? null;
    else if (user.totpSecretEnc) secret = this.open(user.totpSecretEnc);
    if (!secret || !verifyTotp(secret, code.trim(), this.clock())) {
      await this.recordFailure(key, user.id, 'TOTP_FAILED', client);
      throw apiError(401, 'TOTP_INVALID', TOTP_MESSAGE);
    }

    if (claims.step === 'TOTP_ENROL') {
      let sealed: string;
      try {
        sealed = encryptSecret(secret);
      } catch {
        throw apiError(503, 'SECRET_KEY_MISSING', 'CHANNEL_SECRET_KEY is not configured on the server, so authenticator secrets cannot be stored');
      }
      await this.repo.updateUser(user.id, { totpSecretEnc: sealed, totpEnabled: true });
      await this.audit.log({ platformUserId: user.id, action: 'TOTP_ENROLLED', ip: client.ip });
    }

    this.throttle.reset(key);
    const session = await this.completeLogin(user, client, 'LOGIN_SUCCESS');
    if (!trustBrowser) return session;
    const raw = randomBytes(32).toString('base64url');
    await this.repo.createTrusted({
      platformUserId: user.id,
      tokenHash: sha256(raw),
      expiresAt: new Date(this.clock().getTime() + TRUST_TTL_MS),
      userAgent: client.userAgent ?? null,
      ip: client.ip ?? null,
    });
    return { ...session, trustToken: raw };
  }

  private open(sealed: string): string {
    try {
      return decryptSecret(sealed);
    } catch {
      throw apiError(503, 'SECRET_KEY_MISSING', 'CHANNEL_SECRET_KEY is not configured (or changed), so authenticator secrets cannot be read');
    }
  }

  private async completeLogin(user: UserRow, client: ClientInfo, action: string) {
    const claims = { sub: user.id, email: user.email, role: user.role as PlatformRoleName };
    await this.repo.updateUser(user.id, { lastLoginAt: this.clock() });
    await this.audit.log({ platformUserId: user.id, action, ip: client.ip, metadata: { userAgent: client.userAgent ?? null } });
    return {
      accessToken: await this.tokens.signAccess(claims),
      refreshToken: await this.tokens.signRefresh(claims),
      user: this.view(user),
    };
  }

  async refresh(refreshToken: string, client: ClientInfo) {
    await this.assertAllowedIp(client);
    let claims;
    try {
      claims = await this.tokens.verifyRefresh(refreshToken);
    } catch {
      throw apiError(401, 'PLATFORM_AUTH_REQUIRED', 'Platform sign-in required');
    }
    const user = await this.repo.findUserById(claims.sub);
    if (!user || !user.isActive) throw apiError(401, 'PLATFORM_AUTH_REQUIRED', 'Platform sign-in required');
    return {
      accessToken: await this.tokens.signAccess({ sub: user.id, email: user.email, role: user.role as PlatformRoleName }),
      user: this.view(user),
    };
  }

  /** Access tokens are short-lived and stateless; logout forgets the trusted browser (when sent) and writes the audit row. */
  async logout(userId: string, trustToken: string | undefined, client: ClientInfo) {
    if (trustToken) await this.repo.deleteTrustedByHash(sha256(trustToken));
    await this.audit.log({ platformUserId: userId, action: 'LOGOUT', ip: client.ip });
    return { success: true };
  }

  async me(userId: string) {
    const user = await this.repo.findUserById(userId);
    if (!user || !user.isActive) throw apiError(401, 'PLATFORM_AUTH_REQUIRED', 'Platform sign-in required');
    return { ...this.view(user), totpEnabled: user.totpEnabled, lastLoginAt: user.lastLoginAt };
  }

  async listUsers() {
    const rows = await this.repo.listUsers();
    return rows.map((u) => ({ ...this.view(u), totpEnabled: u.totpEnabled, isActive: u.isActive, lastLoginAt: u.lastLoginAt }));
  }

  async createUser(dto: { email: string; name: string; password: string; role: PlatformRoleName }, actorId: string, client: ClientInfo) {
    const email = dto.email.trim().toLowerCase();
    if (await this.repo.findUserByEmail(email)) throw apiError(409, 'EMAIL_TAKEN', 'A platform user with this e-mail already exists');
    const row = await this.repo.createUser({
      email,
      name: dto.name.trim(),
      passwordHash: await bcrypt.hash(dto.password, 10),
      role: dto.role,
    });
    await this.audit.log({ platformUserId: actorId, action: 'PLATFORM_USER_CREATED', entity: 'PlatformUser', entityId: row.id, metadata: { email, role: dto.role }, ip: client.ip });
    return this.view(row);
  }

  /** Clears the authenticator and every trusted browser; the next sign-in enrols again. */
  async reset2fa(targetId: string, actorId: string, client: ClientInfo) {
    if (targetId === actorId) throw apiError(400, 'CANNOT_RESET_SELF', 'Ask another Super Admin to reset your authenticator');
    const target = await this.repo.findUserById(targetId);
    if (!target) throw apiError(404, 'PLATFORM_USER_NOT_FOUND', 'Platform user not found');
    await this.repo.updateUser(targetId, { totpSecretEnc: null, totpEnabled: false });
    await this.repo.deleteTrustedForUser(targetId);
    await this.audit.log({ platformUserId: actorId, action: 'TOTP_RESET', entity: 'PlatformUser', entityId: targetId, ip: client.ip });
    return { success: true };
  }
}
